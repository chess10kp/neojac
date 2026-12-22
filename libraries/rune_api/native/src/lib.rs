//! The Rune runtime Jac drives (window loop, component scenes, text boxes) and the exports that
//! give Jac the rest of Rune's API.
mod async_window;
mod context_adapter;
mod editor_adapter;
mod text_box;
mod event_adapter;
mod exports;
mod callbacks;
mod multiple_interests;
#[cfg(target_os = "linux")]
pub mod reactor;
mod runtime_controls;
mod window_config;
mod window_lifecycle;
mod window_services;

pub use async_window::*;
pub use context_adapter::*;
pub use editor_adapter::*;
pub use text_box::*;
pub use event_adapter::*;
pub use exports::*;
pub use multiple_interests::*;
pub use window_config::*;
pub use window_lifecycle::*;
pub use window_services::*;

use std::cell::RefCell;

// `rune::el` and `rune::text` each name a module as well as a function, and neojac cannot import
// such a name (jaseci-labs/neojac#272), so Jac calls these.

pub fn el() -> El {
    rune::el::el()
}

pub fn text(content: impl Into<String>) -> El {
    rune::el::text(content.into())
}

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
    tree: Option<El>,
    pub received: i64,
}

impl Default for App {
    fn default() -> Self {
        App { component_revision: Default::default(), component_poll: None, scene: None, editors: Editors::default(), installation: Default::default(), tree: None, received: -1 }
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

// --- a real window on Rune's own event loop ------------------------------
//
// `stage_component_window` prepares the first scene and `run_staged_window` (or
// `run_async_window`) runs it. Each poll publishes the next revision.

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
    let mut app = App { component_poll: Some(poll), ..App::default() };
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
    static WINDOW_FRAME: RefCell<(String, (f32, f32))> =
        RefCell::new(("Jac/Rune".to_string(), (320.0, 240.0)));
}

/// Sets the title and size of the next window.
pub fn window_setup(title: impl Into<String>, width: f32, height: f32) {
    let frame = (title.into(), (width.max(1.0), height.max(1.0)));
    WINDOW_FRAME.with(|slot| *slot.borrow_mut() = frame);
}

pub(crate) fn window_frame() -> (String, (f32, f32)) {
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
    let (title, size) = window_frame();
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

    pub fn input(mut self, id: &EditorId, key: impl Into<String>, label: impl Into<String>, kit: &Kit) -> Self {
        self.children.push(SceneChild::Input(BoxSpec::plain(id, key, label, kit, FieldKind::Line)));
        self
    }

    pub fn area(mut self, id: &EditorId, key: impl Into<String>, label: impl Into<String>, kit: &Kit) -> Self {
        self.children.push(SceneChild::Input(BoxSpec::plain(id, key, label, kit, FieldKind::Area)));
        self
    }

    fn valid(&self, editors: &Editors) -> bool {
        self.children.iter().all(|child| match child {
            SceneChild::Input(field) => editors.get(&field.id).is_some(),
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
                SceneChild::Input(field) => field.render(editors),
            });
        }
        tree
    }
}

#[cfg(test)]
mod typing_tests;
