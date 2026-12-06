//! Native linking baseline. General typed bindings and ownership are separate gates.

use std::ffi::c_void;

use rune::{AppSpec, Cx, El, Env, Runtime, Tx};

// Re-exported so Jac can import and construct them (neojac binds a type only
// when the module exposes it).
pub use rune_kit::{Kit, Switch};

#[derive(Default)]
struct State {
    on: bool,
    context: *mut c_void,
    callback: Option<extern "C" fn(*mut c_void) -> i64>,
    received: i64,
    retained: Option<std::rc::Rc<Callback>>,
}

fn view(state: &State, _: &mut Cx<State>) -> El {
    let theme = rune::tok::theme(true);
    col()
        .w_full()
        .h_full()
        .gap(12.0)
        .fill(theme.bg)
        .child(text(if state.on { "Rune: on" } else { "Rune: off" }).color(theme.text))
        .child(
            el().key("switch")
                .label("Toggle")
                .size(120.0, 40.0)
                .center()
                .fill(rune::tok::accent(0, true))
                .child(text("Toggle").color(theme.text))
                .on_press(move |state: &mut State| {
                    state.on = !state.on;
                    // Read the handler from the state: the view does not hold a
                    // second reference, so replacing it drops the old one now.
                    if let Some(callback) = &state.retained {
                        // Dispatch holds its own counted share of the token for
                        // the length of the call. A handler cannot replace or
                        // close its own registration today (the runtime is out
                        // of the registry while it runs, so those return -2);
                        // the share keeps the context alive if a later change
                        // lets it, and the counters record every share.
                        let dispatch = Callback::share(callback);
                        state.received = dispatch.fire();
                    } else if let Some(callback) = state.callback {
                        state.received = callback(state.context);
                    }
                }),
        )
        .child(
            rune_kit::Switch::new(state.on)
                .label("Rune-kit switch")
                .build(&rune_kit::Kit::neutral(true)),
        )
}

fn check(context: *mut c_void, callback: extern "C" fn(*mut c_void) -> i64) -> i64 {
    let state = State {
        context,
        callback: Some(callback),
        ..State::default()
    };
    let mut runtime = Runtime::new(state, view, (320.0, 240.0), Env::new(true, 1.0));
    runtime.frame(0.0);
    println!(
        "center_before={:?}; state=false",
        runtime.find("switch").expect("switch layout")
    );
    let (x, y) = runtime.find("switch").expect("switch was laid out");
    runtime.pointer_down(x, y);
    runtime.pointer_up(x, y);
    runtime.frame(1.0 / 60.0);
    assert!(runtime.state.on, "retained input handler must update state");
    println!(
        "center_after={:?}; state=true",
        runtime.find("switch").expect("switch layout")
    );
    runtime.state.received
}

/// The caller owns the callback context until this synchronous function returns.
/// The Rune runtime and all of its retained closures are dropped before return.
#[unsafe(no_mangle)]
pub extern "C" fn rune_check(
    context: *mut c_void,
    callback: extern "C" fn(*mut c_void) -> i64,
) -> i64 {
    guard(|| check(context, callback))
}

pub fn run_app() {
    rune::run(AppSpec::new(
        "Jac/Rune native baseline",
        (320.0, 240.0),
        State::default,
        view,
    ));
}

mod counters;
mod registry;

pub use counters::*;

use std::cell::RefCell;
use std::sync::atomic::{AtomicI64, Ordering};

use counters::{CALLBACK_ERRORS, NEXT_ID, TOKEN_FINAL_DROPS, TURN_DEPTH, TURN_ENTERS, TURN_LEAVES};
use counters::{WAIT_DEPTH, WAIT_ENTERS, WAIT_LEAVES, WAIT_MAX_DEPTH};
use registry::{Callback, Checkout, PENDING_RELEASES, SHUT_DOWN, WINDOWS, finish_release};

/// Status codes the extern functions return instead of a result.
const FAILED: i64 = -1; // a Rust panic was contained
const CLOSED: i64 = -2; // stale, closed or unknown handle on this thread
const SHUT_DOWN_STATUS: i64 = -3; // work after retained_shutdown completed: rejected, not queued
const BUSY: i64 = -4; // retained_shutdown while a dispatch is running: nothing changed
/// What a Jac dispatcher returns for a handler that raised (contained in Jac).
const CALLBACK_ERROR: i64 = -10;

/// Runs one extern function body and turns a panic into FAILED, so no unwind
/// crosses the C boundary.
fn guard(body: impl FnOnce() -> i64) -> i64 {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(body)).unwrap_or(FAILED)
}

