//! Registrations: handler tokens, the per-thread registry, checkout and the
//! queue of releases an ending thread could not run.

use std::{
    cell::{Cell, RefCell},
    collections::HashMap,
    ffi::c_void,
    rc::Rc,
    sync::{Mutex, atomic::Ordering},
};

use rune::Runtime;

use crate::State;
use crate::counters::{
    CALLBACKS_IN_FLIGHT, LIVE_CALLBACK_ROOTS, LIVE_REGISTRATIONS, TOKEN_CLONES, TOKEN_FINAL_DROPS,
};

pub(crate) struct Callback {
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
}
impl Callback {
    pub(crate) fn new(
        context: *mut c_void,
        fire: extern "C" fn(*mut c_void) -> i64,
        release: extern "C" fn(*mut c_void),
    ) -> Rc<Self> {
        Self::count_root();
        Self::adopt(context, fire, release)
    }

    /// Counts one held Jac context (a registration token, or one in transit).
    pub(crate) fn count_root() {
        LIVE_CALLBACK_ROOTS.fetch_add(1, Ordering::SeqCst);
    }

    /// Counts a context and queues its release for a thread that holds the Jac
    /// program lock (retained_drain_releases), instead of running it here. For
    /// a context that never gets a registration (late open or replace, stale or
    /// unowned handle): the calling thread may be a lock-free worker.
    pub(crate) fn defer_release(context: *mut c_void, release: extern "C" fn(*mut c_void)) {
        Self::count_root();
        PENDING_RELEASES
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
            .push(PendingRelease { context, release });
    }

    /// A token for a context already counted by `count_root`.
    pub(crate) fn adopt(
        context: *mut c_void,
        fire: extern "C" fn(*mut c_void) -> i64,
        release: extern "C" fn(*mut c_void),
    ) -> Rc<Self> {
        Rc::new(Self { context, fire, release })
    }

    /// A counted clone of the registration token.
    pub(crate) fn share(token: &Rc<Self>) -> Rc<Self> {
        TOKEN_CLONES.fetch_add(1, Ordering::SeqCst);
        Rc::clone(token)
    }

    pub(crate) fn fire(&self) -> i64 {
        CALLBACKS_IN_FLIGHT.fetch_add(1, Ordering::SeqCst);
        let _guard = InFlightGuard;
        (self.fire)(self.context)
    }
}
impl Drop for Callback {
    fn drop(&mut self) {
        if DEFERRING.with(Cell::get) {
            // Dropped by a thread that is ending, without the Jac program lock:
            // queue the release for a live Jac thread instead of entering Jac.
            PENDING_RELEASES
                .lock()
                .unwrap_or_else(|poisoned| poisoned.into_inner())
                .push(PendingRelease { context: self.context, release: self.release });
        } else {
            finish_release(self.context, self.release);
        }
    }
}

/// Gives the Jac hold back and counts the final drop of one registration token.
pub(crate) fn finish_release(context: *mut c_void, release: extern "C" fn(*mut c_void)) {
    release(context);
    THREAD_RELEASES.with(|runs| runs.set(runs.get() + 1));
    LIVE_CALLBACK_ROOTS.fetch_sub(1, Ordering::SeqCst);
    TOKEN_FINAL_DROPS.fetch_add(1, Ordering::SeqCst);
}

/// A release that could not run where its token dropped.
pub(crate) struct PendingRelease {
    pub(crate) context: *mut c_void,
    pub(crate) release: extern "C" fn(*mut c_void),
}

// The context is an opaque Jac hold; only retained_drain_releases uses it, on a
// thread that holds the Jac program lock.
unsafe impl Send for PendingRelease {}

/// Set once a shutdown has completed: every later open, click, replace or close
/// is rejected with SHUT_DOWN instead of being queued.
pub(crate) static SHUT_DOWN: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

pub(crate) static PENDING_RELEASES: Mutex<Vec<PendingRelease>> = Mutex::new(Vec::new());

thread_local! {
    /// Jac releases this thread has run: exact for one call, unlike a process-wide delta.
    static THREAD_RELEASES: Cell<i64> = const { Cell::new(0) };
    /// Set while this thread's registry is being dropped at thread exit.
    static DEFERRING: Cell<bool> = const { Cell::new(false) };
}
struct InFlightGuard;
impl Drop for InFlightGuard {
    fn drop(&mut self) {
        CALLBACKS_IN_FLIGHT.fetch_sub(1, Ordering::SeqCst);
    }
}
#[derive(Clone, Copy, PartialEq)]
pub(crate) enum Lifecycle {
    Active,
    /// Closed while a dispatch was running: finished when the dispatch returns.
    Retiring,
}

