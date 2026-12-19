//! Requests from a thread that does not own a handle.
//!
//! A handle lives in the registry of the UI thread that opened it, and only
//! that thread may run its handler (Jac is entered on the UI thread, with the
//! program lock, never on the caller's). A click, close or replace from another
//! thread is therefore queued here and answered by the owning thread, which
//! drains the queue (`retained_drain_requests`, also from the window loop's
//! turn hook). The caller waits for the answer for a bounded time.

use std::{
    collections::{BTreeMap, VecDeque},
    ffi::c_void,
    sync::{
        Arc, Condvar, Mutex, MutexGuard,
        atomic::Ordering,
    },
    thread::ThreadId,
    time::{Duration, Instant},
};

use crate::counters::{FOREIGN_RUN, FOREIGN_SUBMITTED, FOREIGN_TIMED_OUT};
use crate::registry::{PENDING_RELEASES, PendingRelease, SHUT_DOWN, unpack};
use crate::{CLOSED, SHUT_DOWN_STATUS, TIMED_OUT};

/// How long a foreign caller waits for the owning thread by default.
pub(crate) const DEFAULT_WAIT: Duration = Duration::from_millis(2000);

fn locked<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}

/// Which thread registered each live slot.
static OWNERS: Mutex<BTreeMap<u32, ThreadId>> = Mutex::new(BTreeMap::new());
static QUEUE: Mutex<VecDeque<Arc<Request>>> = Mutex::new(VecDeque::new());

pub(crate) fn register_owner(slot: u32) {
    locked(&OWNERS).insert(slot, std::thread::current().id());
}

pub(crate) fn unregister_owner(slot: u32) {
    locked(&OWNERS).remove(&slot);
}

/// Where a handle's work must run, from the calling thread's point of view.
pub(crate) enum Route {
    /// No thread owns it (stale, closed, unknown, or its thread ended).
    Unowned,
    /// The calling thread owns it.
    Local,
    /// Another thread owns it: marshal.
    Foreign,
}

pub(crate) fn route(handle: i64) -> Route {
    let Some((slot, _)) = unpack(handle) else { return Route::Unowned };
    match locked(&OWNERS).get(&slot) {
        None => Route::Unowned,
        Some(owner) if *owner == std::thread::current().id() => Route::Local,
        Some(_) => Route::Foreign,
    }
}

/// A replacement handler in transit. The caller counted it as a live root; it
/// is released exactly once: adopted by the UI thread, or queued for release.
pub(crate) struct Handler {
    pub(crate) context: *mut c_void,
    pub(crate) fire: extern "C" fn(*mut c_void) -> i64,
    pub(crate) release: extern "C" fn(*mut c_void),
}
// The context is an opaque Jac hold; only a thread holding the Jac program lock
// dereferences it (the UI thread that adopts it, or the one draining releases).
unsafe impl Send for Handler {}
unsafe impl Sync for Handler {}

pub(crate) enum Kind {
    Click,
    Close,
    Replace(Handler),
}

enum State {
    Pending,
    /// The owning thread is running it: the waiter no longer times out.
    Taken,
    Done(i64),
    Cancelled,
}

pub(crate) struct Request {
    pub(crate) handle: i64,
    pub(crate) kind: Kind,
    state: Mutex<State>,
    done: Condvar,
}

impl Request {
    /// A request that will not run: its replacement context is queued for a live
    /// Jac thread to release (never entered here, the caller may hold no lock).
    fn release_unrun(&self) {
        if let Kind::Replace(handler) = &self.kind {
            locked(&PENDING_RELEASES)
                .push(PendingRelease { context: handler.context, release: handler.release });
        }
    }

    /// Answers a request the owning thread ran.
    pub(crate) fn finish(&self, result: i64) {
        let mut state = locked(&self.state);
        if matches!(*state, State::Taken) {
            *state = State::Done(result);
            FOREIGN_RUN.fetch_add(1, Ordering::SeqCst);
            self.done.notify_all();
        }
    }

    /// Answers a request that was never run (shutdown, ended owner).
    fn fail(&self, status: i64) {
        let mut state = locked(&self.state);
        if matches!(*state, State::Pending) {
            *state = State::Done(status);
            drop(state);
            self.release_unrun();
            self.done.notify_all();
        }
    }
}

