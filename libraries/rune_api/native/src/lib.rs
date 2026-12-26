//! The Rune runtime Jac drives (window loop, component scenes, widgets) and the exports that
//! give Jac the rest of Rune's API.
mod callbacks;
mod commands;
mod events;
mod exports;
mod inputs;
mod kit_layers;
mod media;
mod overlays;
mod panels;
mod scene;
mod shell;
mod slots;
mod text_box;
mod widgets;

pub use events::*;
pub use exports::*;
pub use inputs::*;
pub use kit_layers::*;
pub use media::*;
pub use overlays::*;
pub use panels::*;
pub use scene::ComponentScene;
pub use shell::*;
pub use slots::{EditSlot, StateId};
pub use text_box::*;
pub use widgets::*;

use commands::{clear_commands, in_window, run_commands};
use scene::ScenePass;
use slots::{adopt, lend, with_store, Store};
use std::cell::RefCell;

// `rune::el` and `rune::text` each name a module as well as a function, and neojac cannot import
// such a name (jaseci-labs/neojac#272), so these name the functions by their own paths.
pub use rune::el::{el, text};

// --- the app Rune runs, and the Jac handlers it keeps --------------------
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
    store: Store,
    installation: std::rc::Rc<RefCell<Option<Installation>>>,
    /// The revision of the scene on screen, which keys its marker; 0 before the first.
    scene_revision: i64,
    /// The theme of the window's text boxes, default text colour and page.
    kit: Kit,
    /// The pop-up menu the window draws itself, where the system has none.
    popup: Option<rune::PopupMenuRequest>,
    /// The menu bar the window draws itself, where the system shows none.
    menubar: rune_kit::MenubarState,
    /// Set when a new scene may ask for other windows.
    windows_stale: bool,
    pub received: i64,
}

impl Default for App {
    fn default() -> Self {
        App { component_revision: Default::default(), component_poll: None, scene: None, store: Store::default(), installation: Default::default(), scene_revision: 0, kit: Kit::neutral(true), popup: None, menubar: Default::default(), windows_stale: false, received: -1 }
    }
}

fn view_app(state: &App, cx: &mut Cx<App>) -> El {
    cx.foreground(state.kit.c.text_base);
    let page = match &state.scene {
        Some(scene) => {
            let mut paint = ScenePass { app: state, cx, layer: Vec::new() };
            let mut base = scene.render(&mut paint).fill(state.kit.c.page);
            if let Some(bar) = shell::menu_bar(state, paint.cx, &mut paint.layer) {
                let page = base.w_full().grow(1.0).min_h(0.0);
                base = rune::col().fill(state.kit.c.page).child(bar).child(page);
            }
            shell::popup_overlay(state, paint.cx, &mut paint.layer);
            // Always the same root, so opening an overlay keeps every element's identity.
            rune_kit::headless::root(base, paint.layer)
        }
        None => rune::el::el(),
    };
    match revision_marker(state) {
        Some(marker) => page.child(marker),
        None => page,
    }
}

/// An empty, inert element keyed by the scene's revision. Rune applies a scene and mounts
/// its elements in the same frame step, so the mount says that revision is the one on
/// screen. The key is the revision, never the view pass: a view that Rune runs again keeps
/// the key and the marker mounts once. The marker stays while its scene does, so a view run
/// again builds the same tree, as Rune's debug check of live-only handlers expects. Out of the
/// layout flow and out of input, it changes neither a layout nor a pick.
fn revision_marker(state: &App) -> Option<El> {
    let token = Some(state.scene_revision).filter(|token| *token > 0)?;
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
            if previous >= 0 && token > previous && lend(&mut app.store, || notify(token)) == token {
                revision.set(token);
            }
        }
        None => {
            lend(&mut app.store, || notify(token));
        }
    }
}

/// Own a Jac string for a callback returning Rust's String, such as a virtual row key.
pub fn owned_string(value: &str) -> String {
    value.to_owned()
}

