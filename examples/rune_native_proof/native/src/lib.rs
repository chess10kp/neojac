//! Native linking baseline. General typed bindings and ownership are separate gates.

use std::ffi::c_void;

use rune::{AppSpec, Cx, El, Env, Runtime, Tx};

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
                        state.received = callback.fire();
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
    pub(crate) fn fire(&self) -> i64 {
        (self.fire)(self.context)
    }
}
impl Drop for Callback {
    fn drop(&mut self) {
        (self.release)(self.context);
    }
}
thread_local! {
    static WINDOWS: RefCell<HashMap<i64, Runtime<State>>> = RefCell::new(HashMap::new());
}
static NEXT_ID: AtomicU64 = AtomicU64::new(1);

/// Transfers one held context to a UI-thread-owned registration, even on failure.
/// Both callbacks must contain their own exceptions and must not unwind.
#[unsafe(no_mangle)]
pub extern "C" fn retained_open(
    context: *mut c_void,
    fire: extern "C" fn(*mut c_void) -> i64,
    release: extern "C" fn(*mut c_void),
) -> i64 {
    let callback = Rc::new(Callback {
        context,
        fire,
        release,
    });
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
        id
    }))
    .unwrap_or(-1)
}

/// Missing, closed, and other-thread handles reject without reading a Jac pointer.
#[unsafe(no_mangle)]
pub extern "C" fn retained_click(id: i64) -> i64 {
    std::panic::catch_unwind(|| {
        // Remove before dispatch so reentrant operations cannot borrow the registry.
        let Some(mut runtime) = WINDOWS.with(|windows| windows.borrow_mut().remove(&id)) else {
            return -2;
        };
        let (x, y) = runtime.find("switch").expect("switch layout");
        runtime.pointer_down(x, y);
        runtime.pointer_up(x, y);
        runtime.frame(1.0 / 60.0);
        let result = runtime.state.received;
        WINDOWS.with(|windows| {
            windows.borrow_mut().insert(id, runtime);
        });
        result
    })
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
        let Some(mut runtime) = WINDOWS.with(|windows| windows.borrow_mut().remove(&id)) else {
            return -2;
        };
        let replacement = Rc::new(Callback {
            context,
            fire,
            release,
        });
        // Assigning drops the previous handler; the view closure holds no
        // second reference, so its Jac hold is released here, while the
        // registry is not borrowed.
        runtime.state.retained = Some(replacement);
        WINDOWS.with(|windows| {
            windows.borrow_mut().insert(id, runtime);
        });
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