/// Queues a request for the owning thread and waits for its answer. Rejects with
/// SHUT_DOWN_STATUS after shutdown; TIMED_OUT when the owner does not take it in
/// `timeout` (the request is withdrawn and nothing ran). Once the owner has taken
/// it, the wait lasts until its handler returns.
pub(crate) fn submit(handle: i64, kind: Kind, timeout: Duration) -> i64 {
    let request = Arc::new(Request {
        handle,
        kind,
        state: Mutex::new(State::Pending),
        done: Condvar::new(),
    });
    {
        let mut queue = locked(&QUEUE);
        if SHUT_DOWN.load(Ordering::SeqCst) {
            drop(queue);
            // Queued, not lost: the next retained_drain_releases (or a repeat
            // retained_shutdown) runs it, even though it missed shutdown's drain.
            request.release_unrun();
            return SHUT_DOWN_STATUS;
        }
        // Checked under the queue lock: an owner that ends unregisters first and
        // then fails the queue under this lock, so a request that passes here is
        // either failed by that sweep (CLOSED) or taken by the owner.
        let owned = unpack(handle).is_some_and(|(slot, _)| locked(&OWNERS).contains_key(&slot));
        if !owned {
            drop(queue);
            request.release_unrun();
            return CLOSED;
        }
        queue.push_back(Arc::clone(&request));
    }
    FOREIGN_SUBMITTED.fetch_add(1, Ordering::SeqCst);
    let deadline = Instant::now() + timeout;
    let mut state = locked(&request.state);
    loop {
        match *state {
            State::Done(result) => return result,
            State::Cancelled => return TIMED_OUT,
            State::Taken => {
                state = request.done.wait(state).unwrap_or_else(|poisoned| poisoned.into_inner());
            }
            State::Pending => {
                let now = Instant::now();
                if now >= deadline {
                    *state = State::Cancelled;
                    drop(state);
                    locked(&QUEUE).retain(|queued| !Arc::ptr_eq(queued, &request));
                    request.release_unrun();
                    FOREIGN_TIMED_OUT.fetch_add(1, Ordering::SeqCst);
                    return TIMED_OUT;
                }
                state = request
                    .done
                    .wait_timeout(state, deadline - now)
                    .unwrap_or_else(|poisoned| poisoned.into_inner())
                    .0;
            }
        }
    }
}

/// The requests the calling thread owns, marked taken. A request whose owner is
/// gone is answered CLOSED; requests of other live owners stay queued.
pub(crate) fn take_mine() -> Vec<Arc<Request>> {
    let me = std::thread::current().id();
    let mut queue = locked(&QUEUE);
    let mut mine = Vec::new();
    let mut rest = VecDeque::new();
    for request in queue.drain(..) {
        let owner = unpack(request.handle).and_then(|(slot, _)| locked(&OWNERS).get(&slot).copied());
        match owner {
            Some(owner) if owner == me => {
                let mut state = locked(&request.state);
                if matches!(*state, State::Pending) {
                    *state = State::Taken;
                    drop(state);
                    mine.push(request);
                }
            }
            Some(_) => rest.push_back(request),
            None => request.fail(CLOSED),
        }
    }
    *queue = rest;
    mine
}

/// Fails every queued request (shutdown).
pub(crate) fn fail_all(status: i64) {
    let drained: Vec<_> = locked(&QUEUE).drain(..).collect();
    for request in drained {
        request.fail(status);
    }
}

/// Fails the queued requests for slots that just went away with their thread.
pub(crate) fn fail_slots(slots: &[u32], status: i64) {
    let mut queue = locked(&QUEUE);
    let (gone, kept): (VecDeque<_>, VecDeque<_>) = queue.drain(..).partition(|request| {
        unpack(request.handle).is_some_and(|(slot, _)| slots.contains(&slot))
    });
    *queue = kept;
    drop(queue);
    for request in gone {
        request.fail(status);
    }
}

/// Whether a thread other than the caller owns a registration.
pub(crate) fn others_own() -> bool {
    let me = std::thread::current().id();
    locked(&OWNERS).values().any(|owner| *owner != me)
}

pub(crate) fn pending_count() -> usize {
    locked(&QUEUE).len()
}
