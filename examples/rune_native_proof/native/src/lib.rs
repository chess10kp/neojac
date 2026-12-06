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

use std::{
    cell::{Cell, RefCell},
    collections::HashMap,
    rc::Rc,
    sync::{
        Mutex,
        atomic::{AtomicI64, AtomicU64, Ordering},
    },
};
pub(crate) struct Callback {
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
}
impl Callback {
    fn new(
        context: *mut c_void,
        fire: extern "C" fn(*mut c_void) -> i64,
        release: extern "C" fn(*mut c_void),
    ) -> Rc<Self> {
        LIVE_CALLBACK_ROOTS.fetch_add(1, Ordering::SeqCst);
        Rc::new(Self { context, fire, release })
    }

    /// A counted clone of the registration token.
    fn share(token: &Rc<Self>) -> Rc<Self> {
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
fn finish_release(context: *mut c_void, release: extern "C" fn(*mut c_void)) {
    release(context);
    LIVE_CALLBACK_ROOTS.fetch_sub(1, Ordering::SeqCst);
    TOKEN_FINAL_DROPS.fetch_add(1, Ordering::SeqCst);
}

/// A release that could not run where its token dropped.
struct PendingRelease {
    context: *mut c_void,
    release: extern "C" fn(*mut c_void),
}

// The context is an opaque Jac hold; only retained_drain_releases uses it, on a
// thread that holds the Jac program lock.
unsafe impl Send for PendingRelease {}

static PENDING_RELEASES: Mutex<Vec<PendingRelease>> = Mutex::new(Vec::new());

thread_local! {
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
enum Lifecycle {
    Active,
    /// Closed while a dispatch was running: finished when the dispatch returns.
    Retiring,
}

/// One registration. A handle names a slot and a generation; replacing the
/// handler advances the generation, so older handles go stale.
struct Entry {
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
struct Discard {
    runtime: Option<Runtime<State>>,
    callback: Option<Rc<Callback>>,
}

fn pack(slot: u32, generation: u32) -> i64 {
    (i64::from(generation) << 32) | i64::from(slot)
}

fn unpack(handle: i64) -> Option<(u32, u32)> {
    (handle > 0).then(|| ((handle & 0xFFFF_FFFF) as u32, (handle >> 32) as u32))
}

/// The registrations of one UI thread. If the thread ends without closing them,
/// the thread-local destructor drops them: the registration count is corrected
/// here, and each Jac release is queued (see retained_drain_releases) instead
/// of entering Jac without the program lock.
#[derive(Default)]
struct Registry(HashMap<u32, Entry>);

impl Registry {
    /// Registers a runtime (generation 1) and counts it.
    fn open(&mut self, slot: u32, runtime: Runtime<State>) -> i64 {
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
        pack(slot, 1)
    }

    /// The entry a handle names: current generation and still active.
    fn live(&mut self, handle: i64) -> Option<(u32, &mut Entry)> {
        let (slot, generation) = unpack(handle)?;
        let entry = self.0.get_mut(&slot)?;
        (entry.generation == generation && entry.lifecycle == Lifecycle::Active)
            .then_some((slot, entry))
    }

    /// Removes a registration and stops counting it: the one place the count drops.
    fn retire(&mut self, slot: u32) -> Option<Entry> {
        let entry = self.0.remove(&slot)?;
        LIVE_REGISTRATIONS.fetch_sub(1, Ordering::SeqCst);
        Some(entry)
    }

    /// Closes a handle. Idle: unregistered now. Dispatching: retired when the
    /// dispatch returns. None when the handle is stale, closed or unknown.
    fn close(&mut self, handle: i64) -> Option<Discard> {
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
    fn replace(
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

    /// Takes a runtime out for one dispatch; it stays counted as open.
    fn check_out(&mut self, handle: i64) -> Option<Runtime<State>> {
        self.live(handle)?.1.runtime.take()
    }

    /// Returns a runtime after a dispatch, finishing a close or a replacement
    /// the dispatch asked for.
    fn check_in(&mut self, slot: u32, mut runtime: Runtime<State>) -> Discard {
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
    fn abandon(&mut self, slot: u32, runtime: Runtime<State>) -> Discard {
        let replacement = self.retire(slot).and_then(|entry| entry.replacement);
        Discard { runtime: Some(runtime), callback: replacement }
    }
}

impl Drop for Registry {
    fn drop(&mut self) {
        LIVE_REGISTRATIONS.fetch_sub(self.0.len() as i64, Ordering::SeqCst);
        DEFERRING.with(|deferring| deferring.set(true));
        self.0.clear();
        DEFERRING.with(|deferring| deferring.set(false));
    }
}

thread_local! {
    static WINDOWS: RefCell<Registry> = RefCell::new(Registry::default());
}
/// Status codes the extern functions return instead of a result.
const FAILED: i64 = -1; // a Rust panic was contained
const CLOSED: i64 = -2; // stale, closed or unknown handle on this thread
/// What a Jac dispatcher returns for a handler that raised (contained in Jac).
const CALLBACK_ERROR: i64 = -10;

/// Runs one extern function body and turns a panic into FAILED, so no unwind
/// crosses the C boundary.
fn guard(body: impl FnOnce() -> i64) -> i64 {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(body)).unwrap_or(FAILED)
}

static NEXT_ID: AtomicU64 = AtomicU64::new(1);
static LIVE_CALLBACK_ROOTS: AtomicI64 = AtomicI64::new(0);
static LIVE_REGISTRATIONS: AtomicI64 = AtomicI64::new(0);
static CALLBACKS_IN_FLIGHT: AtomicI64 = AtomicI64::new(0);
static TOKEN_CLONES: AtomicI64 = AtomicI64::new(0);
static TOKEN_FINAL_DROPS: AtomicI64 = AtomicI64::new(0);
static WAIT_DEPTH: AtomicI64 = AtomicI64::new(0);
static WAIT_MAX_DEPTH: AtomicI64 = AtomicI64::new(0);
static WAIT_ENTERS: AtomicI64 = AtomicI64::new(0);
static WAIT_LEAVES: AtomicI64 = AtomicI64::new(0);
static CALLBACK_ERRORS: AtomicI64 = AtomicI64::new(0);
static TURN_DEPTH: AtomicI64 = AtomicI64::new(0);
static TURN_ENTERS: AtomicI64 = AtomicI64::new(0);
static TURN_LEAVES: AtomicI64 = AtomicI64::new(0);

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

// Test-only counters: compiled only with the proof-counters feature.
/// Window turns entered through Rune's turn_scope hook.
#[cfg(feature = "proof-counters")]
pub fn turn_enters() -> i64 {
    TURN_ENTERS.load(Ordering::SeqCst)
}

/// Window turns left; equals the enters once the event loop has returned.
#[cfg(feature = "proof-counters")]
pub fn turn_leaves() -> i64 {
    TURN_LEAVES.load(Ordering::SeqCst)
}

/// Window turns currently inside the hook (0 or 1: turns never overlap).
#[cfg(feature = "proof-counters")]
pub fn turn_depth() -> i64 {
    TURN_DEPTH.load(Ordering::SeqCst)
}

/// Handler errors the dispatchers reported (CALLBACK_ERROR results).
#[cfg(feature = "proof-counters")]
pub fn retained_callback_errors() -> i64 {
    CALLBACK_ERRORS.load(Ordering::SeqCst)
}

/// Releases queued by an ending thread, waiting for retained_drain_releases.
#[cfg(feature = "proof-counters")]
pub fn retained_pending_releases() -> i64 {
    PENDING_RELEASES.lock().unwrap_or_else(|poisoned| poisoned.into_inner()).len() as i64
}

/// Current number of held Jac callback contexts in the process.
#[cfg(feature = "proof-counters")]
pub fn retained_live_roots() -> i64 {
    LIVE_CALLBACK_ROOTS.load(Ordering::SeqCst)
}

/// Current number of open retained runtimes, including one temporarily removed
/// from the registry while its callback is being dispatched.
#[cfg(feature = "proof-counters")]
pub fn retained_live_registrations() -> i64 {
    LIVE_REGISTRATIONS.load(Ordering::SeqCst)
}

/// Current number of Jac callback invocations on the process.
#[cfg(feature = "proof-counters")]
pub fn retained_callbacks_in_flight() -> i64 {
    CALLBACKS_IN_FLIGHT.load(Ordering::SeqCst)
}

/// Total shares of a registration token taken for dispatch.
#[cfg(feature = "proof-counters")]
pub fn retained_token_clones() -> i64 {
    TOKEN_CLONES.load(Ordering::SeqCst)
}

/// Total registration tokens whose last owner dropped (and released the Jac hold).
#[cfg(feature = "proof-counters")]
pub fn retained_token_final_drops() -> i64 {
    TOKEN_FINAL_DROPS.load(Ordering::SeqCst)
}

/// Foreign waits currently entered on the process.
#[cfg(feature = "proof-counters")]
pub fn wait_depth() -> i64 {
    WAIT_DEPTH.load(Ordering::SeqCst)
}

/// Deepest foreign-wait nesting seen so far.
#[cfg(feature = "proof-counters")]
pub fn wait_max_depth() -> i64 {
    WAIT_MAX_DEPTH.load(Ordering::SeqCst)
}

/// Foreign waits entered so far.
#[cfg(feature = "proof-counters")]
pub fn wait_enters() -> i64 {
    WAIT_ENTERS.load(Ordering::SeqCst)
}

/// Foreign waits left so far; equals the enters once every wait has returned.
#[cfg(feature = "proof-counters")]
pub fn wait_leaves() -> i64 {
    WAIT_LEAVES.load(Ordering::SeqCst)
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

/// A registered runtime taken out of the registry for one dispatch, so a
/// reentrant call cannot borrow the registry. It goes back on a normal exit,
/// finishing any close or replacement the handler asked for. If the dispatch
/// panicked, it is dropped instead (its Jac hold is released) and the
/// registration counts as closed: the handle then answers CLOSED rather than
/// keeping a runtime a panic left half updated.
struct Checkout {
    slot: u32,
    runtime: Option<Runtime<State>>,
}

impl Checkout {
    fn take(handle: i64) -> Option<Self> {
        let (slot, _) = unpack(handle)?;
        let runtime = WINDOWS.with(|windows| windows.borrow_mut().check_out(handle))?;
        Some(Self { slot, runtime: Some(runtime) })
    }

    fn runtime(&mut self) -> &mut Runtime<State> {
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
            if std::thread::panicking() {
                registry.abandon(self.slot, runtime)
            } else {
                registry.check_in(self.slot, runtime)
            }
        });
        drop(discard);
    }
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
    guard(|| match WINDOWS.with(|windows| windows.borrow_mut().close(id)) {
        Some(discard) => {
            drop(discard);
            0
        }
        None => CLOSED,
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
