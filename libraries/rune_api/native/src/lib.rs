//! Native linking baseline. General typed bindings and ownership are separate gates.

use std::ffi::c_void;

use rune::{AppSpec, Cx, Env, Runtime, Tx};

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

mod async_window;
mod chord_adapter;
mod context_adapter;
mod counters;
mod editor_adapter;
mod text_box;
mod event_adapter;
mod exports;
mod foreign;
mod kit_handle;
mod callbacks;
mod multiple_interests;
#[cfg(target_os = "linux")]
pub mod reactor;
mod registry;
mod runtime_controls;
mod window_config;
mod window_lifecycle;
mod window_services;

pub use counters::*;
pub use async_window::*;
pub use chord_adapter::*;
pub use context_adapter::*;
pub use editor_adapter::*;
pub use text_box::*;
pub use event_adapter::*;
pub use exports::*;
pub use kit_handle::KitHandle;
pub use multiple_interests::*;
pub use window_config::*;
pub use window_lifecycle::*;
pub use window_services::*;

use std::cell::RefCell;
use std::sync::atomic::{AtomicI64, Ordering};

use counters::{CALLBACK_ERRORS, NEXT_ID, TURN_DEPTH, TURN_ENTERS, TURN_LEAVES};
use counters::{POLL_DRAINED, POLL_DRAINS, TURN_DRAINED};
use counters::{WAIT_DEPTH, WAIT_ENTERS, WAIT_LEAVES, WAIT_MAX_DEPTH};
use foreign::{Kind, Route};
use registry::{
    Callback, Checkout, PENDING_RELEASES, SHUT_DOWN, WINDOWS, finish_release, thread_releases,
};