/// Rune's per-turn hooks (App::turn_scope): called before and after each turn of
/// the window's event handling. Rune guarantees turns do not overlap; the
/// counters let a test see that every turn entered was left.
fn turn_enter(_: &mut App) {
    TURN_ENTERS.fetch_add(1, Ordering::SeqCst);
    TURN_DEPTH.fetch_add(1, Ordering::SeqCst);
}

fn turn_leave(_: &mut App) {
    TURN_DEPTH.fetch_sub(1, Ordering::SeqCst);
    TURN_LEAVES.fetch_add(1, Ordering::SeqCst);
}

/// Marks one foreign wait (a Rust call Jac enters with `wait flow`, or a
/// callback running inside one). The guard leaves on every return path,
/// including unwinding, so a balanced counter means every enter was left.
struct WaitGuard;
impl WaitGuard {
    fn enter() -> Self {
        WAIT_ENTERS.fetch_add(1, Ordering::SeqCst);
        let depth = WAIT_DEPTH.fetch_add(1, Ordering::SeqCst) + 1;
        WAIT_MAX_DEPTH.fetch_max(depth, Ordering::SeqCst);
        WaitGuard
    }
}
impl Drop for WaitGuard {
    fn drop(&mut self) {
        WAIT_DEPTH.fetch_sub(1, Ordering::SeqCst);
        WAIT_LEAVES.fetch_add(1, Ordering::SeqCst);
    }
}

/// Transfers one held context to a UI-thread-owned registration, even on failure.
/// Both callbacks must contain their own exceptions and must not unwind.
/// Returns a handle (generation 1), or FAILED.
#[unsafe(no_mangle)]
pub extern "C" fn retained_open(
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    let callback = Callback::new(context, fire, release);
    guard(|| {
        if SHUT_DOWN.load(Ordering::SeqCst) {
            return SHUT_DOWN_STATUS; // the context is released when `callback` drops
        }
        let slot = u32::try_from(NEXT_ID.fetch_add(1, Ordering::Relaxed))
            .expect("registration IDs exhausted");
        let mut runtime = Runtime::new(
            State {
                retained: Some(callback),
                ..State::default()
            },
            view,
            (320.0, 240.0),
            Env::new(true, 1.0),
        );
        runtime.frame(0.0);
        WINDOWS.with(|windows| windows.borrow_mut().open(slot, runtime))
    })
}

/// Stale, closed and other-thread handles reject without reading a Jac pointer.
#[unsafe(no_mangle)]
pub extern "C" fn retained_click(id: i64) -> i64 {
    guard(|| {
        if SHUT_DOWN.load(Ordering::SeqCst) {
            return SHUT_DOWN_STATUS;
        }
        let Some(mut held) = Checkout::take(id) else {
            return CLOSED;
        };
        let runtime = held.runtime();
        let (x, y) = runtime.find("switch").expect("switch layout");
        runtime.pointer_down(x, y);
        runtime.pointer_up(x, y);
        runtime.frame(1.0 / 60.0);
        let result = runtime.state.received;
        if result == CALLBACK_ERROR {
            CALLBACK_ERRORS.fetch_add(1, Ordering::SeqCst);
        }
        result
    })
}

/// Test hook: takes the registration out like a click and panics, to prove a
/// panic leaves the counters balanced and the handle closed.
#[cfg(feature = "proof-counters")]
pub fn retained_click_panicking(id: i64) -> i64 {
    guard(|| {
        let Some(_held) = Checkout::take(id) else {
            return CLOSED;
        };
        panic!("injected panic while a registration is checked out");
    })
}

/// Replaces the handler a live registration holds and advances its generation.
/// Returns the new handle; the old handle is stale and reaches nothing. The old
/// context is released at the swap, or when a running dispatch returns. A stale,
/// closed or other-thread handle returns CLOSED and releases the context given.
#[unsafe(no_mangle)]
pub extern "C" fn retained_replace(
    id: i64,
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    guard(|| {
        // The new context is owned from here on, even when the handle is gone.
        let replacement = Callback::new(context, fire, release);
        if SHUT_DOWN.load(Ordering::SeqCst) {
            drop(replacement);
            return SHUT_DOWN_STATUS;
        }
        let outcome = WINDOWS.with(|windows| windows.borrow_mut().replace(id, replacement));
        match outcome {
            Ok((handle, discard)) => {
                drop(discard);
                handle
            }
            Err(rejected) => {
                drop(rejected);
                CLOSED
            }
        }
    })
}

