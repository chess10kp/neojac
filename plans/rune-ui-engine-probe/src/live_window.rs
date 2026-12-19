//! Single native window. The owner outside Rune keeps the callback registry
//! alive until the event loop has dropped its runtime and retained handlers.

use std::{cell::RefCell, ffi::c_void, rc::Rc};

use rune::{App, AppSpec, Key, KeyEvent, Tx};

use super::{CallbackRoot, CallbackToken, Dispatch, State, view};

#[derive(Clone)]
pub(super) struct Root(Rc<RefCell<CallbackRoot<Dispatch>>>);

impl Root {
    pub(super) fn invoke(&self, token: &CallbackToken) -> Option<i64> {
        let root = self.0.borrow();
        let dispatch = root.lookup(token)?;
        let value = (dispatch.callback)(dispatch.context);
        println!("window invoke {value}");
        Some(value)
    }

    fn register(&self, dispatch: Dispatch) -> CallbackToken {
        self.0.borrow_mut().register(1, dispatch)
    }
}

fn poll(state: &mut State, _: f64, _: &mut Tx) -> bool {
    // Poll follows press dispatch and precedes commit. Replace the first
    // registration once, so the live turn drain has real retirement work.
    if !state.on || state.token.is_none() {
        return false;
    }
    let Some(replacement) = state.replacement.take() else { return false };
    state.token.take().unwrap().retire();
    state.token = Some(state.live.as_ref().unwrap().register(replacement));
    true
}

fn drain_turn(state: &mut State) {
    // Once close has retired the current token, defer to the final drain.
    if state.token.is_some() && state.live.as_ref().unwrap().0.borrow_mut().drain() == 1 {
        println!("window turn: retired callback released");
    }
}

fn close(state: &mut State, _: &mut Tx) {
    if let Some(token) = state.token.take() {
        token.retire();
    }
}

fn on_key(_: &mut State, event: &KeyEvent, tx: &mut Tx) -> bool {
    if event.key == Key::Escape {
        tx.close_window();
        true
    } else {
        false
    }
}

/// Run the standalone fixture on the main thread. Switches Rune's process-wide
/// exit policy to orderly teardown so the final drain can run after the loop.
pub fn run_live_window() -> Result<(), String> {
    extern "C" fn invoke(context: *mut c_void) -> i64 {
        unsafe { *context.cast::<i64>() }
    }
    extern "C" fn release(context: *mut c_void) {
        let value = unsafe { Box::from_raw(context.cast::<i64>()) };
        println!("window release {value}");
    }
    let owned = |value: i64| Dispatch {
        context: Box::into_raw(Box::new(value)).cast(), callback: invoke, release: Some(release),
    };
    run_owned(owned(42), owned(43))
}

/// Synchronously takes both held contexts, including on failure. Call on the
/// main thread in a fresh process (winit allows one event loop per process).
/// Trampolines run on that thread and must contain their own exceptions.
#[unsafe(no_mangle)]
pub extern "C" fn rune_window_run_owned(
    initial: *mut c_void,
    replacement: *mut c_void,
    callback: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    let owned = |context| Dispatch { context, callback, release: Some(release) };
    std::panic::catch_unwind(|| match run_owned(owned(initial), owned(replacement)) {
        Ok(()) => super::OK,
        Err(error) => {
            eprintln!("Rune window failed: {error}");
            super::REJECTED
        }
    }).unwrap_or(super::UNWOUND)
}

fn run_owned(initial: Dispatch, replacement: Dispatch) -> Result<(), String> {
    // Rune's default fast exit skips runtime destructors and never returns.
    rune::orderly_exit();
    let root = Root(Rc::new(RefCell::new(CallbackRoot::new())));
    let window_root = root.clone();
    let mut spec = AppSpec::new("Rune callback lifecycle", (320.0, 240.0), State::default, view);
    spec.poll = Some(poll);
    spec.on_key = Some(on_key);
    let result = App::new(spec)
        .init(move || State {
            token: Some(window_root.register(initial)),
            live: Some(window_root),
            replacement: Some(replacement),
            ..State::default()
        })
        .turn_scope(|_| {}, drain_turn)
        .on_close(close)
        .try_run();

    let mut registry = root.0.borrow_mut();
    let released = registry.drain();
    assert!(registry.is_empty(), "live callback registry was not drained");
    if result.is_ok() {
        println!("window shutdown: released {released} registered callback(s)");
        println!("window shutdown: callback registry empty");
    }
    result
}