/// Status codes the extern functions return instead of a result.
const FAILED: i64 = -1; // a Rust panic was contained
const CLOSED: i64 = -2; // stale, closed or unknown handle on this thread
const SHUT_DOWN_STATUS: i64 = -3; // work after retained_shutdown completed: rejected, not queued
const BUSY: i64 = -4; // retained_shutdown while a dispatch is running: nothing changed
const TIMED_OUT: i64 = -5; // a foreign-thread request the owning thread did not take in time: nothing ran
const OWNED_ELSEWHERE: i64 = -6; // retained_shutdown while another thread owns registrations: nothing changed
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
    // Requests other threads queued for this (UI) thread's handles run here.
    if !window_queued_close_probe() {
        let ran = retained_drain_requests();
        TURN_DRAINED.fetch_add(ran, Ordering::SeqCst);
    }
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
    if SHUT_DOWN.load(Ordering::SeqCst) {
        // Owned from here on, but released by a drain on a Jac-lock thread, never
        // on this one (it may be a worker without the lock).
        Callback::defer_release(context, release);
        return SHUT_DOWN_STATUS;
    }
    let callback = Callback::new(context, fire, release);
    guard(|| {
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

/// Runs the handler on the thread that owns the handle.
fn click_local(id: i64) -> i64 {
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
    held.complete();
    result
}

fn click_within(id: i64, wait: std::time::Duration) -> i64 {
    guard(|| {
        if SHUT_DOWN.load(Ordering::SeqCst) {
            return SHUT_DOWN_STATUS;
        }
        match foreign::route(id) {
            Route::Unowned => CLOSED,
            Route::Local => click_local(id),
            Route::Foreign => foreign::submit(id, Kind::Click, wait),
        }
    })
}

/// Dispatches the handler. From the owning thread it runs now. From another
/// thread it is queued for the owner (see retained_drain_requests) and this call
/// waits up to two seconds for the answer: the handler never runs on the caller.
/// A caller that holds the Jac program lock must give it up for the wait
/// (`wait flow`), or the owner cannot enter Jac and the call times out (-5).
/// Stale, closed and unowned handles reject without reading a Jac pointer.
#[unsafe(no_mangle)]
pub extern "C" fn retained_click(id: i64) -> i64 {
    click_within(id, foreign::DEFAULT_WAIT)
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

/// Test hook for `main --double-drop-panic`: a panic unwinds out of the body
/// while a guard whose `Drop` panics is live, all inside `guard`'s
/// `catch_unwind`. Rust treats a panic escaping a destructor that runs during
/// unwinding as a panic in cleanup and aborts the process: `catch_unwind`
/// cannot contain it, so this never returns. Run it only in a child process.
#[cfg(feature = "proof-counters")]
pub fn double_drop_panic() -> i64 {
    struct PanicsInDrop;
    impl Drop for PanicsInDrop {
        fn drop(&mut self) {
            panic!("second panic, inside a Drop during unwinding");
        }
    }
    guard(|| {
        let _guard = PanicsInDrop;
        panic!("first panic, unwinding");
    })
}

fn replace_local(id: i64, replacement: std::rc::Rc<Callback>) -> i64 {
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
}

fn replace_within(
    id: i64,
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
    wait: std::time::Duration,
) -> i64 {
    guard(|| {
        if SHUT_DOWN.load(Ordering::SeqCst) {
            // The new context is owned from here on, even when the handle is gone;
            // its release runs in a drain, not on this (possibly lock-free) thread.
            Callback::defer_release(context, release);
            return SHUT_DOWN_STATUS;
        }
        match foreign::route(id) {
            Route::Local => replace_local(id, Callback::new(context, fire, release)),
            Route::Unowned => {
                Callback::defer_release(context, release);
                CLOSED
            }
            Route::Foreign => {
                // The context is counted now and adopted by the owning thread, or
                // queued for release: never released on this thread.
                Callback::count_root();
                let handler = foreign::Handler { context, fire, release };
                foreign::submit(id, Kind::Replace(handler), wait)
            }
        }
    })
}

/// Replaces the handler a live registration holds and advances its generation.
/// Returns the new handle; the old handle is stale and reaches nothing. The old
/// context is released at the swap, or when a running dispatch returns. A closed
/// or unowned handle returns CLOSED, and a shut-down process SHUT_DOWN_STATUS;
/// the context given is then queued and released by the next
/// retained_drain_releases (so the release runs where the Jac lock is held, not
/// on a worker that called this). A stale generation on the calling thread's own
/// registry is released at once, on that thread (gated by the "stale replace leaked the
/// context" check in late_work.jac). From
/// another thread the swap is queued for the owner like retained_click; a
/// context not applied (timeout, closed owner, shutdown) is queued for release.
#[unsafe(no_mangle)]
pub extern "C" fn retained_replace(
    id: i64,
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    replace_within(id, context, fire, release, foreign::DEFAULT_WAIT)
}

fn close_local(id: i64) -> i64 {
    match WINDOWS.with(|windows| windows.borrow_mut().close(id)) {
        Some(discard) => {
            drop(discard);
            0
        }
        None => CLOSED,
    }
}

fn close_within(id: i64, wait: std::time::Duration) -> i64 {
    guard(|| {
        if SHUT_DOWN.load(Ordering::SeqCst) {
            return SHUT_DOWN_STATUS;
        }
        match foreign::route(id) {
            Route::Unowned => CLOSED,
            Route::Local => close_local(id),
            Route::Foreign => foreign::submit(id, Kind::Close, wait),
        }
    })
}

/// Closes a handle: 0, or CLOSED when it is stale, closed or unowned. A handler
/// may close its own handle; the registration is then released when its
/// dispatch returns. From another thread the close is queued for the owner (as
/// retained_click); an owner that never drains leaves the registration open
/// (-5), and an owner thread that ends closes it by dropping its registry.
#[unsafe(no_mangle)]
pub extern "C" fn retained_close(id: i64) -> i64 {
    close_within(id, foreign::DEFAULT_WAIT)
}

/// Runs, on the calling (owning) thread, the requests other threads queued for
/// its handles: click, close and replace, each answered to its waiting caller.
/// Returns how many ran. Called by Jac on a UI thread, and by the window loop's
/// turn hook; a request for another live thread's handle stays queued.
#[unsafe(no_mangle)]
pub extern "C" fn retained_drain_requests() -> i64 {
    guard(|| {
        let mine = foreign::take_mine();
        let count = mine.len() as i64;
        for request in mine {
            let result = guard(|| match &request.kind {
                Kind::Click => click_local(request.handle),
                Kind::Close => close_local(request.handle),
                Kind::Replace(handler) => replace_local(
                    request.handle,
                    Callback::adopt(handler.context, handler.fire, handler.release),
                ),
            });
            request.finish(result);
        }
        count
    })
}

/// Ordered shutdown of the calling thread's registrations. If a dispatch is
/// running it returns BUSY and changes nothing (a handler may retry after it
/// returns). If another live thread still owns registrations it returns
/// OWNED_ELSEWHERE and changes nothing: those can only be closed on their own
/// threads, so that thread must close them (or end) first. The check is a
/// snapshot: a thread that opens concurrently with shutdown is not covered, so
/// stop opening first. Otherwise: new work is rejected from now on
/// (SHUT_DOWN_STATUS, never queued), every retained runtime, its handlers and
/// its tree are dropped, the queued releases (ended threads, queued requests,
/// late opens and replaces) are run, and the number of Jac releases this call
/// ran on this thread is returned. A repeat call also runs releases queued
/// since (a request that lost a race with shutdown) and returns their count.
#[unsafe(no_mangle)]
pub extern "C" fn retained_shutdown() -> i64 {
    guard(|| {
        if foreign::others_own() {
            return OWNED_ELSEWHERE;
        }
        let before = thread_releases();
        let discards = match WINDOWS.with(|windows| windows.borrow_mut().shutdown()) {
            Ok(discards) => discards,
            Err(()) => return BUSY,
        };
        SHUT_DOWN.store(true, Ordering::SeqCst);
        // Queued foreign requests are answered SHUT_DOWN_STATUS; their contexts
        // join the release queue drained below.
        foreign::fail_all(SHUT_DOWN_STATUS);
        drop(discards);
        retained_drain_releases();
        thread_releases() - before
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

/// Test hooks: a non-owning thread performs one request, so the caller can run
/// other work (retained_drain_requests on the owner) while it waits. Each returns
/// a ticket for retained_foreign_join. The thread never enters Jac.
#[cfg(feature = "proof-counters")]
static TICKETS: std::sync::Mutex<std::collections::BTreeMap<i64, std::thread::JoinHandle<i64>>> =
    std::sync::Mutex::new(std::collections::BTreeMap::new());
#[cfg(feature = "proof-counters")]
static NEXT_TICKET: AtomicI64 = AtomicI64::new(1);

#[cfg(feature = "proof-counters")]
fn start_foreign(work: impl FnOnce() -> i64 + Send + 'static) -> i64 {
    let ticket = NEXT_TICKET.fetch_add(1, Ordering::SeqCst);
    let thread = std::thread::spawn(work);
    TICKETS.lock().unwrap_or_else(|poisoned| poisoned.into_inner()).insert(ticket, thread);
    ticket
}

#[cfg(feature = "proof-counters")]
pub fn retained_foreign_click_start(id: i64, timeout_ms: i64) -> i64 {
    let wait = std::time::Duration::from_millis(timeout_ms.max(0) as u64);
    start_foreign(move || click_within(id, wait))
}

#[cfg(feature = "proof-counters")]
pub fn retained_foreign_close_start(id: i64, timeout_ms: i64) -> i64 {
    let wait = std::time::Duration::from_millis(timeout_ms.max(0) as u64);
    start_foreign(move || close_within(id, wait))
}

#[cfg(feature = "proof-counters")]
#[unsafe(no_mangle)]
pub extern "C" fn retained_foreign_replace_start(
    id: i64,
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
    timeout_ms: i64,
) -> i64 {
    let wait = std::time::Duration::from_millis(timeout_ms.max(0) as u64);
    // The pointer is only carried across, never dereferenced by this thread.
    let carried = context as usize;
    start_foreign(move || replace_within(id, carried as *mut c_void, fire, release, wait))
}

/// Test hook: a request that lost the race with shutdown, i.e. one that reaches
/// the queue after SHUT_DOWN was set. Counts the context, then submits it
/// directly; the answer is SHUT_DOWN_STATUS and the context is queued for release.
#[cfg(feature = "proof-counters")]
#[unsafe(no_mangle)]
pub extern "C" fn retained_late_submit_replace(
    id: i64,
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    guard(|| {
        Callback::count_root();
        let handler = foreign::Handler { context, fire, release };
        foreign::submit(id, Kind::Replace(handler), std::time::Duration::from_millis(0))
    })
}

/// Waits for a started request and returns its answer (FAILED if it panicked or
/// the ticket is unknown).
#[cfg(feature = "proof-counters")]
pub fn retained_foreign_join(ticket: i64) -> i64 {
    let thread = TICKETS.lock().unwrap_or_else(|poisoned| poisoned.into_inner()).remove(&ticket);
    thread.map_or(FAILED, |thread| thread.join().unwrap_or(FAILED))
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
    rune::el::text(content.into())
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
    e.key(k.into())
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

pub fn growth_stack() -> El {
    rune::col().growth(rune::GrowthSpec::default()).key("rows")
        .child(rune::el().key("row").h(20.))
}

pub fn scroll_viewport(rows: El) -> El {
    rune::col().scroll(rune::ScrollSpec { stick_bottom: false }).child(rows)
}

pub fn layout_finite(tree: El) -> bool {
    let mut rt = Runtime::new(TreeApp { tree: Some(tree) }, view_stored,
        (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    rt.find("switch").is_some_and(|(x, y)| x.is_finite() && y.is_finite())
}

/// Lays out a tree and reports the keyed element's centre.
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
type Installation = (i64, Box<dyn Fn(i64) -> i64>);

pub struct App {
    component_poll: Option<Box<dyn Fn() -> i64>>,
    component_revision: std::rc::Rc<std::cell::Cell<i64>>,
    scene: Option<ComponentScene>,
    editors: Editors,
    installation: std::rc::Rc<RefCell<Option<Installation>>>,
    tree: Option<El>,
    pub received: i64,
    quit_after: f64,
}

impl Default for App {
    fn default() -> Self {
        App { component_revision: Default::default(), component_poll: None, scene: None, editors: Editors::default(), installation: Default::default(), tree: None, received: -1, quit_after: 0.0 }
    }
}

fn view_app(state: &App, _cx: &mut Cx<App>) -> El {
    let scene = match &state.scene {
        Some(scene) => scene.render(&state.editors),
        None => state.tree.clone().unwrap_or_else(rune::el::el),
    };
    match revision_marker(state) {
        Some(marker) => scene.child(marker),
        None => scene,
    }
}

/// An empty, inert element keyed by the pending revision. Rune applies a scene and mounts
/// its elements in the same frame step, so the mount says that revision is the one on
/// screen. The key is the revision, never the view pass: a view that Rune runs again keeps
/// the key and the marker mounts once. Out of the layout flow and out of input, it changes
/// neither a layout nor a pick.
fn revision_marker(state: &App) -> Option<El> {
    let token = state.installation.borrow().as_ref().map(|(token, _)| *token)?;
    let revision = state.component_poll.as_ref().map(|_| state.component_revision.clone());
    Some(
        rune::el()
            .key(format!("rune-revision-{token}"))
            .absolute(0.0, 0.0)
            .size(0.0, 0.0)
            .inert()
            .on_mount::<App>(move |app, tx| {
                // Only the app's own state changes; the view reads none of it.
                tx.live_only();
                acknowledge(app, token, revision.as_ref());
            }),
    )
}

/// Takes the pending installation when it is the one the marker names, then tells Jac.
fn acknowledge(app: &mut App, token: i64, revision: Option<&std::rc::Rc<std::cell::Cell<i64>>>) {
    let ready = {
        let mut slot = app.installation.borrow_mut();
        match slot.as_ref() {
            Some((pending, _)) if *pending == token => slot.take(),
            _ => None,
        }
    };
    let Some((token, notify)) = ready else { return };
    match revision {
        Some(revision) => {
            let previous = revision.replace(-1);
            if previous >= 0 && token > previous && lend(&mut app.editors, || notify(token)) == token {
                revision.set(token);
            }
        }
        None => {
            lend(&mut app.editors, || notify(token));
        }
    }
}

/// Attaches a handler Rust keeps: `f` is a Jac closure and outlives this call.
pub fn on_press(e: El, f: impl Fn() -> i64 + 'static) -> El {
    e.on_press(move |app: &mut App, tx: &mut Tx| {
        deliver(app, Some(tx), || f());
    })
}

/// Runs a Jac handler for a Rune event and records its answer in `received`. Nothing runs before
/// the first revision is shown. A transaction, when the event has one, wakes the poll so Jac
/// publishes the next revision. The answer 1 means "handled" where Rune asks for a bool.
pub(crate) fn deliver(app: &mut App, tx: Option<&mut Tx>, call: impl FnOnce() -> i64) -> bool {
    if app.component_poll.is_some() && app.component_revision.get() <= 0 {
        return false;
    }
    app.received = lend(&mut app.editors, call);
    if let Some(tx) = tx.filter(|_| app.component_poll.is_some()) {
        tx.wake_after(std::time::Duration::ZERO);
    }
    app.received == 1
}

/// A tree-owned handler with an observable final release for the WM gate.
#[unsafe(no_mangle)]
pub extern "C" fn window_stage_handler(
    context: *mut c_void, fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) {
    WINDOW_HANDLER.with(|slot| *slot.borrow_mut() = Some(Callback::new(context, fire, release)));
}

struct WindowPressProbe(Option<Box<dyn Fn() -> i64>>);

impl WindowPressProbe {
    fn fire(&self) -> i64 {
        self.0.as_ref().unwrap()()
    }
}

impl Drop for WindowPressProbe {
    fn drop(&mut self) {
        drop(self.0.take());
        WINDOW_PRESS_RELEASES.with(|count| count.set(count.get() + 1));
    }
}

/// Count final drops of probe handlers, after dropping their Jac closures.
pub fn window_press_releases() -> i64 {
    WINDOW_PRESS_RELEASES.with(|count| count.get())
}

pub fn window_press_probe(tree: El, fire: impl Fn() -> i64 + 'static) -> El {
    let callback = WindowPressProbe(Some(Box::new(fire)));
    tree.on_press(move |app: &mut App| { app.received = callback.fire(); })
}

/// Lays the tree out, presses the keyed element twice, and reports both runs.
pub fn press(tree: El, key: impl Into<String>) -> String {
    press_app(App { tree: Some(tree), ..App::default() }, key.into())
}

/// One synchronous, UI-thread Rune engine per Jac root. No global root slot.
/// Recursive calls from a retained callback fail without borrowing the runtime again.
pub struct ComponentHost {
    runtime: RefCell<Option<Runtime<App>>>,
    committed: std::cell::Cell<i64>,
}

impl ComponentHost {
    pub fn new(width: f32, height: f32) -> Self {
        Self {
            committed: std::cell::Cell::new(0),
            runtime: RefCell::new(Some(Runtime::new(
                App::default(), view_app, (width, height), Env::new(true, 1.0),
            ))),
        }
    }

    pub fn install(&self, tree: El, token: i64, installed: impl Fn(i64) -> i64 + 'static) -> bool {
        self.install_scene(ComponentScene::new(tree), token, installed)
    }

    pub fn install_scene(&self, scene: ComponentScene, token: i64, installed: impl Fn(i64) -> i64 + 'static) -> bool {
        let Ok(mut slot) = self.runtime.try_borrow_mut() else { return false };
        let Some(rt) = slot.as_ref() else { return false };
        if !scene.valid(&rt.state.editors) || token <= self.committed.get() || rt.state.installation.borrow().is_some() {
            return false;
        }
        let mut rt = slot.take().unwrap();
        let accepted = std::rc::Rc::new(std::cell::Cell::new(false));
        let result = accepted.clone();
        let notify = move |id| {
            let ack = installed(id);
            result.set(ack == token && id == token);
            ack
        };
        rt.state.scene = Some(scene);
        rt.state.installation = std::rc::Rc::new(RefCell::new(Some((token, Box::new(notify)))));
        rt.invalidate();
        rt.frame(0.);
        if accepted.get() {
            rt.state.editors.sweep();
            *slot = Some(rt);
            self.committed.set(token);
            true
        } else {
            // Rune may already have applied the scene. Deny further dispatch.
            drop(rt);
            false
        }
    }

    pub fn click(&self, key: impl Into<String>) -> i64 {
        let Ok(mut slot) = self.runtime.try_borrow_mut() else { return -1 };
        let Some(rt) = slot.as_mut() else { return -1 };
        let Some((x, y)) = rt.find(&key.into()) else { return -1 };
        let mut rt = slot.take().unwrap();
        rt.state.received = -1;
        rt.pointer_down(x, y);
        rt.pointer_up(x, y);
        rt.frame(1. / 60.);
        let answer = rt.state.received;
        *slot = Some(rt);
        answer
    }

    pub fn close(&self) -> bool {
        let Ok(mut slot) = self.runtime.try_borrow_mut() else { return false };
        let retired = slot.take();
        drop(slot);
        drop(retired);
        true
    }
}

fn press_app(app: App, k: String) -> String {
    let mut rt = Runtime::new(app, view_app, (320.0, 240.0), Env::new(true, 1.0));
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

/// What a window update shows: one element, or a scene with text boxes and lists.
enum Content {
    Tree(El),
    Scene(ComponentScene),
}

struct WindowTree {
    tree: Content,
    installed: Option<Installation>,
}

impl WindowTree {
    // Each candidate owns a distinct slot so an older pass cannot publish a newer token.
    fn install(self, app: &mut App) {
        match self.tree {
            Content::Tree(tree) => {
                app.scene = None;
                app.tree = Some(tree);
            }
            Content::Scene(scene) => app.scene = Some(scene),
        }
        app.installation = std::rc::Rc::new(RefCell::new(self.installed));
    }
}

thread_local! {
    static WINDOW_PRESS_RELEASES: std::cell::Cell<i64> = const { std::cell::Cell::new(0) };
    static PENDING_WINDOW: RefCell<Option<(WindowTree, f64, Option<Box<dyn Fn() -> i64>>)>> = const { RefCell::new(None) };
    static WINDOW_REGISTRATION: RefCell<Option<WindowRegistration>> = const { RefCell::new(None) };
    static WINDOW_UPDATE: RefCell<Option<WindowTree>> = const { RefCell::new(None) };
    static WINDOW_HANDLER: RefCell<Option<std::rc::Rc<Callback>>> = const { RefCell::new(None) };
    static WINDOW_THREAD: i64 = NEXT_WINDOW_THREAD.fetch_add(1, Ordering::Relaxed);
}

// Own the slot, not a particular generation of its handler.
struct WindowRegistration(u32);

impl Drop for WindowRegistration {
    fn drop(&mut self) {
        let entry = WINDOWS.with(|windows| windows.borrow_mut().retire(self.0));
        // Unregister before sweeping so a racing submit either gets swept or
        // sees no owner. Do not dispatch other registrations' work on exit.
        foreign::fail_slots(&[self.0], CLOSED);
        drop(entry);
        retained_drain_releases();
    }
}

/// Stage a window-owned registration. The returned handle is for requests;
/// the bridge retires the slot when the staged window's loop ends.
#[unsafe(no_mangle)]
pub extern "C" fn window_stage_retained(
    context: *mut c_void, fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    let handle = retained_open(context, fire, release);
    if let Some((slot, _)) = registry::unpack(handle) {
        let previous = WINDOW_REGISTRATION
            .with(|staged| staged.borrow_mut().replace(WindowRegistration(slot)));
        drop(previous);
    }
    handle
}

static NEXT_WINDOW_THREAD: AtomicI64 = AtomicI64::new(1);
static WINDOW_LOOP_THREAD: AtomicI64 = AtomicI64::new(0);
static WINDOW_REQUEST_THREAD: AtomicI64 = AtomicI64::new(0);

/// A process-local numeric identity, assigned once per actual Rust thread.
pub fn window_thread() -> i64 {
    WINDOW_THREAD.with(|id| *id)
}

pub fn window_loop_thread() -> i64 {
    WINDOW_LOOP_THREAD.load(Ordering::SeqCst)
}

pub fn window_request_thread() -> i64 {
    WINDOW_REQUEST_THREAD.load(Ordering::SeqCst)
}

pub fn window_request_click(id: i64) -> i64 {
    WINDOW_REQUEST_THREAD.store(window_thread(), Ordering::SeqCst);
    // Leave time for the queued-close probe to tear down the real window.
    click_within(id, std::time::Duration::from_secs(8))
}

pub fn window_repaint_requested() -> bool {
    std::env::var_os("RUNE_PROBE_REPAINT_FILE")
        .is_none_or(|path| std::path::Path::new(&path).is_file())
}

pub fn window_repaint_marker(e: El, ready: bool) -> El {
    let rb = if ready { 0.0 } else { 1.0 };
    e.fill(Color { r: rb, g: 1.0 - rb, b: rb, a: 1.0 })
}

/// Queue a replacement Jac-built tree from a UI callback. The next poll
/// installs it after Rune has finished dispatching against the old tree.
pub fn update_window(tree: El) {
    queue_window_update(WindowTree { tree: Content::Tree(tree), installed: None });
}

pub fn update_window_revision(scene: ComponentScene, revision: i64, shown: impl Fn(i64) -> i64 + 'static) {
    queue_window_update(WindowTree { tree: Content::Scene(scene), installed: Some((revision, Box::new(shown))) });
}

fn queue_window_update(tree: WindowTree) {
    // Release the superseded tree and callback outside the queue borrow.
    let superseded = WINDOW_UPDATE.with(|pending| pending.borrow_mut().replace(tree));
    drop(superseded);
}

fn window_init() -> App {
    WINDOW_LOOP_THREAD.store(window_thread(), Ordering::SeqCst);
    let (mut tree, quit_after, component_poll) = PENDING_WINDOW
        .with(|pending| pending.borrow_mut().take())
        .expect("run_window installs a tree before the event loop starts");
    if let Some(callback) = WINDOW_HANDLER.with(|slot| slot.borrow_mut().take()) {
        let press = move |app: &mut App| { app.received = callback.fire(); };
        tree.tree = match tree.tree {
            Content::Tree(el) => Content::Tree(el.on_press(press)),
            Content::Scene(mut scene) => {
                scene.base = scene.base.on_press(press);
                Content::Scene(scene)
            }
        };
    }
    let mut app = App { quit_after, component_poll, ..App::default() };
    tree.install(&mut app);
    adopt_drafts(&mut app);
    app
}

fn window_poll(app: &mut App, clock: f64, tx: &mut Tx) -> bool {
    // The poll callback drains too, unless a test turned that off so only the
    // turn hook can answer a foreign request.
    if POLL_DRAINS.load(Ordering::SeqCst) {
        POLL_DRAINED.fetch_add(retained_drain_requests(), Ordering::SeqCst);
    }
        if let Some(poll) = &app.component_poll {
        if app.component_revision.get() < 0 {
            tx.quit();
            return true;
        }
        // A window the user can see shows the pending revision before Jac renders the
        // next. A hidden window draws nothing, so it keeps polling: its jobs and timers run.
        if app.installation.borrow().is_some() && tx.window_visible() {
            tx.wake_after(std::time::Duration::ZERO);
            return false;
        }
        let status = lend(&mut app.editors, || poll());
        let update = WINDOW_UPDATE.with(|pending| pending.borrow_mut().take());
        if status == 0 && update.is_none() {
            return false;
        }
        if let Some(tree) = update {
            if status > app.component_revision.get() && tree.installed.as_ref().is_some_and(|(t, _)| *t == status) {
                tree.install(app);
                // One follow-up observes writes made by commit effects.
                tx.wake_after(std::time::Duration::ZERO);
                return true;
            }
        }
        app.component_revision.set(-1);
        tx.quit();
        return true;
    }
    if window_close_probe() {
        // The driver sends the WM request only after the loop observes the
        // expected queue state. There is deliberately no in-app quit here.
        if foreign::pending_count() == usize::from(window_queued_close_probe()) {
            if let Some(path) = std::env::var_os("RUNE_PROBE_CLOSE_READY") {
                let path = std::path::Path::new(&path);
                if !path.exists() {
                    std::fs::write(path, b"ready\n").expect("publish WM close readiness");
                }
            }
        }
    } else if clock >= app.quit_after {
        tx.quit();
        return true;
    }
    // Keep the loop ticking so the deadline is checked while the app is idle.
    tx.wake_after(std::time::Duration::from_millis(100));
    let mut replaced = false;
    if let Some(tree) = WINDOW_UPDATE.with(|pending| pending.borrow_mut().take()) {
        tree.install(app);
        replaced = true;
    }
    replaced
}

/// Installs the tree and deadline for the next `run_staged_window`. A plain
/// call: `El` is not sendable, so it cannot be an argument of a foreign task.
pub fn stage_window(tree: El, seconds: f64) {
    stage_window_tree(WindowTree { tree: Content::Tree(tree), installed: None }, seconds);
}

pub fn stage_window_revision(tree: El, seconds: f64, revision: i64, installed: impl Fn(i64) -> i64 + 'static) {
    stage_window_tree(WindowTree { tree: Content::Tree(tree), installed: Some((revision, Box::new(installed))) }, seconds);
}

/// Poll returns zero when idle, the submitted revision on update, or
/// a negative value to quit. Wake on input and once after each installation.
pub fn stage_component_window(scene: ComponentScene, revision: i64, shown: impl Fn(i64) -> i64 + 'static, poll: impl Fn() -> i64 + 'static) -> bool {
    if revision <= 0 { return false; }
    let candidate = WindowTree { tree: Content::Scene(scene), installed: Some((revision, Box::new(shown))) };
    let previous = PENDING_WINDOW.with(|pending| pending.borrow_mut().replace((candidate, 0., Some(Box::new(poll)))));
    drop(previous);
    true
}

fn stage_window_tree(tree: WindowTree, seconds: f64) {
    let previous = PENDING_WINDOW.with(|pending| pending.borrow_mut().replace((tree, seconds, None)));
    drop(previous);
}

pub fn window_close_probe() -> bool {
    std::env::var_os("RUNE_PROBE_CLOSE").is_some()
}

pub fn window_queued_close_probe() -> bool {
    std::env::var_os("RUNE_PROBE_CLOSE").is_some_and(|mode| mode == "queued")
}

/// Opens a real window on the tree `stage_window` installed, runs Rune's event
/// loop, and quits after its deadline. No arguments, so Jac can call it with
/// `wait flow` and release the program's lock while the loop runs; a `flow`
/// worker keeps running meanwhile, and a callback takes the lock again.
pub fn run_staged_window() {
    struct WindowCleanup;
    impl Drop for WindowCleanup {
        fn drop(&mut self) {
            drop(WINDOW_UPDATE.with(|pending| pending.borrow_mut().take()));
            drop(PENDING_WINDOW.with(|pending| pending.borrow_mut().take()));
        }
    }
    let _cleanup = WindowCleanup;
    let registration = WINDOW_REGISTRATION.with(|staged| staged.borrow_mut().take());
    rune::orderly_exit();
    let mut spec = AppSpec::new("Jac/Rune native window", (320.0, 240.0), window_init, view_app);
    spec.poll = Some(window_poll);
    rune::App::new(spec).turn_scope(turn_enter, turn_leave).run();
    drop(registration);
}

/// Opens a real window, runs Rune's event loop over the tree, and quits after
/// `seconds`. Returns after the runtime and the handlers it kept are dropped,
/// so the caller can observe state the handlers changed. Rune's default quit
/// ends the process without destructors; `orderly_exit` makes `run` return.
pub fn run_window(tree: El, seconds: f64) {
    stage_window(tree, seconds);
    run_staged_window();
}


#[cfg(test)]
mod view_tests;

/// Identity is the allocation, never a reused numeric index. Rune closures
/// retain it while a cloned element can still dispatch into its owning App.
#[derive(Clone)]
pub struct EditorId(std::rc::Rc<()>);

struct Draft {
    id: std::rc::Weak<()>,
    edit: rune::TextEdit,
    change: Option<String>,
}

#[derive(Default)]
struct Editors {
    drafts: Vec<Draft>,
}

impl Editors {
    fn lookup(&mut self, id: &EditorId) -> Option<&mut Draft> {
        self.drafts.iter_mut().find(|d| d.id.as_ptr() == std::rc::Rc::as_ptr(&id.0))
    }

    fn get(&self, id: &EditorId) -> Option<&Draft> {
        self.drafts.iter().find(|d| d.id.as_ptr() == std::rc::Rc::as_ptr(&id.0))
    }

    fn access(&mut self, id: &EditorId) -> &mut rune::TextEdit {
        &mut self.lookup(id).expect("validated editor retained by scene").edit
    }

    fn changed(&mut self, id: &EditorId) {
        if let Some(d) = self.lookup(id) {
            d.change = Some(d.edit.text.clone());
        }
    }

    fn sweep(&mut self) {
        self.drafts.retain(|d| d.id.strong_count() > 0);
    }
}

impl App {
    /// A user edit: record it, then run the box's Jac handler.
    fn edited(&mut self, id: &EditorId, changed: Option<&dyn Fn() -> i64>, tx: &mut Tx) {
        self.editors.changed(id);
        if let Some(changed) = changed {
            deliver(self, Some(tx), changed);
        }
    }
}

impl ComponentHost {
    fn draft<R>(&self, id: &EditorId, f: impl FnOnce(&mut Draft) -> R) -> Option<R> {
        let mut slot = self.runtime.try_borrow_mut().ok()?;
        slot.as_mut()?.state.editors.lookup(id).map(f)
    }

    pub fn editor(&self, initial: impl Into<String>) -> EditorId {
        let id = EditorId(std::rc::Rc::new(()));
        if let Ok(mut slot) = self.runtime.try_borrow_mut() {
            if let Some(rt) = slot.as_mut() {
                let editors = &mut rt.state.editors;
                editors.sweep();
                editors.drafts.push(Draft {
                    id: std::rc::Rc::downgrade(&id.0),
                    edit: rune::TextEdit::new(initial),
                    change: None,
                });
            }
        }
        id
    }

    pub fn editor_valid(&self, id: &EditorId) -> bool {
        self.draft(id, |_| ()).is_some()
    }

    pub fn editor_text(&self, id: &EditorId) -> String {
        self.draft(id, |d| d.edit.text.clone()).unwrap_or_default()
    }

    fn mutate_editor(&self, id: &EditorId, edit: impl FnOnce(&mut Draft) -> bool) -> bool {
        let Ok(mut slot) = self.runtime.try_borrow_mut() else { return false };
        let Some(mut rt) = slot.take() else { return false };
        let changed = rt.state.editors.lookup(id).is_some_and(edit);
        if changed && rt.state.scene.is_some() {
            rt.invalidate();
            rt.frame(0.);
        }
        *slot = Some(rt);
        changed
    }

    pub fn editor_composing(&self, id: &EditorId) -> bool {
        self.draft(id, |d| d.edit.is_composing()).unwrap_or(false)
    }

    pub fn editor_select(&self, id: &EditorId, anchor: i64, focus: i64) -> bool {
        let (Ok(anchor), Ok(focus)) = (usize::try_from(anchor), usize::try_from(focus)) else {
            return false;
        };
        self.mutate_editor(id, |d| {
            let text = &d.edit.text;
            if !text.is_char_boundary(anchor) || !text.is_char_boundary(focus) {
                return false;
            }
            d.edit.set_selection(anchor, focus);
            true
        })
    }

    pub fn editor_selected(&self, id: &EditorId) -> String {
        self.draft(id, |d| d.edit.selected().to_owned()).unwrap_or_default()
    }

    pub fn editor_replace(&self, id: &EditorId, text: impl Into<String>) -> bool {
        self.mutate_editor(id, |d| {
            d.edit.replace_text(text);
            d.change = Some(d.edit.text.clone());
            true
        })
    }

    pub fn editor_insert(&self, id: &EditorId, text: impl Into<String>) -> bool {
        self.mutate_editor(id, |d| {
            d.edit.insert(&text.into());
            d.change = Some(d.edit.text.clone());
            true
        })
    }

    pub fn editor_changed(&self, id: &EditorId) -> bool {
        self.draft(id, |d| d.change.is_some()).unwrap_or(false)
    }

    pub fn take_editor_change(&self, id: &EditorId) -> String {
        self.draft(id, |d| d.change.take()).flatten().unwrap_or_default()
    }

    pub fn focus(&self, key: impl Into<String>) -> bool {
        let key = key.into();
        let Ok(mut slot) = self.runtime.try_borrow_mut() else { return false };
        let Some(mut rt) = slot.take() else { return false };
        let mut focused = false;
        if rt.find(&key).is_some() {
            rt.update(|_, tx| tx.focus(key.clone(), false));
            rt.frame(0.);
            rt.update_if(|_, tx| {
                focused = tx.focus_within(&key);
                false
            });
        }
        *slot = Some(rt);
        focused
    }

    fn input_event(&self, event: impl FnOnce(&mut Runtime<App>)) -> bool {
        let Ok(mut slot) = self.runtime.try_borrow_mut() else { return false };
        let Some(mut rt) = slot.take() else { return false };
        if !rt.has_focus() {
            *slot = Some(rt);
            return false;
        }
        event(&mut rt);
        rt.frame(1. / 60.);
        *slot = Some(rt);
        true
    }

    pub fn paste(&self, text: impl Into<String>) -> bool {
        self.input_event(|rt| rt.paste(text))
    }

    pub fn preedit(&self, text: impl Into<String>) -> bool {
        self.input_event(|rt| rt.ime(rune::Ime::Preedit(text.into(), None, vec![])))
    }

    pub fn commit_text(&self, text: impl Into<String>) -> bool {
        self.input_event(|rt| rt.ime(rune::Ime::Commit(text.into())))
    }
}
/// A retained template whose editor nodes sample the live draft on every
/// Rune evaluation, including focus and composition feedback within a frame.
pub struct ComponentScene {
    base: El,
    children: Vec<SceneChild>,
}

enum SceneChild {
    Static(El),
    Branch(ComponentScene),
    List(ListRows),
    Input(EditorId, String, String, Box<Kit>, bool, Option<std::rc::Rc<dyn Fn() -> i64>>),
}

impl ComponentScene {
    pub fn new(base: El) -> Self {
        Self { base, children: Vec::new() }
    }

    pub fn child(mut self, element: El) -> Self {
        self.children.push(SceneChild::Static(element));
        self
    }

    pub fn branch(mut self, branch: ComponentScene) -> Self {
        self.children.push(SceneChild::Branch(branch));
        self
    }

    pub fn input(mut self, id: &EditorId, key: impl Into<String>, label: impl Into<String>, kit: &Kit) -> Self {
        self.children.push(SceneChild::Input(id.clone(), key.into(), label.into(), Box::new(kit.clone()), false, None));
        self
    }

    pub fn area(mut self, id: &EditorId, key: impl Into<String>, label: impl Into<String>, kit: &Kit) -> Self {
        self.children.push(SceneChild::Input(id.clone(), key.into(), label.into(), Box::new(kit.clone()), true, None));
        self
    }

    fn valid(&self, editors: &Editors) -> bool {
        self.children.iter().all(|child| match child {
            SceneChild::Input(id, ..) => editors.get(id).is_some(),
            SceneChild::Branch(branch) => branch.valid(editors),
            SceneChild::Static(_) | SceneChild::List(_) => true,
        })
    }

    fn render(&self, editors: &Editors) -> El {
        let mut tree = self.base.clone();
        for child in &self.children {
            tree = tree.child(match child {
                SceneChild::Static(el) => el.clone(),
                SceneChild::Branch(branch) => branch.render(editors),
                SceneChild::List(list) => list.render(),
                SceneChild::Input(id, key, label, kit, multi, changed) => {
                    let changed = changed.clone();
                    let edit = &editors.get(id).unwrap().edit;
                    let access = id.clone();
                    let change = id.clone();
                    let input = if *multi {
                        rune_kit::TextArea::new(edit).label(label.clone())
                            .on_edit::<App>(move |app| app.editors.access(&access))
                            .on_change::<App>(move |app, tx| app.edited(&change, changed.as_deref(), tx))
                            .build(kit)
                    } else {
                        rune_kit::TextInput::new(edit).label(label.clone())
                            .on_edit::<App>(move |app| app.editors.access(&access))
                            .on_change::<App>(move |app, tx| app.edited(&change, changed.as_deref(), tx))
                            .build(kit)
                    };
                    input.key(key.clone())
                }
            });
        }
        tree
    }
}

#[cfg(test)]
mod typing_tests;