/// Closes a handle: 0, or CLOSED when it is stale, closed or unknown. A handler
/// may close its own handle; the registration is then released when its
/// dispatch returns. Must run on the registering thread before the Jac runtime
/// retires.
#[unsafe(no_mangle)]
pub extern "C" fn retained_close(id: i64) -> i64 {
    guard(|| if SHUT_DOWN.load(Ordering::SeqCst) { SHUT_DOWN_STATUS } else { match WINDOWS.with(|windows| windows.borrow_mut().close(id)) {
        Some(discard) => {
            drop(discard);
            0
        }
        None => CLOSED,
    } })
}

/// Ordered shutdown, on the registering thread. If a dispatch is running it
/// returns BUSY and changes nothing (a handler may retry after it returns).
/// Otherwise: new work is rejected from now on (SHUT_DOWN_STATUS, never queued),
/// every retained runtime, its handlers and its tree are dropped, the releases
/// queued by ended threads are run, and the number of Jac releases run is
/// returned. A second call returns 0.
#[unsafe(no_mangle)]
pub extern "C" fn retained_shutdown() -> i64 {
    guard(|| {
        let discards = match WINDOWS.with(|windows| windows.borrow_mut().shutdown()) {
            Ok(discards) => discards,
            Err(()) => return BUSY,
        };
        SHUT_DOWN.store(true, Ordering::SeqCst);
        let before = TOKEN_FINAL_DROPS.load(Ordering::SeqCst);
        drop(discards);
        retained_drain_releases();
        TOKEN_FINAL_DROPS.load(Ordering::SeqCst) - before
    })
}

/// Test hook: registers on a new thread that then ends without closing, so its
/// registry's destructor runs there. Returns the handle (reachable from no other
/// thread) or FAILED.
#[cfg(feature = "proof-counters")]
#[unsafe(no_mangle)]
pub extern "C" fn retained_open_and_exit_thread(
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    // The pointer is only carried across, never dereferenced by this thread.
    let carried = context as usize;
    std::thread::spawn(move || retained_open(carried as *mut c_void, fire, release))
        .join()
        .unwrap_or(FAILED)
}

/// Runs the releases an ending thread queued, on the calling (live Jac) thread.
/// Returns how many ran.
#[unsafe(no_mangle)]
pub extern "C" fn retained_drain_releases() -> i64 {
    guard(|| {
        let queued = std::mem::take(
            &mut *PENDING_RELEASES.lock().unwrap_or_else(|poisoned| poisoned.into_inner()),
        );
        let count = queued.len() as i64;
        for pending in queued {
            finish_release(pending.context, pending.release);
        }
        count
    })
}

// --- the facade the program builds its tree with -------------------------
//
// `direct_tree.jac` calls `El`'s own methods through a value this crate
// returns, which 0.6.1 binds. The free functions below remain for the cases a
// program does not spell as a method (the React-style helpers), and for the
// older neat form of the same tree.

/// A process-wide counter a `flow` worker advances while a Rust call holds
/// Rune. A plain Rust call keeps the program's lock; `wait flow` releases it.
static TICKS: AtomicI64 = AtomicI64::new(0);

pub fn tick() {
    TICKS.fetch_add(1, Ordering::Relaxed);
}

pub fn ticks() -> i64 {
    TICKS.load(Ordering::Relaxed)
}

pub fn col() -> El {
    rune::el::col()
}

pub fn el() -> El {
    rune::el::el()
}

pub fn text(content: impl Into<String>) -> El {
    rune::el::text(content)
}

pub fn w_full(e: El) -> El {
    e.w_full()
}

pub fn h_full(e: El) -> El {
    e.h_full()
}

pub fn gap(e: El, g: f64) -> El {
    e.gap(g as f32)
}

pub fn key(e: El, k: impl Into<String>) -> El {
    e.key(k)
}

pub fn label(e: El, l: impl Into<String>) -> El {
    e.label(l)
}

pub fn size(e: El, w: f64, h: f64) -> El {
    e.size(w as f32, h as f32)
}

pub fn center(e: El) -> El {
    e.center()
}

pub fn child(e: El, c: El) -> El {
    e.child(c)
}

pub struct TreeApp {
    pub tree: Option<El>,
}

fn view_stored(state: &TreeApp, _cx: &mut Cx<TreeApp>) -> El {
    state.tree.clone().unwrap_or_else(rune::el::el)
}

/// Lays out a tree the program built and reports the keyed element's centre.
pub fn measure(tree: El) -> String {
    let mut rt = Runtime::new(
        TreeApp { tree: Some(tree) },
        view_stored,
        (320.0, 240.0),
        Env::new(true, 1.0),
    );
    rt.frame(0.0);
    match rt.find("switch") {
        Some((x, y)) => format!("center=({x}, {y})"),
        None => "center=none".to_string(),
    }
}