/// A column and its width after a resize: Rune's borrowed `(&str, f32)`, owned so Jac can take it.
#[derive(Clone, Debug, PartialEq)]
pub struct ColumnWidth {
    pub column: String,
    pub width: f32,
}

impl ColumnWidth {
    pub fn new(column: &str, width: f32) -> Self {
        ColumnWidth { column: column.to_string(), width }
    }
}

/// Attaches a handler Rust keeps: `f` is a Jac closure and outlives this call.
pub fn on_press(e: El, f: impl Fn() -> i64 + 'static) -> El {
    e.on_press(move |app: &mut App, tx: &mut Tx| {
        deliver(app, Some(tx), || f());
    })
}

/// A Rune handler that runs a Jac one.
pub(crate) fn jac_handler<F: Fn() -> i64 + ?Sized + 'static>(
    run: &std::rc::Rc<F>,
) -> impl Fn(&mut App, &mut Tx) + Clone + 'static {
    let run = run.clone();
    move |app, tx| {
        deliver(app, Some(tx), || run());
    }
}

/// Runs a Jac handler for a Rune event and records its answer in `received`. Nothing runs before
/// the first revision is shown. A transaction, when the event has one, wakes the poll so Jac
/// publishes the next revision. The answer 1 means "handled" where Rune asks for a bool.
pub(crate) fn deliver(app: &mut App, tx: Option<&mut Tx>, call: impl FnOnce() -> i64) -> bool {
    if app.component_poll.is_some() && app.component_revision.get() <= 0 {
        return false;
    }
    let window = tx.as_ref().and_then(|tx| tx.window_key()).map(str::to_string);
    app.received = in_window(window.as_deref(), || lend(&mut app.store, call));
    if let Some(tx) = tx.filter(|_| app.component_poll.is_some()) {
        tx.wake_after(std::time::Duration::ZERO);
        // The main window's poll renders Jac's next revision.
        if window.is_some_and(|key| key != "main") {
            shell::wake();
        }
    }
    app.received == 1
}

/// Value providers obey the same window, revision and store rules as input handlers.
/// No answer (including input before the first revision) leaves the event unhandled.
pub(crate) fn provide<T>(app: &mut App, tx: Option<&mut Tx>, call: impl FnOnce() -> Option<T>) -> Option<T> {
    let mut answer = None;
    deliver(app, tx, || {
        answer = call();
        i64::from(answer.is_some())
    });
    answer
}

// --- a real window on Rune's own event loop ------------------------------
//
// `stage_component_window` prepares the first scene and `run_staged_window` runs it. Each poll
// publishes the next revision, then runs the commands Jac queued.

/// A scene the window shows next, and who to tell once it is on screen.
struct WindowTree {
    scene: ComponentScene,
    installed: Installation,
}

impl WindowTree {
    // Each candidate owns a distinct slot so an older pass cannot publish a newer token.
    fn install(self, app: &mut App) {
        app.scene = Some(self.scene);
        app.windows_stale = true;
        app.scene_revision = self.installed.0;
        app.installation = std::rc::Rc::new(RefCell::new(Some(self.installed)));
    }
}

thread_local! {
    static PENDING_WINDOW: RefCell<Option<(WindowTree, Box<dyn Fn() -> i64>)>> = const { RefCell::new(None) };
    static WINDOW_UPDATE: RefCell<Option<WindowTree>> = const { RefCell::new(None) };
}

/// Queues the next revision. The next poll installs it, after Rune has finished dispatching
/// against the scene on screen.
pub fn update_window_revision(scene: ComponentScene, revision: i64, shown: impl Fn(i64) -> i64 + 'static) {
    let update = WindowTree { scene, installed: (revision, Box::new(shown)) };
    // Release the superseded scene and callback outside the queue borrow.
    let superseded = WINDOW_UPDATE.with(|pending| pending.borrow_mut().replace(update));
    drop(superseded);
}

