//! Research fixture: real Rune layout, input, rune-kit and a retained ABI callback.
//! This is not a Jac JSX backend or a complete application integration.

use std::{cell::RefCell, collections::HashMap, ffi::c_void};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::atomic::{AtomicI64, Ordering};

use rune::{AppSpec, Cx, El, Env, Runtime, col, el, text};

mod callback_token;
mod callback_root;
use callback_root::CallbackRoot;
use callback_token::CallbackToken;

struct Dispatch {
    context: *mut c_void,
    callback: extern "C" fn(*mut c_void) -> i64,
    release: Option<extern "C" fn(*mut c_void)>,
}

impl Drop for Dispatch {
    fn drop(&mut self) {
        if let Some(release) = self.release {
            release(self.context);
        }
    }
}

#[derive(Default)]
struct State {
    on: bool,
    callbacks: Option<CallbackRoot<Dispatch>>,
    token: Option<CallbackToken>,
    received: i64,
    live: Option<live_window::Root>,
    replacement: Option<Dispatch>,
}

impl State {
    fn dispatch(&mut self, token: &CallbackToken) {
        if let Some(root) = &self.live {
            self.received = root.invoke(token).unwrap_or(self.received);
        } else if let Some(dispatch) = self.callbacks.as_ref().and_then(|root| root.lookup(token)) {
            self.received = (dispatch.callback)(dispatch.context);
        }
    }
}

fn view(state: &State, _: &mut Cx<State>) -> El {
    let theme = rune::tok::theme(true);
    let token = state.token.clone();
    col()
        .w_full()
        .h_full()
        .gap(12.0)
        .fill(theme.bg)
        .child(text(if state.on { "Rune: on" } else { "Rune: off" }).color(theme.text))
        .child(
            el()
                .key("switch")
                .label("Toggle")
                .size(120.0, 40.0)
                .center()
                .fill(rune::tok::accent(0, true))
                .child(text("Toggle").color(theme.text))
                .on_press(move |state: &mut State| {
                    state.on = !state.on;
                    if let Some(token) = &token {
                        state.dispatch(token);
                    }
                }),
        )
        .child(
            rune_kit::Switch::new(state.on)
                .label("Rune-kit switch")
                .build(&rune_kit::Kit::neutral(true)),
        )
}

struct Session {
    runtime: Option<Runtime<State>>,
    pending_click: bool,
    time: f64,
}

impl Session {
    fn new(dispatch: Dispatch) -> Self {
        let mut callbacks = CallbackRoot::new();
        let token = callbacks.register(1, dispatch);
        let state = State { callbacks: Some(callbacks), token: Some(token), ..State::default() };
        Self {
            runtime: Some(Runtime::new(state, view, (320.0, 240.0), Env::new(true, 1.0))),
            pending_click: false,
            time: 0.0,
        }
    }

    fn step(&mut self) {
        let runtime = self.runtime.as_mut().unwrap();
        runtime.frame(self.time);
        if std::mem::take(&mut self.pending_click) {
            let (x, y) = runtime.find("switch").expect("switch was laid out");
            runtime.pointer_down(x, y);
            runtime.pointer_up(x, y);
            self.time += 1.0 / 60.0;
            runtime.frame(self.time);
        }
        self.time += 1.0 / 60.0;
        runtime.state.callbacks.as_mut().unwrap().drain();
    }

    fn result(&self) -> i64 {
        self.runtime.as_ref().unwrap().state.received
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        let mut runtime = self.runtime.take().unwrap();
        if let Some(token) = runtime.state.token.take() {
            token.retire();
        }
        let mut callbacks = runtime.state.callbacks.take().unwrap();
        drop(runtime);
        callbacks.drain();
        debug_assert!(callbacks.is_empty());
    }
}

const OK: i64 = 0;
const REJECTED: i64 = -1;
const UNWOUND: i64 = -2;
static NEXT_SESSION: AtomicI64 = AtomicI64::new(1);

thread_local! {
    static SESSIONS: RefCell<HashMap<i64, Session>> = RefCell::default();
}