/// Runs real Rune frames for `millis`, sleeping between them. A Jac
/// `wait flow pump(...)` releases the program's lock for its duration, so a
/// `flow` worker runs meanwhile; returns the number of frames drawn.
pub fn pump(millis: u64) -> i64 {
    let _wait = WaitGuard::enter();
    let mut rt = Runtime::new(
        TreeApp { tree: None },
        view_stored,
        (320.0, 240.0),
        Env::new(true, 1.0),
    );
    let started = std::time::Instant::now();
    let mut elapsed = 0.0f64;
    let mut frames = 0i64;
    while started.elapsed() < std::time::Duration::from_millis(millis) {
        rt.frame(elapsed);
        elapsed += 1.0 / 60.0;
        frames += 1;
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    frames
}

/// Pumps real Rune frames until the worker-owned counter reaches target, then
/// returns the frames drawn. Returns -1 when timeout_ms passes first: a barrier
/// on the worker's own progress, bounded, not an inference from a fixed sleep.
pub fn pump_until(target: i64, timeout_ms: u64) -> i64 {
    let _wait = WaitGuard::enter();
    let mut rt = Runtime::new(
        TreeApp { tree: None },
        view_stored,
        (320.0, 240.0),
        Env::new(true, 1.0),
    );
    let started = std::time::Instant::now();
    let mut elapsed = 0.0f64;
    let mut frames = 0i64;
    loop {
        rt.frame(elapsed);
        elapsed += 1.0 / 60.0;
        frames += 1;
        if ticks() >= target {
            return frames;
        }
        if started.elapsed() >= std::time::Duration::from_millis(timeout_ms) {
            return -1;
        }
        std::thread::sleep(std::time::Duration::from_millis(5));
    }
}

/// Like pump, but dispatches the retained registration id once, from
/// inside the wait after a third of millis, then keeps drawing frames until millis have passed. The
/// callback re-enters Jac while this call is a foreign wait, so it can wait
/// again (nested). Returns the callback's result, or -2 for a closed handle.
pub fn pump_click(id: i64, millis: u64) -> i64 {
    let _wait = WaitGuard::enter();
    let mut rt = Runtime::new(
        TreeApp { tree: None },
        view_stored,
        (320.0, 240.0),
        Env::new(true, 1.0),
    );
    let started = std::time::Instant::now();
    let dispatch_at = std::time::Duration::from_millis(millis / 3);
    let mut elapsed = 0.0f64;
    let mut result = None;
    // Frames first, so the wait has run (and released the lock) before the
    // callback does; then one dispatch from inside the wait; then frames again.
    while started.elapsed() < std::time::Duration::from_millis(millis) {
        rt.frame(elapsed);
        elapsed += 1.0 / 60.0;
        if result.is_none() && started.elapsed() >= dispatch_at {
            result = Some(retained_click(id));
        }
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    result.unwrap_or_else(|| retained_click(id))
}

// --- a retained Jac callback ---------------------------------------------
//
// Rune's handler takes `impl Fn(&mut S)`: a closure it keeps and calls when
// the element is pressed. The Jac closure is kept inside it, so it runs after
// everything that registered it has returned.

/// The state Rune's runtime holds while the program's tree runs.
pub struct App {
    tree: Option<El>,
    pub received: i64,
    quit_after: f64,
}

impl Default for App {
    fn default() -> Self {
        App { tree: None, received: -1, quit_after: 0.0 }
    }
}

fn view_app(state: &App, _cx: &mut Cx<App>) -> El {
    state.tree.clone().unwrap_or_else(rune::el::el)
}

/// Attaches a handler Rust keeps: `f` is a Jac closure and outlives this call.
pub fn on_press(e: El, f: impl Fn() -> i64 + 'static) -> El {
    e.on_press::<App>(move |app: &mut App| {
        app.received = f();
    })
}

/// Lays the tree out, presses the keyed element twice, and reports both runs.
pub fn press(tree: El, key: impl Into<String>) -> String {
    let mut rt = Runtime::new(
        App { tree: Some(tree), ..App::default() },
        view_app,
        (320.0, 240.0),
        Env::new(true, 1.0),
    );
    let k = key.into();
    rt.frame(0.0);
    let (x, y) = match rt.find(&k) {
        Some(p) => p,
        None => return format!("key {k} not laid out"),
    };
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(1.0 / 60.0);
    let first = rt.state.received;
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(1.0 / 60.0);
    format!("center=({x}, {y}) first={first} second={}", rt.state.received)
}

// --- themed Rust-vs-Jac tree parity -------------------------------------
//
// The reference is the Rust app's own `view(State::default(), Cx)`: Rune's
// `Cx` has no public constructor, so it stays Rust-side and Jac never builds
// one. Jac gets typed `Color`/`Theme` values, reads their fields and passes them
// to `El::fill`/`El::color`; the helpers below only dump both trees.

pub use rune::color::Color;
pub use rune::tok::Theme;

/// Thin wrappers over `rune::tok`; Jac receives the typed values.
pub fn tok_theme(dark: bool) -> Theme {
    rune::tok::theme(dark)
}

/// neojac 0.6.1 binds a type's methods but not its fields (`theme.bg` is
/// E1030 in Jac), so the two fields the reference view reads get getters.
pub fn theme_bg(theme: Theme) -> Color {
    theme.bg
}

pub fn theme_text(theme: Theme) -> Color {
    theme.text
}

pub fn tok_accent(index: i64, dark: bool) -> Color {
    rune::tok::accent(index.rem_euclid(6) as usize, dark)
}

/// `Color::hex()` of the tokens the reference `view` uses, in a fixed order.
pub fn themed_reference_tokens() -> String {
    let theme = rune::tok::theme(true);
    format!(
        "bg={} text={} accent={}",
        theme.bg.hex(),
        theme.text.hex(),
        rune::tok::accent(0, true).hex()
    )
}

/// Rune's nested accessibility JSON (roles, keys, names, states, bounds) and
/// its flat `a11y_json` list, joined by a newline.
fn tree_json<S: 'static>(rt: &Runtime<S>) -> String {
    format!("{}\n{}", rt.accessibility_json(), rt.a11y_json())
}

/// The reference: the Rust `view` over `State::default()`, laid out like `check`.
pub fn themed_reference_json() -> String {
    let mut rt = Runtime::new(State::default(), view, (320.0, 240.0), Env::new(true, 1.0));
    rt.frame(0.0);
    tree_json(&rt)
}

/// The same dump for a tree the program built, under the same configuration.
pub fn themed_jac_json(tree: El) -> String {
    let mut rt = Runtime::new(
        App {
            tree: Some(tree),
            ..App::default()
        },
        view_app,
        (320.0, 240.0),
        Env::new(true, 1.0),
    );
    rt.frame(0.0);
    tree_json(&rt)
}

// --- a real window on Rune's own event loop ------------------------------
//
// `run_app` above takes the Rust view. This one runs a tree the program built
// and quits itself after a deadline, so a batch job can prove an interactive
// window without a human closing it.

thread_local! {
    static PENDING_WINDOW: RefCell<Option<(El, f64)>> = const { RefCell::new(None) };
}

fn window_init() -> App {
    let (tree, quit_after) = PENDING_WINDOW
        .with(|pending| pending.borrow_mut().take())
        .expect("run_window installs a tree before the event loop starts");
    App { tree: Some(tree), quit_after, ..App::default() }
}

fn window_poll(app: &mut App, clock: f64, tx: &mut Tx) -> bool {
    if clock >= app.quit_after {
        tx.quit();
        return true;
    }
    // Keep the loop ticking so the deadline is checked while the app is idle.
    tx.wake_after(std::time::Duration::from_millis(100));
    false
}

/// Installs the tree and deadline for the next `run_staged_window`. A plain
/// call: `El` is not sendable, so it cannot be an argument of a foreign task.
pub fn stage_window(tree: El, seconds: f64) {
    PENDING_WINDOW.with(|pending| *pending.borrow_mut() = Some((tree, seconds)));
}

/// Opens a real window on the tree `stage_window` installed, runs Rune's event
/// loop, and quits after its deadline. No arguments, so Jac can call it with
/// `wait flow` and release the program's lock while the loop runs; a `flow`
/// worker keeps running meanwhile, and a callback takes the lock again.
pub fn run_staged_window() {
    rune::orderly_exit();
    let mut spec = AppSpec::new("Jac/Rune native window", (320.0, 240.0), window_init, view_app);
    spec.poll = Some(window_poll);
    rune::App::new(spec).turn_scope(turn_enter, turn_leave).run();
}

/// Opens a real window, runs Rune's event loop over the tree, and quits after
/// `seconds`. Returns after the runtime and the handlers it kept are dropped,
/// so the caller can observe state the handlers changed. Rune's default quit
/// ends the process without destructors; `orderly_exit` makes `run` return.
pub fn run_window(tree: El, seconds: f64) {
    stage_window(tree, seconds);
    run_staged_window();
}