fn window_init() -> App {
    let (tree, poll) = PENDING_WINDOW
        .with(|pending| pending.borrow_mut().take())
        .expect("stage_component_window prepares a scene before the window opens");
    let mut app = App { component_poll: Some(poll), kit: window_frame().2, ..App::default() };
    tree.install(&mut app);
    adopt(&mut app);
    app
}

fn window_poll(app: &mut App, clock: f64, tx: &mut Tx) -> bool {
    if app.component_poll.is_none() {
        return false;
    }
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
    let fired = shell::run_due(app, tx, clock);
    let decoded = media::media_due(app, tx);
    let Some(poll) = &app.component_poll else { return false };
    let status = lend(&mut app.store, || poll());
    let update = WINDOW_UPDATE.with(|pending| pending.borrow_mut().take());
    let mut installed = false;
    if status != 0 || update.is_some() {
        match update {
            Some(tree) if status > app.component_revision.get() && tree.installed.0 == status => {
                tree.install(app);
                // One follow-up observes writes made by commit effects.
                tx.wake_after(std::time::Duration::ZERO);
                installed = true;
            }
            _ => {
                app.component_revision.set(-1);
                tx.quit();
                return true;
            }
        }
    }
    let ran = run_commands(app, tx);
    shell::after_poll(app, tx, clock);
    fired || decoded || installed || ran
}

/// Poll returns zero when idle, the submitted revision on update, or
/// a negative value to quit. Wake on input and once after each installation.
pub fn stage_component_window(scene: ComponentScene, revision: i64, shown: impl Fn(i64) -> i64 + 'static, poll: impl Fn() -> i64 + 'static) -> bool {
    if revision <= 0 { return false; }
    let candidate = WindowTree { scene, installed: (revision, Box::new(shown)) };
    let previous = PENDING_WINDOW.with(|pending| pending.borrow_mut().replace((candidate, Box::new(poll))));
    drop(previous);
    true
}

thread_local! {
    static WINDOW_FRAME: RefCell<(String, (f32, f32), Kit)> =
        RefCell::new(("Jac/Rune".to_string(), (320.0, 240.0), Kit::neutral(true)));
}

/// Sets the title, size and theme of the next window.
pub fn window_setup(title: impl Into<String>, width: f32, height: f32, kit: &Kit) {
    let frame = (title.into(), (width.max(1.0), height.max(1.0)), kit.clone());
    WINDOW_FRAME.with(|slot| *slot.borrow_mut() = frame);
}

pub(crate) fn window_frame() -> (String, (f32, f32), Kit) {
    WINDOW_FRAME.with(|slot| slot.borrow().clone())
}

/// Opens the window `stage_component_window` prepared and runs Rune's event loop until a poll
/// quits it. No arguments, so Jac can call it with `wait flow` and release the program's lock
/// while the loop runs; a `flow` worker keeps running meanwhile, and a callback takes the lock
/// again. Returns after the runtime and the handlers it kept are dropped: Rune's default quit
/// ends the process without destructors, and `orderly_exit` makes `run` return.
pub fn run_staged_window() {
    struct WindowCleanup;
    impl Drop for WindowCleanup {
        fn drop(&mut self) {
            drop(WINDOW_UPDATE.with(|pending| pending.borrow_mut().take()));
            drop(PENDING_WINDOW.with(|pending| pending.borrow_mut().take()));
            clear_commands();
            shell::window_closed();
        }
    }
    let _cleanup = WindowCleanup;
    rune::orderly_exit();
    let (title, size, _) = window_frame();
    let mut spec = AppSpec::new(title, size, window_init, view_app);
    spec.poll = Some(window_poll);
    spec.on_key = Some(shell::key_pressed);
    spec.min_size = shell::min_size();
    spec.setup = Some(shell::setup);
    shell::configure_app(rune::App::new(spec)).run();
}

#[cfg(test)]
mod view_tests;
#[cfg(test)]
mod callback_tests;
#[cfg(test)]
mod typing_tests;