fn boundary(operation: impl FnOnce(&mut HashMap<i64, Session>) -> i64) -> i64 {
    catch_unwind(AssertUnwindSafe(|| {
        SESSIONS.try_with(|sessions| {
            match sessions.try_borrow_mut() {
                Ok(mut sessions) => operation(&mut sessions),
                Err(_) => REJECTED,
            }
        }).unwrap_or(REJECTED)
    })).unwrap_or(UNWOUND)
}

fn session_turn(handle: i64, turn: impl FnOnce(&mut Session) -> i64) -> i64 {
    boundary(|sessions| {
        let Some(session) = sessions.get_mut(&handle) else { return REJECTED };
        match catch_unwind(AssertUnwindSafe(|| turn(session))) {
            Ok(result) => result,
            Err(_) => {
                drop(sessions.remove(&handle));
                UNWOUND
            }
        }
    })
}

/// Owns `context` from entry, including on failure. Returns a positive handle,
/// -1 for rejection, or -2 for Rust unwind. No callback runs until a later step.
/// Use the handle only on this thread and close before unloading the library.
/// Calls made from a callback or release trampoline are rejected. Foreign
/// trampolines must contain their own exceptions; aborts are not caught.
#[unsafe(no_mangle)]
pub extern "C" fn rune_session_register(
    context: *mut c_void,
    callback: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    let dispatch = Dispatch { context, callback, release: Some(release) };
    boundary(move |sessions| {
        let Ok(handle) = NEXT_SESSION.try_update(Ordering::Relaxed, Ordering::Relaxed, |id| id.checked_add(1))
        else { return REJECTED };
        sessions.insert(handle, Session::new(dispatch));
        handle
    })
}

/// Queues one click without dispatching it. A second pending click is rejected.
#[unsafe(no_mangle)]
pub extern "C" fn rune_session_click(handle: i64) -> i64 {
    session_turn(handle, |session| {
        if session.pending_click {
            return REJECTED;
        }
        session.pending_click = true;
        OK
    })
}

/// Runs a frame and consumes any queued click. An unwind closes the session.
/// All status operations return 0, -1 (rejected), or -2 (Rust unwind).
#[unsafe(no_mangle)]
pub extern "C" fn rune_session_step(handle: i64) -> i64 {
    session_turn(handle, |session| {
        session.step();
        OK
    })
}

/// Read only after a successful step that consumed a click. The payload uses
/// the full i64 range; only the step's return value is a dispatch status.
#[unsafe(no_mangle)]
pub extern "C" fn rune_session_result(handle: i64) -> i64 {
    session_turn(handle, |session| session.result())
}

/// Invalidates the handle and discards queued work before releasing its context.
#[unsafe(no_mangle)]
pub extern "C" fn rune_session_close(handle: i64) -> i64 {
    boundary(|sessions| match sessions.remove(&handle) {
        Some(session) => {
            drop(session);
            OK
        }
        None => REJECTED,
    })
}

fn check(dispatch: Dispatch) -> i64 {
    let mut session = Session::new(dispatch);
    session.pending_click = true;
    session.step();
    assert!(session.runtime.as_ref().unwrap().state.on);
    session.result()
}

/// Synchronous ownership transfer. On normal return, the calling thread
/// drains the release after dropping the runtime and its retained handlers.
/// A Rust unwind returns `i64::MIN`; aborts and unwinding through foreign
/// trampolines are not contained by this boundary.
#[unsafe(no_mangle)]
pub extern "C" fn rune_check_owned(
    context: *mut c_void,
    callback: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    std::panic::catch_unwind(|| check(Dispatch { context, callback, release: Some(release) }))
        .unwrap_or(i64::MIN)
}

