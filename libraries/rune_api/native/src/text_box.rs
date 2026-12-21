//! Text boxes a Jac program can use in a real window.
//!
//! Rune edits a box through `&mut App`, so the text lives in `App` while Rune has
//! control. While Jac code runs, `lend` moves it into a thread-local store, so a
//! handler reads and writes it without borrowing the app again.

use super::*;

thread_local! {
    static STORE: RefCell<Editors> = RefCell::new(Editors::default());
}

/// Moves every draft from `from` into `to`.
fn hand_over(from: &mut Editors, to: &mut Editors) {
    to.drafts.append(&mut from.drafts);
}

/// Runs Jac code with the app's drafts in the store.
pub(crate) fn lend<R>(editors: &mut Editors, call: impl FnOnce() -> R) -> R {
    STORE.with(|store| hand_over(editors, &mut store.borrow_mut()));
    let answer = call();
    STORE.with(|store| hand_over(&mut store.borrow_mut(), editors));
    answer
}

pub fn text_box(initial: impl Into<String>) -> EditorId {
    let id = EditorId(std::rc::Rc::new(()));
    STORE.with(|store| {
        let mut store = store.borrow_mut();
        store.sweep();
        store.drafts.push(Draft {
            id: std::rc::Rc::downgrade(&id.0),
            edit: rune::TextEdit::new(initial),
            change: None,
        });
    });
    id
}

pub fn box_text(id: &EditorId) -> String {
    STORE.with(|store| store.borrow_mut().lookup(id).map(|d| d.edit.text.clone())).unwrap_or_default()
}

pub fn box_set(id: &EditorId, text: impl Into<String>) -> bool {
    STORE.with(|store| store.borrow_mut().lookup(id).map(|d| d.edit.replace_text(text)).is_some())
}

#[derive(Clone, Copy, PartialEq)]
pub(crate) enum FieldKind {
    Line,
    Area,
    Code,
}

type Handler = std::rc::Rc<dyn Fn() -> i64>;

#[derive(Clone)]
pub(crate) struct BoxSpec {
    pub(crate) id: EditorId,
    key: String,
    label: String,
    kit: Box<Kit>,
    kind: FieldKind,
    changed: Option<Handler>,
    submit: Option<Handler>,
}

impl BoxSpec {
    pub(crate) fn plain(id: &EditorId, key: impl Into<String>, label: impl Into<String>, kit: &Kit, kind: FieldKind) -> Self {
        BoxSpec {
            id: id.clone(),
            key: key.into(),
            label: label.into(),
            kit: Box::new(kit.clone()),
            kind,
            changed: None,
            submit: None,
        }
    }

    pub(crate) fn render(&self, editors: &Editors) -> El {
        let edit = &editors.get(&self.id).unwrap().edit;
        let access = self.id.clone();
        let change = self.id.clone();
        let changed = self.changed.clone();
        let edited = move |app: &mut App, tx: &mut Tx| app.edited(&change, changed.as_deref(), tx);
        let lend_edit = lend_draft(access);
        let element = match self.kind {
            FieldKind::Line => {
                let mut input = rune_kit::TextInput::new(edit)
                    .label(self.label.clone())
                    .placeholder(self.label.clone())
                    .width(None)
                    .on_edit::<App>(lend_edit)
                    .on_change::<App>(edited);
                if let Some(submit) = self.submit.clone() {
                    let id = self.id.clone();
                    input = input.on_key_preview::<App>(move |app, event, tx| {
                        let composing = app.editors.get(&id).is_some_and(|d| d.edit.is_composing());
                        if event.key != rune::Key::Enter || event.mods.shift || composing {
                            return false;
                        }
                        deliver(app, Some(tx), || submit());
                        true
                    });
                }
                input.build(&self.kit)
            }
            FieldKind::Area => rune_kit::TextArea::new(edit)
                .label(self.label.clone())
                .placeholder(self.label.clone())
                .width(None)
                .on_edit::<App>(lend_edit)
                .on_change::<App>(edited)
                .build(&self.kit),
            // The editor is as tall as its text, so a scrolling box fills the space around it.
            FieldKind::Code => {
                let editor = rune_kit::CodeEditor::new(edit)
                    .placeholder(self.label.clone())
                    .on_edit::<App>(lend_edit)
                    .on_change::<App>(edited)
                    .build(&self.kit)
                    .grow(1.0)
                    .key(self.key.clone());
                return rune::col()
                    .key(format!("{}:scroll", self.key))
                    .grow(1.0)
                    .min_h(0.0)
                    .scroll(rune::ScrollSpec { stick_bottom: false })
                    .child(editor);
            }
        };
        element.key(self.key.clone())
    }
}