/// One registration. A handle names a slot and a generation; replacing the
/// handler advances the generation, so older handles go stale.
pub(crate) struct Entry {
    generation: u32,
    lifecycle: Lifecycle,
    /// None while a dispatch has the runtime checked out.
    runtime: Option<Runtime<State>>,
    /// A handler set during a dispatch, swapped in when it returns.
    replacement: Option<Rc<Callback>>,
}

/// Things taken out of the registry. Dropping them runs Jac releases, so it
/// happens after the registry's borrow ends.
#[derive(Default)]
#[allow(dead_code)] // read only by their drop glue
pub(crate) struct Discard {
    runtime: Option<Runtime<State>>,
    callback: Option<Rc<Callback>>,
}

pub(crate) fn pack(slot: u32, generation: u32) -> i64 {
    (i64::from(generation) << 32) | i64::from(slot)
}

pub(crate) fn unpack(handle: i64) -> Option<(u32, u32)> {
    (handle > 0).then(|| ((handle & 0xFFFF_FFFF) as u32, (handle >> 32) as u32))
}

/// The registrations of one UI thread. If the thread ends without closing them,
/// the thread-local destructor drops them: the registration count is corrected
/// here, and each Jac release is queued (see retained_drain_releases) instead
/// of entering Jac without the program lock.
#[derive(Default)]
pub(crate) struct Registry(HashMap<u32, Entry>);

impl Registry {
    /// Registers a runtime (generation 1) and counts it.
    pub(crate) fn open(&mut self, slot: u32, runtime: Runtime<State>) -> i64 {
        self.0.insert(
            slot,
            Entry {
                generation: 1,
                lifecycle: Lifecycle::Active,
                runtime: Some(runtime),
                replacement: None,
            },
        );
        LIVE_REGISTRATIONS.fetch_add(1, Ordering::SeqCst);
        crate::foreign::register_owner(slot);
        pack(slot, 1)
    }

    /// The entry a handle names: current generation and still active.
    pub(crate) fn live(&mut self, handle: i64) -> Option<(u32, &mut Entry)> {
        let (slot, generation) = unpack(handle)?;
        let entry = self.0.get_mut(&slot)?;
        (entry.generation == generation && entry.lifecycle == Lifecycle::Active)
            .then_some((slot, entry))
    }

    /// Removes a registration and stops counting it: the one place the count drops.
    pub(crate) fn retire(&mut self, slot: u32) -> Option<Entry> {
        let entry = self.0.remove(&slot)?;
        crate::foreign::unregister_owner(slot);
        LIVE_REGISTRATIONS.fetch_sub(1, Ordering::SeqCst);
        Some(entry)
    }

    /// Closes a handle. Idle: unregistered now. Dispatching: retired when the
    /// dispatch returns. None when the handle is stale, closed or unknown.
    pub(crate) fn close(&mut self, handle: i64) -> Option<Discard> {
        let (slot, entry) = self.live(handle)?;
        if entry.runtime.is_none() {
            entry.lifecycle = Lifecycle::Retiring;
            return Some(Discard::default());
        }
        let entry = self.retire(slot)?;
        Some(Discard { runtime: entry.runtime, callback: entry.replacement })
    }

    /// Swaps the handler and advances the generation: the returned handle
    /// reaches the new handler, the one passed in is stale. Err returns the
    /// replacement when the handle is not live.
    pub(crate) fn replace(
        &mut self,
        handle: i64,
        replacement: Rc<Callback>,
    ) -> Result<(i64, Discard), Rc<Callback>> {
        let Some((slot, entry)) = self.live(handle) else {
            return Err(replacement);
        };
        // Handles stay positive: a generation past 2^31 - 1 is refused.
        let Some(next) = entry.generation.checked_add(1).filter(|next| *next < 1 << 31) else {
            return Err(replacement);
        };
        entry.generation = next;
        let old = match entry.runtime.as_mut() {
            Some(runtime) => runtime.state.retained.replace(replacement),
            None => entry.replacement.replace(replacement),
        };
        Ok((pack(slot, entry.generation), Discard { runtime: None, callback: old }))
    }

