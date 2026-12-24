//! The Rune runtime Jac drives (window loop, component scenes, text boxes) and the exports that
//! give Jac the rest of Rune's API.
mod callbacks;
mod exports;
mod text_box;

pub use exports::*;
pub use text_box::*;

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
    editors: Editors,
    installation: std::rc::Rc<RefCell<Option<Installation>>>,
    /// The theme of the window's text boxes, default text colour and page.
    kit: Kit,
    pub received: i64,
}

impl Default for App {
    fn default() -> Self {
        App { component_revision: Default::default(), component_poll: None, scene: None, editors: Editors::default(), installation: Default::default(), kit: Kit::neutral(true), received: -1 }
    }
}

fn view_app(state: &App, cx: &mut Cx<App>) -> El {
    cx.foreground(state.kit.c.text_base);
    let scene = match &state.scene {
        Some(scene) => scene.render(&state.editors, &state.kit).fill(state.kit.c.page),
        None => rune::el::el(),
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

// --- a real window on Rune's own event loop ------------------------------
//
// `stage_component_window` prepares the first scene and `run_staged_window` runs it. Each poll
// publishes the next revision.

/// A scene the window shows next, and who to tell once it is on screen.
struct WindowTree {
    scene: ComponentScene,
    installed: Installation,
}

impl WindowTree {
    // Each candidate owns a distinct slot so an older pass cannot publish a newer token.
    fn install(self, app: &mut App) {
        app.scene = Some(self.scene);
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
    adopt_drafts(&mut app);
    app
}

fn window_poll(app: &mut App, _clock: f64, tx: &mut Tx) -> bool {
    let Some(poll) = &app.component_poll else { return false };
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
        if status > app.component_revision.get() && tree.installed.0 == status {
            tree.install(app);
            // One follow-up observes writes made by commit effects.
            tx.wake_after(std::time::Duration::ZERO);
            return true;
        }
    }
    app.component_revision.set(-1);
    tx.quit();
    true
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
        }
    }
    let _cleanup = WindowCleanup;
    rune::orderly_exit();
    let (title, size, _) = window_frame();
    let mut spec = AppSpec::new(title, size, window_init, view_app);
    spec.poll = Some(window_poll);
    rune::App::new(spec).run();
}

#[cfg(test)]
mod view_tests;
#[cfg(test)]
mod callback_tests;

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
    Input(BoxSpec),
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

    fn render(&self, editors: &Editors, kit: &Kit) -> El {
        let mut tree = self.base.clone();
        for child in &self.children {
            tree = tree.child(match child {
                SceneChild::Static(el) => el.clone(),
                SceneChild::Branch(branch) => branch.render(editors, kit),
                SceneChild::List(list) => list.render(),
                SceneChild::Input(field) => field.render(editors, kit),
            });
        }
        tree
    }
}

#[cfg(test)]
mod typing_tests;