/// Lends Rune the draft it edits.
fn lend_draft(id: EditorId) -> impl for<'a> Fn(&'a mut App) -> &'a mut rune::TextEdit {
    move |app| app.editors.access(&id)
}

fn scene_field(mut scene: ComponentScene, field: BoxSpec) -> ComponentScene {
    scene.children.push(SceneChild::Input(field));
    scene
}

/// Adds a one-line text box. `changed` runs after each edit, `submit` on Enter.
pub fn scene_text_box(
    scene: ComponentScene,
    id: &EditorId,
    key: impl Into<String>,
    label: impl Into<String>,
    changed: impl Fn() -> i64 + 'static,
    submit: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let mut field = BoxSpec::plain(id, key, label, &Kit::neutral(true), FieldKind::Line);
    field.changed = Some(std::rc::Rc::new(changed));
    field.submit = Some(std::rc::Rc::new(submit));
    scene_field(scene, field)
}

/// Adds a code editor that fills the remaining height.
pub fn scene_code(
    scene: ComponentScene,
    id: &EditorId,
    key: impl Into<String>,
    label: impl Into<String>,
    changed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let mut field = BoxSpec::plain(id, key, label, &Kit::neutral(true), FieldKind::Code);
    field.changed = Some(std::rc::Rc::new(changed));
    scene_field(scene, field)
}

/// Adds a scrolling list that builds only the rows on screen. `row_id` and `row`
/// run during layout, so they must only read. A row's id must stay with its item.
pub fn scene_list(
    scene: ComponentScene,
    key: impl Into<String>,
    count: i64,
    row_height: f32,
    follow_end: bool,
    row_id: impl Fn(i64) -> i64 + 'static,
    row: impl Fn(i64) -> El + 'static,
) -> ComponentScene {
    let mut scene = scene;
    scene.children.push(SceneChild::List(ListRows {
        key: key.into(),
        count: count.max(0) as usize,
        row_height,
        follow_end,
        row_id: std::rc::Rc::new(row_id),
        row: std::rc::Rc::new(row),
    }));
    scene
}

#[derive(Clone)]
pub(crate) struct ListRows {
    key: String,
    count: usize,
    row_height: f32,
    follow_end: bool,
    row_id: std::rc::Rc<dyn Fn(i64) -> i64>,
    row: std::rc::Rc<dyn Fn(i64) -> El>,
}

impl ListRows {
    pub(crate) fn render(&self) -> El {
        let (row_id, row) = (self.row_id.clone(), self.row.clone());
        let rows = rune::col().key("rows").growth(rune::GrowthSpec::default()).virtual_rows(
            self.count,
            self.row_height,
            move |_: &App, i| row_id(i as i64).to_string().into(),
            move |_: &App, i| row(i as i64),
        );
        rune::col()
            .key(self.key.clone())
            .grow(1.0)
            .min_h(0.0)
            .scroll(rune::ScrollSpec { stick_bottom: self.follow_end })
            .child(rows)
    }
}

/// Replaces what the window shows. The next poll installs it.
pub fn update_window_scene(scene: ComponentScene) {
    queue_window_update(WindowTree { tree: Content::Scene(scene), installed: None });
}

/// Gives the app the boxes made before the window opened.
pub(crate) fn adopt_drafts(app: &mut App) {
    STORE.with(|store| hand_over(&mut store.borrow_mut(), &mut app.editors));
}

pub fn run_window_scene(scene: ComponentScene, seconds: f64) {
    stage_window_tree(WindowTree { tree: Content::Scene(scene), installed: None }, seconds);
    run_staged_window();
}