    /// Drops every registration, unless a dispatch is running (its runtime is
    /// out of the registry): then nothing is touched and Err is returned.
    pub(crate) fn shutdown(&mut self) -> Result<Vec<Discard>, ()> {
        if self.0.values().any(|entry| entry.runtime.is_none()) {
            return Err(());
        }
        let slots: Vec<u32> = self.0.keys().copied().collect();
        Ok(slots
            .into_iter()
            .filter_map(|slot| self.retire(slot))
            .map(|entry| Discard { runtime: entry.runtime, callback: entry.replacement })
            .collect())
    }

    /// Takes a runtime out for one dispatch; it stays counted as open.
    pub(crate) fn check_out(&mut self, handle: i64) -> Option<Runtime<State>> {
        self.live(handle)?.1.runtime.take()
    }

    /// Returns a runtime after a dispatch, finishing a close or a replacement
    /// the dispatch asked for.
    pub(crate) fn check_in(&mut self, slot: u32, mut runtime: Runtime<State>) -> Discard {
        // A dispatching entry stays in the registry (only its runtime is out), and
        // the registry is dropped only when its thread ends, so it is always here.
        let entry = self.0.get_mut(&slot).expect("a dispatching entry stays registered");
        if entry.lifecycle == Lifecycle::Retiring {
            let entry = self.retire(slot).expect("entry was just found");
            return Discard { runtime: Some(runtime), callback: entry.replacement };
        }
        let callback = entry
            .replacement
            .take()
            .and_then(|replacement| runtime.state.retained.replace(replacement));
        entry.runtime = Some(runtime);
        Discard { runtime: None, callback }
    }

    /// Drops a registration whose dispatch panicked.
    pub(crate) fn abandon(&mut self, slot: u32, runtime: Runtime<State>) -> Discard {
        let replacement = self.retire(slot).and_then(|entry| entry.replacement);
        Discard { runtime: Some(runtime), callback: replacement }
    }
}

impl Drop for Registry {
    fn drop(&mut self) {
        LIVE_REGISTRATIONS.fetch_sub(self.0.len() as i64, Ordering::SeqCst);
        let slots: Vec<u32> = self.0.keys().copied().collect();
        for slot in &slots {
            crate::foreign::unregister_owner(*slot);
        }
        // Requests other threads queued for these handles are answered CLOSED.
        crate::foreign::fail_slots(&slots, crate::CLOSED);
        DEFERRING.with(|deferring| deferring.set(true));
        self.0.clear();
        DEFERRING.with(|deferring| deferring.set(false));
    }
}

thread_local! {
    pub(crate) static WINDOWS: RefCell<Registry> = RefCell::new(Registry::default());
}

/// Jac releases the calling thread has run so far.
pub(crate) fn thread_releases() -> i64 {
    THREAD_RELEASES.with(Cell::get)
}

/// Releases queued and not yet run.
pub(crate) fn pending_release_count() -> usize {
    PENDING_RELEASES.lock().unwrap_or_else(|poisoned| poisoned.into_inner()).len()
}

/// A registered runtime taken out of the registry for one dispatch, so a
/// reentrant call cannot borrow the registry. It goes back on a normal exit,
/// finishing any close or replacement the handler asked for. If the dispatch
/// panicked, it is dropped instead (its Jac hold is released) and the
/// registration counts as closed: the handle then answers CLOSED rather than
/// keeping a runtime a panic left half updated.
pub(crate) struct Checkout {
    slot: u32,
    runtime: Option<Runtime<State>>,
    /// Set by complete(): the dispatch reached its end. A drop without it (an
    /// unwind) abandons the registration.
    completed: bool,
}

impl Checkout {
    pub(crate) fn take(handle: i64) -> Option<Self> {
        let (slot, _) = unpack(handle)?;
        let runtime = WINDOWS.with(|windows| windows.borrow_mut().check_out(handle))?;
        Some(Self { slot, runtime: Some(runtime), completed: false })
    }

    /// Marks the dispatch as having finished normally.
    pub(crate) fn complete(&mut self) {
        self.completed = true;
    }

    pub(crate) fn runtime(&mut self) -> &mut Runtime<State> {
        self.runtime.as_mut().expect("runtime is held until the checkout drops")
    }
}

impl Drop for Checkout {
    // Dropping the Discard may run a Jac release callback, also while unwinding
    // from a panic. Callbacks must not unwind (see retained_open), so a panic
    // inside one is not recoverable here.
    fn drop(&mut self) {
        let Some(runtime) = self.runtime.take() else { return };
        let discard = WINDOWS.with(|windows| {
            let mut registry = windows.borrow_mut();
            if self.completed {
                registry.check_in(self.slot, runtime)
            } else {
                registry.abandon(self.slot, runtime)
            }
        });
        drop(discard);
    }
}
