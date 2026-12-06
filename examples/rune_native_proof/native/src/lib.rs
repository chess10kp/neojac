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
    std::panic::catch_unwind(|| check(context, callback)).unwrap_or(-1)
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
    cell::RefCell,
    collections::HashMap,
    rc::Rc,
    sync::atomic::{AtomicI64, AtomicU64, Ordering},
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
        (self.release)(self.context);
        LIVE_CALLBACK_ROOTS.fetch_sub(1, Ordering::SeqCst);
        TOKEN_FINAL_DROPS.fetch_add(1, Ordering::SeqCst);
    }
}
struct InFlightGuard;
impl Drop for InFlightGuard {
    fn drop(&mut self) {
        CALLBACKS_IN_FLIGHT.fetch_sub(1, Ordering::SeqCst);
    }
}
/// The registrations of one UI thread. If the thread ends without closing them,
/// the thread-local destructor drops them: the registration count is corrected
/// here, but each Jac release callback then runs without the program lock and
/// possibly after the Jac runtime retired, so a handle must be closed on its
/// own thread before that thread exits.
#[derive(Default)]
struct Registry(HashMap<i64, Runtime<State>>);

impl std::ops::Deref for Registry {
    type Target = HashMap<i64, Runtime<State>>;
    fn deref(&self) -> &Self::Target {
        &self.0
    }
}

impl std::ops::DerefMut for Registry {
    fn deref_mut(&mut self) -> &mut Self::Target {
        &mut self.0
    }
}

impl Drop for Registry {
    fn drop(&mut self) {
        LIVE_REGISTRATIONS.fetch_sub(self.0.len() as i64, Ordering::SeqCst);
    }
}

thread_local! {
    static WINDOWS: RefCell<Registry> = RefCell::new(Registry::default());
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
#[unsafe(no_mangle)]
pub extern "C" fn retained_open(
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    let callback = Callback::new(context, fire, release);
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let raw = NEXT_ID.fetch_add(1, Ordering::Relaxed);
        let id = i64::try_from(raw).expect("registration IDs exhausted");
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
        WINDOWS.with(|windows| {
            windows.borrow_mut().insert(id, runtime);
        });
        LIVE_REGISTRATIONS.fetch_add(1, Ordering::SeqCst);
        id
    }))
    .unwrap_or(-1)
}

/// Missing, closed, and other-thread handles reject without reading a Jac pointer.
#[unsafe(no_mangle)]
pub extern "C" fn retained_click(id: i64) -> i64 {
    dispatch_click(id)
}

/// A registered runtime taken out of the registry for one operation, so a
/// reentrant call cannot borrow the registry. It goes back on a normal exit. If
/// the operation panicked, it is dropped instead (its Jac hold is released) and
/// the registration counts as closed: the handle then answers -2 rather than
/// keeping a runtime a panic left half updated.
struct Checkout {
    id: i64,
    runtime: Option<Runtime<State>>,
}

impl Checkout {
    fn take(id: i64) -> Option<Self> {
        let runtime = WINDOWS.with(|windows| windows.borrow_mut().remove(&id))?;
        Some(Self { id, runtime: Some(runtime) })
    }

    fn runtime(&mut self) -> &mut Runtime<State> {
        self.runtime.as_mut().expect("runtime is held until the checkout drops")
    }
}

impl Drop for Checkout {
    fn drop(&mut self) {
        let Some(runtime) = self.runtime.take() else { return };
        if std::thread::panicking() {
            LIVE_REGISTRATIONS.fetch_sub(1, Ordering::SeqCst);
            drop(runtime);
        } else {
            WINDOWS.with(|windows| {
                windows.borrow_mut().insert(self.id, runtime);
            });
        }
    }
}

fn dispatch_click(id: i64) -> i64 {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let Some(mut held) = Checkout::take(id) else {
            return -2;
        };
        let runtime = held.runtime();
        let (x, y) = runtime.find("switch").expect("switch layout");
        runtime.pointer_down(x, y);
        runtime.pointer_up(x, y);
        runtime.frame(1.0 / 60.0);
        runtime.state.received
    }))
    .unwrap_or(-1)
}

/// Test hook: takes the registration out like a click and panics, to prove a
/// panic leaves the counters balanced and the handle closed.
#[cfg(feature = "proof-counters")]
pub fn retained_click_panicking(id: i64) -> i64 {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let Some(_held) = Checkout::take(id) else {
            return -2;
        };
        panic!("injected panic while a registration is checked out");
    }))
    .unwrap_or(-1)
}

/// Replaces the handler a live registration holds. The old context is released
/// at the swap, on the registering thread; the handle stays valid and reaches
/// only the new handler. Returns 0, or -2 for a missing/other-thread handle.
#[unsafe(no_mangle)]
pub extern "C" fn retained_replace(
    id: i64,
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        // The new context is owned from here on, even when the handle is gone.
        let replacement = Callback::new(context, fire, release);
        let Some(mut held) = Checkout::take(id) else {
            return -2;
        };
        // Assigning drops the previous handler; the view closure holds no
        // second reference, so its Jac hold is released here, while the
        // registry is not borrowed.
        held.runtime().state.retained = Some(replacement);
        0
    }))
    .unwrap_or(-1)
}

/// Must run on the registering UI thread before the Jac runtime retires.
#[unsafe(no_mangle)]
pub extern "C" fn retained_close(id: i64) -> i64 {
    std::panic::catch_unwind(|| {
        let runtime = WINDOWS.with(|windows| windows.borrow_mut().remove(&id));
        if runtime.is_none() {
            return -2;
        }
        LIVE_REGISTRATIONS.fetch_sub(1, Ordering::SeqCst);
        drop(runtime); // final closure/state owner releases the Jac hold here
        0
    })
    .unwrap_or(-1)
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
            result = Some(dispatch_click(id));
        }
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    result.unwrap_or_else(|| dispatch_click(id))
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
    rune::run(spec);
}

/// Opens a real window, runs Rune's event loop over the tree, and quits after
/// `seconds`. Returns after the runtime and the handlers it kept are dropped,
/// so the caller can observe state the handlers changed. Rune's default quit
/// ends the process without destructors; `orderly_exit` makes `run` return.
pub fn run_window(tree: El, seconds: f64) {
    stage_window(tree, seconds);
    run_staged_window();
}