/// The caller owns the callback context until this synchronous function returns.
/// The Rune runtime and all of its retained closures are dropped before return.
#[unsafe(no_mangle)]
pub extern "C" fn rune_check(
    context: *mut c_void,
    callback: extern "C" fn(*mut c_void) -> i64,
) -> i64 {
    std::panic::catch_unwind(|| check(Dispatch { context, callback, release: None }))
        .unwrap_or(i64::MIN)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    struct Counts {
        calls: Cell<i64>,
        releases: Cell<u32>,
    }

    extern "C" fn invoke(context: *mut c_void) -> i64 {
        let counts = unsafe { &*context.cast::<Counts>() };
        counts.calls.set(counts.calls.get() + 1);
        counts.calls.get()
    }

    extern "C" fn release(context: *mut c_void) {
        let counts = unsafe { &*context.cast::<Counts>() };
        counts.releases.set(counts.releases.get() + 1);
    }

    #[test]
    fn unwound_turn_retires_session_and_releases_context_once() {
        struct CloseOnDrop(i64);
        impl Drop for CloseOnDrop {
            fn drop(&mut self) {
                rune_session_close(self.0);
            }
        }

        let counts = Counts { calls: Cell::new(0), releases: Cell::new(0) };
        let context = std::ptr::from_ref(&counts).cast_mut().cast();
        let handle = rune_session_register(context, invoke, release);
        let _cleanup = CloseOnDrop(handle);
        assert!(handle > 0);
        assert_eq!(rune_session_click(handle), OK);
        assert_eq!(rune_session_click(handle), REJECTED);
        assert_eq!(std::thread::spawn(move || rune_session_step(handle)).join().unwrap(), REJECTED);
        assert_eq!(counts.releases.get(), 0);
        assert_eq!(session_turn(handle, |_| panic!("injected Rust turn failure")), UNWOUND);
        assert_eq!(counts.calls.get(), 0);
        assert_eq!(counts.releases.get(), 1);
        assert_eq!(rune_session_step(handle), REJECTED);
        assert_eq!(rune_session_close(handle), REJECTED);
        assert_eq!(counts.releases.get(), 1);
    }

    #[test]
    fn rune_commit_replaces_handler_and_releases_old_context_during_a_turn() {
        let old = Counts { calls: Cell::new(0), releases: Cell::new(0) };
        let new = Counts { calls: Cell::new(0), releases: Cell::new(0) };
        let dispatch = |counts: &Counts| Dispatch {
            context: std::ptr::from_ref(counts).cast_mut().cast(),
            callback: invoke,
            release: Some(release),
        };
        let mut callbacks = CallbackRoot::new();
        let token = callbacks.register(1, dispatch(&old));
        let state = State { callbacks: Some(callbacks), token: Some(token), ..State::default() };
        let mut runtime = Runtime::new(state, view, (320.0, 240.0), Env::new(true, 1.0));
        let click = |runtime: &mut Runtime<State>| {
            let (x, y) = runtime.find("switch").unwrap();
            runtime.pointer_down(x, y);
            runtime.pointer_up(x, y);
        };
        runtime.frame(0.0);
        click(&mut runtime);
        runtime.frame(1.0 / 60.0);
        assert_eq!(old.calls.get(), 1);

        runtime.state.token.take().unwrap().retire();
        let callbacks = runtime.state.callbacks.as_mut().unwrap();
        runtime.state.token = Some(callbacks.register(1, dispatch(&new)));
        assert_eq!(old.releases.get(), 0);
        runtime.invalidate();
        runtime.frame(2.0 / 60.0);
        runtime.state.callbacks.as_mut().unwrap().drain();
        assert_eq!(old.releases.get(), 1);
        click(&mut runtime);
        runtime.frame(3.0 / 60.0);
        assert_eq!(old.calls.get(), 1);
        assert_eq!(new.calls.get(), 1);
        assert_eq!(new.releases.get(), 0);

        let mut callbacks = runtime.state.callbacks.take().unwrap();
        drop(runtime);
        callbacks.drain();
        assert!(callbacks.is_empty());
        assert_eq!(new.releases.get(), 1);
    }
}

pub fn run_app() {
    rune::run(AppSpec::new("Rune interop probe", (320.0, 240.0), State::default, view));
}

mod live_window;
pub use live_window::run_live_window;
