//! Text boxes a Jac program can use in a real window. Their text is kept in the app's store.

use super::*;

/// Identity is the allocation, never a reused numeric index. Rune closures
/// retain it while a cloned element can still dispatch into its owning App.
#[derive(Clone)]
pub struct EditorId(pub(crate) std::rc::Rc<()>);

pub fn text_box(initial: impl Into<String>) -> EditorId {
    with_store(|store| EditorId(store.drafts.insert(rune::TextEdit::new(initial))))
}

pub fn box_text(id: &EditorId) -> String {
    with_store(|store| store.drafts.get(&id.0).map(|edit| edit.text.clone())).unwrap_or_default()
}

pub fn box_set(id: &EditorId, text: impl Into<String>) -> bool {
    with_store(|store| store.drafts.get_mut(&id.0).map(|edit| edit.replace_text(text)).is_some())
}

#[derive(Clone, Copy, PartialEq)]
pub(crate) enum FieldKind {
    Line,
    Code,
}

type Handler = std::rc::Rc<dyn Fn() -> i64>;

#[derive(Clone)]
pub(crate) struct BoxSpec {
    pub(crate) id: EditorId,
    key: String,
    label: String,
    kind: FieldKind,
    /// What an empty box shows.
    placeholder: String,
    disabled: bool,
    secret: bool,
    spellcheck: bool,
    /// The code editor's syntax highlighting language, "" for none.
    language: String,
    changed: Option<Handler>,
    submit: Option<Handler>,
}

impl BoxSpec {
    pub(crate) fn plain(id: &EditorId, key: impl Into<String>, label: impl Into<String>, kind: FieldKind) -> Self {
        let label = label.into();
        BoxSpec {
            id: id.clone(),
            key: key.into(),
            placeholder: label.clone(),
            label,
            kind,
            disabled: false,
            secret: false,
            spellcheck: false,
            language: String::new(),
            changed: None,
            submit: None,
        }
    }

    pub(crate) fn render(&self, store: &Store, kit: &Kit) -> El {
        let edit = store.drafts.get(&self.id.0).expect("text box held by the scene");
        let changed = self.changed.clone();
        let edited = move |app: &mut App, tx: &mut Tx| {
            if let Some(changed) = &changed {
                deliver(app, Some(tx), || changed());
            }
        };
        let lend_edit = lend_draft(self.id.clone());
        let element = match self.kind {
            FieldKind::Line => {
                let mut input = rune_kit::TextInput::new(edit)
                    .label(self.label.clone())
                    .placeholder(self.placeholder.clone())
                    .width(None)
                    .disabled(self.disabled)
                    .spellcheck(self.spellcheck)
                    .on_edit::<App>(lend_edit)
                    .on_change::<App>(edited);
                if self.secret {
                    input = input.secure();
                }
                if let Some(submit) = self.submit.clone().filter(|_| !self.disabled) {
                    let id = self.id.clone();
                    input = input.on_key_preview::<App>(move |app, event, tx| {
                        let composing = app.store.drafts.get(&id.0).is_some_and(|edit| edit.is_composing());
                        if event.key != rune::Key::Enter || event.mods.shift || composing {
                            return false;
                        }
                        deliver(app, Some(tx), || submit());
                        true
                    });
                }
                input.build(kit)
            }
            // The editor is as tall as its text, so a scrolling box fills the space around it.
            FieldKind::Code => {
                let mut editor = rune_kit::CodeEditor::new(edit)
                    .placeholder(self.placeholder.clone())
                    .spellcheck(self.spellcheck)
                    .on_edit::<App>(lend_edit)
                    .on_change::<App>(edited);
                if !self.language.is_empty() {
                    editor = editor.language(self.language.clone());
                }
                let editor = editor
                    .build(kit)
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
pub(crate) fn lend_draft(id: EditorId) -> impl for<'a> Fn(&'a mut App) -> &'a mut rune::TextEdit {
    move |app| app.store.drafts.get_mut(&id.0).expect("text box held by the scene")
}

fn scene_field(scene: ComponentScene, field: BoxSpec) -> ComponentScene {
    scene.built(move |paint| field.render(&paint.app.store, &paint.app.kit))
}

/// Adds a one-line text box. `placeholder` "" shows the label; a `secret` box masks its text, and
/// `spellcheck` marks misspelled words. `changed` runs after each edit, `submit` on Enter.
pub fn scene_text_box(
    scene: ComponentScene,
    id: &EditorId,
    key: impl Into<String>,
    label: impl Into<String>,
    placeholder: impl Into<String>,
    disabled: bool,
    secret: bool,
    spellcheck: bool,
    changed: impl Fn() -> i64 + 'static,
    submit: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let mut field = BoxSpec::plain(id, key, label, FieldKind::Line);
    let placeholder = placeholder.into();
    if !placeholder.is_empty() {
        field.placeholder = placeholder;
    }
    field.disabled = disabled;
    field.secret = secret;
    field.spellcheck = spellcheck;
    field.changed = Some(std::rc::Rc::new(changed));
    field.submit = Some(std::rc::Rc::new(submit));
    scene_field(scene, field)
}

/// Adds a code editor that fills the remaining height, highlighted as `language` ("" for
/// plain text).
pub fn scene_code(
    scene: ComponentScene,
    id: &EditorId,
    key: impl Into<String>,
    label: impl Into<String>,
    language: impl Into<String>,
    spellcheck: bool,
    changed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let mut field = BoxSpec::plain(id, key, label, FieldKind::Code);
    field.language = language.into();
    field.spellcheck = spellcheck;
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
    let rows = ListRows {
        key: key.into(),
        count: count.max(0) as usize,
        row_height,
        follow_end,
        row_id: std::rc::Rc::new(row_id),
        row: std::rc::Rc::new(row),
    };
    scene.built(move |_| rows.render())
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
