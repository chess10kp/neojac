//! Fields, pickers, tables and trees, whose state Rune edits.

use std::rc::Rc;
use std::sync::atomic::{AtomicU64, Ordering};

use super::slots::{lens, new_state, state, state_mut, with_state};
use super::text_box::lend_draft;
use super::*;

/// A read of a state's value from Jac code.
fn read<T: 'static, R: Default>(id: &StateId, get: impl FnOnce(&mut T) -> R) -> R {
    with_state::<T, R>(id, get).unwrap_or_default()
}

/// A Rune handler that runs `call` in Jac.
fn notify(call: Rc<dyn Fn() -> i64>) -> impl Fn(&mut App, &mut Tx) + 'static {
    move |app, tx| {
        deliver(app, Some(tx), || call());
    }
}

// --- buttons -----------------------------------------------------------------

fn button_variant(name: &str) -> rune_kit::ButtonVariant {
    use rune_kit::ButtonVariant as Variant;
    match name {
        "neutral" => Variant::Neutral,
        "danger" => Variant::Danger,
        "warning" => Variant::Warning,
        "outline" => Variant::Outline,
        "contrast" => Variant::Contrast,
        "submit" => Variant::Submit,
        "ghost" => Variant::Ghost,
        "ghost-muted" => Variant::GhostMuted,
        "ghost-faint" => Variant::GhostFaint,
        "loading" => Variant::Loading,
        other => panic!("unknown button variant {other:?}"),
    }
}

fn button_icon(name: &str) -> Option<&'static rune::Icon> {
    use rune_kit::glyphs;
    Some(match name {
        "" => return None,
        "arrow-right" => &glyphs::ARROW_RIGHT,
        "calendar" => &glyphs::CALENDAR,
        "check" => &glyphs::CHECK,
        "chevron-down" => &glyphs::CHEVRON_DOWN,
        "chevron-left" => &glyphs::CHEVRON_LEFT,
        "chevron-right" => &glyphs::CHEVRON_RIGHT,
        "chevron-up" => &glyphs::CHEVRON_UP,
        "clock" => &glyphs::CLOCK,
        "close" => &glyphs::CLOSE,
        "copy" => &glyphs::COPY,
        "eye" => &glyphs::EYE,
        "eye-off" => &glyphs::EYE_OFF,
        "file" => &glyphs::FILE,
        "folder" => &glyphs::FOLDER,
        "info" => &glyphs::INFO,
        "keyboard" => &glyphs::KEYBOARD,
        "lock" => &glyphs::LOCK,
        "mic" => &glyphs::MIC,
        "minus" => &glyphs::MINUS,
        "plus" => &glyphs::PLUS,
        "search" => &glyphs::SEARCH,
        "sparkle" => &glyphs::SPARKLE,
        "star" => &glyphs::STAR,
        "warning" => &glyphs::WARNING,
        other => panic!("unknown button icon {other:?}"),
    })
}

/// A kit button with a variant, an optional icon (by name, "" for none) and a disabled state.
pub fn input_button(label: impl Into<String>, variant: &str, disabled: bool, icon: &str, kit: &Kit) -> El {
    let mut button = rune_kit::Button::new(label).variant(button_variant(variant)).disabled(disabled);
    if let Some(icon) = button_icon(icon) {
        button = button.icon(icon);
    }
    button.build(kit)
}

// --- password ----------------------------------------------------------------

struct Password {
    edit: rune::TextEdit,
    revealed: bool,
}

pub fn input_password(initial: impl Into<String>) -> StateId {
    new_state(Password { edit: rune::TextEdit::new(initial), revealed: false })
}

pub fn input_password_text(id: &StateId) -> String {
    read::<Password, _>(id, |password| password.edit.text.clone())
}

pub fn input_set_password(id: &StateId, text: impl Into<String>) {
    with_state::<Password, _>(id, |password| {
        password.edit.replace_text(text);
    });
}

/// A masked one-line field with a button that reveals it. `changed` runs after each edit,
/// `submit` on Enter.
pub fn scene_password(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    label: impl Into<String>,
    disabled: bool,
    changed: impl Fn() -> i64 + 'static,
    submit: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label) = (id.clone(), key.into(), label.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let submit: Rc<dyn Fn() -> i64> = Rc::new(submit);
    scene.built(move |paint| {
        let kit = &paint.app.kit;
        let password = state::<Password>(paint.app, &id);
        let (glyph, hint) = if password.revealed {
            (&rune_kit::glyphs::EYE_OFF, "Hide password")
        } else {
            (&rune_kit::glyphs::EYE, "Show password")
        };
        let toggle = id.clone();
        let reveal = rune_kit::IconButton::new(glyph)
            .label(hint)
            .variant(rune_kit::IconButtonVariant::GhostMuted)
            .disabled(disabled)
            .on_press(move |app: &mut App, _: &mut Tx| {
                let password = state_mut::<Password>(app, &toggle);
                password.revealed = !password.revealed;
            })
            .build(kit)
            .key("reveal");
        let edit = id.clone();
        rune_kit::TextInput::new(&password.edit)
            .label(label.clone())
            .placeholder(label.clone())
            .width(None)
            .secure()
            .revealed(password.revealed)
            .trailing(reveal)
            .disabled(disabled)
            .on_edit::<App>(move |app| &mut state_mut::<Password>(app, &edit).edit)
            .on_change::<App>(notify(changed.clone()))
            .on_submit::<App>(notify(submit.clone()))
            .build(kit)
            .key(key.clone())
    })
}

// --- labelled and multi-line text --------------------------------------------

/// A one-line field with a visible label, help under it and an error that marks it invalid
/// ("" for none).
pub fn scene_text_field(
    scene: ComponentScene,
    id: &EditorId,
    key: impl Into<String>,
    label: impl Into<String>,
    help: impl Into<String>,
    error: impl Into<String>,
    disabled: bool,
    changed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label, help, error) = (id.clone(), key.into(), label.into(), help.into(), error.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    scene.built(move |paint| {
        let edit = paint.app.store.drafts.get(&id.0).expect("text box held by the scene");
        let input = rune_kit::TextInput::new(edit)
            .label(label.clone())
            .width(None)
            .invalid(!error.is_empty())
            .disabled(disabled)
            .on_edit::<App>(lend_draft(id.clone()))
            .on_change::<App>(notify(changed.clone()))
            .build(&paint.app.kit)
            .key(format!("{key}-input"));
        let mut field = rune_kit::Field::new().label(label.clone()).control(input);
        if !help.is_empty() {
            field = field.suffix(help.clone());
        }
        if !error.is_empty() {
            field = field.error(error.clone());
        }
        field.build(&paint.app.kit).key(key.clone())
    })
}

/// A multi-line text box of `rows` lines. Enter starts a new line; `submit` runs on
/// Ctrl+Enter (Cmd+Enter on macOS).
pub fn scene_text_area(
    scene: ComponentScene,
    id: &EditorId,
    key: impl Into<String>,
    label: impl Into<String>,
    placeholder: impl Into<String>,
    rows: i64,
    disabled: bool,
    spellcheck: bool,
    changed: impl Fn() -> i64 + 'static,
    submit: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label, placeholder) = (id.clone(), key.into(), label.into(), placeholder.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let submit: Rc<dyn Fn() -> i64> = Rc::new(submit);
    scene.built(move |paint| {
        let edit = paint.app.store.drafts.get(&id.0).expect("text box held by the scene");
        rune_kit::TextArea::new(edit)
            .label(label.clone())
            .placeholder(placeholder.clone())
            .width(None)
            .auto_grow(rows.max(1) as usize, rows.max(1) as usize)
            .return_inserts_newline(true)
            .disabled(disabled)
            .spellcheck(spellcheck)
            .on_edit::<App>(lend_draft(id.clone()))
            .on_change::<App>(notify(changed.clone()))
            .on_submit::<App>(notify(submit.clone()))
            .build(&paint.app.kit)
            .key(key.clone())
    })
}

// --- numbers -----------------------------------------------------------------

pub fn input_number(has_value: bool, value: f64) -> StateId {
    new_state(rune_kit::NumberFieldState::new(has_value.then_some(value)))
}

pub fn input_number_value(id: &StateId) -> Option<f64> {
    read::<rune_kit::NumberFieldState, _>(id, |number| number.value())
}

pub fn input_set_number(id: &StateId, has_value: bool, value: f64) {
    with_state::<rune_kit::NumberFieldState, _>(id, |number| number.set_value(has_value.then_some(value)));
}

/// What a number field accepts and shows.
pub struct NumberSpec {
    min: Option<f64>,
    max: Option<f64>,
    step: f64,
    decimals: Option<u8>,
    stepper: bool,
    prefix: String,
    suffix: String,
    disabled: bool,
}

impl NumberSpec {
    pub fn new(step: f64, stepper: bool, disabled: bool) -> Self {
        NumberSpec {
            min: None,
            max: None,
            step,
            decimals: None,
            stepper,
            prefix: String::new(),
            suffix: String::new(),
            disabled,
        }
    }

    pub fn min(&mut self, min: f64) {
        self.min = Some(min);
    }

    pub fn max(&mut self, max: f64) {
        self.max = Some(max);
    }

    pub fn decimals(&mut self, decimals: i64) {
        self.decimals = Some(decimals.clamp(0, 15) as u8);
    }

    pub fn affixes(&mut self, prefix: impl Into<String>, suffix: impl Into<String>) {
        self.prefix = prefix.into();
        self.suffix = suffix.into();
    }
}

/// A numeric field. `changed` runs when the value changes, `committed` on Enter, blur or a step.
pub fn scene_number(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    label: impl Into<String>,
    spec: NumberSpec,
    changed: impl Fn() -> i64 + 'static,
    committed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label) = (id.clone(), key.into(), label.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let committed: Rc<dyn Fn() -> i64> = Rc::new(committed);
    scene.built(move |paint| {
        let number = state::<rune_kit::NumberFieldState>(paint.app, &id);
        let (changed, committed) = (changed.clone(), committed.clone());
        let mut field = rune_kit::NumberField::new(number)
            .label(label.clone())
            .placeholder(label.clone())
            .step(spec.step)
            .stepper(spec.stepper)
            .prefix(spec.prefix.clone())
            .suffix(spec.suffix.clone())
            .disabled(spec.disabled)
            .on_edit::<App>(lens::<rune_kit::NumberFieldState>(&id))
            .on_change_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || changed());
            })
            .on_commit_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || committed());
            });
        if let Some(min) = spec.min {
            field = field.min(min);
        }
        if let Some(max) = spec.max {
            field = field.max(max);
        }
        if let Some(decimals) = spec.decimals {
            field = field.decimals(decimals);
        }
        field.build(&paint.app.kit).key(key.clone())
    })
}

// --- dates and times ---------------------------------------------------------
//
// Jac reads and writes them as text: `YYYY-MM-DD`, `HH:MM:SS` and `YYYY-MM-DDTHH:MM:SS`, with ""
// for none. Text that does not parse is refused.

fn parse_optional<T>(text: &str, parse: impl FnOnce(&str) -> Option<T>) -> Option<Option<T>> {
    if text.is_empty() { Some(None) } else { parse(text).map(Some) }
}

fn parse_bound<T>(text: &str, parse: impl FnOnce(&str) -> Option<T>) -> Option<T> {
    parse_optional(text, parse).unwrap_or_else(|| panic!("not a date or time: {text:?}"))
}

pub fn input_date(value: &str) -> StateId {
    new_state(rune_kit::DateFieldState::new(parse_bound(value, rune_kit::DateValue::parse)))
}

pub fn input_date_text(id: &StateId) -> String {
    read::<rune_kit::DateFieldState, _>(id, |date| date.value().map(|value| value.to_string()).unwrap_or_default())
}

/// Whether the field is part typed: it has no value, yet is not empty.
pub fn input_date_partial(id: &StateId) -> bool {
    read::<rune_kit::DateFieldState, _>(id, |date| date.value().is_none() && date.has_draft())
}

pub fn input_set_date(id: &StateId, value: &str) -> bool {
    let Some(value) = parse_optional(value, rune_kit::DateValue::parse) else { return false };
    with_state::<rune_kit::DateFieldState, _>(id, |date| date.set_value(value)).is_some()
}

/// A segmented date field with a calendar popover. `min` and `max` are dates or "".
pub fn scene_date(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    label: impl Into<String>,
    min: &str,
    max: &str,
    disabled: bool,
    changed: impl Fn() -> i64 + 'static,
    committed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label) = (id.clone(), key.into(), label.into());
    let min = parse_bound(min, rune_kit::DateValue::parse);
    let max = parse_bound(max, rune_kit::DateValue::parse);
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let committed: Rc<dyn Fn() -> i64> = Rc::new(committed);
    scene.built(move |paint| {
        let date = state::<rune_kit::DateFieldState>(paint.app, &id);
        let changed = changed.clone();
        let committed = committed.clone();
        let mut field = rune_kit::DateField::new(date)
            .key(key.clone())
            .label(label.clone())
            .disabled(disabled)
            .on_edit::<App>(lens::<rune_kit::DateFieldState>(&id))
            .on_change_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || changed());
            })
            .on_commit_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || committed());
            });
        if let Some(min) = min {
            field = field.min(min);
        }
        if let Some(max) = max {
            field = field.max(max);
        }
        field.build(&paint.app.kit, &mut paint.layer)
    })
}

pub fn input_time(value: &str) -> StateId {
    new_state(rune_kit::TimeFieldState::new(parse_bound(value, rune_kit::TimeValue::parse)))
}

pub fn input_time_text(id: &StateId) -> String {
    read::<rune_kit::TimeFieldState, _>(id, |time| time.value().map(|value| value.to_string()).unwrap_or_default())
}

/// Whether the field is part typed: no value, yet an hour or minute. Seconds and AM/PM stay
/// filled while the field hides them, so they do not count.
pub fn input_time_partial(id: &StateId) -> bool {
    read::<rune_kit::TimeFieldState, _>(id, |time| {
        time.value().is_none() && (time.hour().is_some() || time.minute().is_some())
    })
}

pub fn input_set_time(id: &StateId, value: &str) -> bool {
    let Some(value) = parse_optional(value, rune_kit::TimeValue::parse) else { return false };
    with_state::<rune_kit::TimeFieldState, _>(id, |time| time.set_value(value)).is_some()
}

/// A segmented time field.
pub fn scene_time(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    label: impl Into<String>,
    hour_12: bool,
    seconds: bool,
    disabled: bool,
    changed: impl Fn() -> i64 + 'static,
    committed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label) = (id.clone(), key.into(), label.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let committed: Rc<dyn Fn() -> i64> = Rc::new(committed);
    scene.built(move |paint| {
        let time = state::<rune_kit::TimeFieldState>(paint.app, &id);
        let changed = changed.clone();
        let committed = committed.clone();
        rune_kit::TimeField::new(time)
            .key(key.clone())
            .label(label.clone())
            .hour_12(hour_12)
            .show_seconds(seconds)
            .disabled(disabled)
            .on_edit::<App>(lens::<rune_kit::TimeFieldState>(&id))
            .on_change_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || changed());
            })
            .on_commit_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || committed());
            })
            .build(&paint.app.kit)
    })
}

pub fn input_date_time(value: &str) -> StateId {
    new_state(rune_kit::DateTimeFieldState::new(parse_bound(value, rune_kit::DateTimeValue::parse)))
}

pub fn input_date_time_text(id: &StateId) -> String {
    read::<rune_kit::DateTimeFieldState, _>(id, |at| at.value().map(|value| value.to_string()).unwrap_or_default())
}

/// Whether the field is part typed, not counting seconds and AM/PM as for a time field.
pub fn input_date_time_partial(id: &StateId) -> bool {
    use rune_kit::{DateTimeSegment, TimeSegment};
    read::<rune_kit::DateTimeFieldState, _>(id, |at| {
        at.value().is_none()
            && (at.year().is_some()
                || at.month().is_some()
                || at.day().is_some()
                || at.draft(DateTimeSegment::Time(TimeSegment::Hour)).is_some()
                || at.draft(DateTimeSegment::Time(TimeSegment::Minute)).is_some())
    })
}

pub fn input_set_date_time(id: &StateId, value: &str) -> bool {
    let Some(value) = parse_optional(value, rune_kit::DateTimeValue::parse) else { return false };
    with_state::<rune_kit::DateTimeFieldState, _>(id, |at| at.set_value(value)).is_some()
}

/// A segmented date and time field with a calendar popover.
pub fn scene_date_time(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    label: impl Into<String>,
    hour_12: bool,
    seconds: bool,
    disabled: bool,
    changed: impl Fn() -> i64 + 'static,
    committed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label) = (id.clone(), key.into(), label.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let committed: Rc<dyn Fn() -> i64> = Rc::new(committed);
    scene.built(move |paint| {
        let at = state::<rune_kit::DateTimeFieldState>(paint.app, &id);
        let changed = changed.clone();
        let committed = committed.clone();
        rune_kit::DateTimeField::new(at)
            .key(key.clone())
            .label(label.clone())
            .hour_12(hour_12)
            .show_seconds(seconds)
            .disabled(disabled)
            .on_edit::<App>(lens::<rune_kit::DateTimeFieldState>(&id))
            .on_change_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || changed());
            })
            .on_commit_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || committed());
            })
            .build_with_picker(&paint.app.kit, &mut paint.layer)
    })
}

fn parse_range(text: &str) -> Option<rune_kit::DateRange> {
    let (start, end) = text.split_once('/')?;
    Some(rune_kit::DateRange::new(rune_kit::DateValue::parse(start)?, rune_kit::DateValue::parse(end)?))
}

/// A calendar's selection: a date, or with `range` a `start/end` pair. An empty calendar opens on
/// January 2026.
pub fn input_picker(selected: &str, range: bool) -> StateId {
    if range {
        new_state(rune_kit::DatePickerState::new_range(parse_bound(selected, parse_range)))
    } else {
        new_state(rune_kit::DatePickerState::new(parse_bound(selected, rune_kit::DateValue::parse)))
    }
}

pub fn input_picker_text(id: &StateId) -> String {
    read::<rune_kit::DatePickerState, _>(id, |picker| {
        if picker.is_range_mode() {
            picker.selected_range().map(|range| format!("{}/{}", range.start, range.end)).unwrap_or_default()
        } else {
            picker.selected().map(|date| date.to_string()).unwrap_or_default()
        }
    })
}

/// A month calendar. `min` and `max` are dates or "".
pub fn scene_date_picker(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    min: &str,
    max: &str,
    disabled: bool,
    changed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key) = (id.clone(), key.into());
    let min = parse_bound(min, rune_kit::DateValue::parse);
    let max = parse_bound(max, rune_kit::DateValue::parse);
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    scene.built(move |paint| {
        let picker = state::<rune_kit::DatePickerState>(paint.app, &id);
        let (single, range) = (changed.clone(), changed.clone());
        let mut calendar = rune_kit::DatePicker::new(picker)
            .key(key.clone())
            .disabled(disabled)
            .on_edit::<App>(lens::<rune_kit::DatePickerState>(&id))
            .on_select_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || single());
            })
            .on_select_range_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || range());
            });
        if let Some(min) = min {
            calendar = calendar.min(min);
        }
        if let Some(max) = max {
            calendar = calendar.max(max);
        }
        calendar.build(&paint.app.kit)
    })
}

// --- find bar ----------------------------------------------------------------

/// A find bar over `query`. `active` is the current match (from 0, -1 for none) of `total`.
/// `step` hears true for the next match and false for the previous one.
pub fn scene_find_bar(
    scene: ComponentScene,
    query: &EditorId,
    key: impl Into<String>,
    active: i64,
    total: i64,
    changed: impl Fn() -> i64 + 'static,
    step: impl Fn(bool) -> i64 + 'static,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (query, key) = (query.clone(), key.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let step: Rc<dyn Fn(bool) -> i64> = Rc::new(step);
    let close: Rc<dyn Fn() -> i64> = Rc::new(close);
    scene.built(move |paint| {
        let edit = paint.app.store.drafts.get(&query.0).expect("text box held by the scene");
        let step = step.clone();
        rune_kit::FindBar::new(edit)
            .key(key.clone())
            .matches((active >= 0).then_some(active as usize), total.max(0) as usize)
            .on_edit::<App>(lend_draft(query.clone()))
            .on_change::<App>(notify(changed.clone()))
            .on_step::<App>(move |app, forward, tx| {
                deliver(app, Some(tx), || step(forward));
            })
            .on_close::<App>(notify(close.clone()))
            .build(&paint.app.kit)
    })
}

// --- number pad --------------------------------------------------------------

struct Pad {
    value: String,
}

pub fn input_pad(initial: impl Into<String>) -> StateId {
    new_state(Pad { value: initial.into() })
}

pub fn input_pad_value(id: &StateId) -> String {
    read::<Pad, _>(id, |pad| pad.value.clone())
}

pub fn input_set_pad(id: &StateId, value: impl Into<String>) {
    with_state::<Pad, _>(id, |pad| pad.value = value.into());
}

/// A keypad typing into its own draft. `max_len` 0 is unbounded; `complete` runs when the draft
/// reaches it. `action` labels a confirm key that runs `submit` ("" for none).
pub fn scene_number_pad(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    max_len: i64,
    decimal: bool,
    action: impl Into<String>,
    disabled: bool,
    changed: impl Fn() -> i64 + 'static,
    complete: impl Fn() -> i64 + 'static,
    submit: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (id, key, action) = (id.clone(), key.into(), action.into());
    let changed: Rc<dyn Fn() -> i64> = Rc::new(changed);
    let complete: Rc<dyn Fn() -> i64> = Rc::new(complete);
    let submit: Rc<dyn Fn() -> i64> = Rc::new(submit);
    scene.built(move |paint| {
        let pad = state::<Pad>(paint.app, &id);
        let value = id.clone();
        let (changed, complete) = (changed.clone(), complete.clone());
        let mut keys = rune_kit::NumberPad::bind::<App>(&pad.value, move |app| &mut state_mut::<Pad>(app, &value).value)
            .key(key.clone())
            .decimal(decimal)
            .leading_zero_on_decimal(true)
            .disabled(disabled)
            .on_change::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || changed());
            })
            .on_complete::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || complete());
            });
        if max_len > 0 {
            keys = keys.max_len(max_len as usize);
        }
        if !action.is_empty() {
            keys = keys.action(None, action.clone()).on_submit::<App>(notify(submit.clone()));
        }
        keys.build(&paint.app.kit)
    })
}

// --- combobox ----------------------------------------------------------------

/// The options of a combobox.
pub struct ComboData {
    options: Vec<rune_kit::ComboboxOption>,
}

impl ComboData {
    pub fn new() -> Self {
        ComboData { options: Vec::new() }
    }

    pub fn add(&mut self, id: &str, label: &str, detail: &str, disabled: bool) {
        self.options.push(rune_kit::ComboboxOption::new(id, label).detail(detail).disabled(disabled));
    }
}

pub fn input_combobox() -> StateId {
    new_state(rune_kit::ComboboxState::default())
}

pub fn input_combobox_query(id: &StateId) -> String {
    read::<rune_kit::ComboboxState, _>(id, |combo| combo.search().text.clone())
}

pub fn input_combobox_open(id: &StateId) -> bool {
    read::<rune_kit::ComboboxState, _>(id, |combo| combo.is_open())
}

/// A searchable choice. `current` is the chosen option's id ("" for none); `choose` hears the
/// id picked and `search` the query as it changes.
pub fn scene_combobox(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    label: impl Into<String>,
    data: ComboData,
    current: impl Into<String>,
    placeholder: impl Into<String>,
    disabled: bool,
    choose: impl Fn(&str) -> i64 + 'static,
    search: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label) = (id.clone(), key.into(), label.into());
    let (current, placeholder) = (current.into(), placeholder.into());
    let choose: Rc<dyn Fn(&str) -> i64> = Rc::new(choose);
    let search: Rc<dyn Fn(&str) -> i64> = Rc::new(search);
    scene.built(move |paint| {
        let combo = state::<rune_kit::ComboboxState>(paint.app, &id);
        let (choose, search) = (choose.clone(), search.clone());
        rune_kit::Combobox::<App>::new(key.clone(), combo, &data.options, lens::<rune_kit::ComboboxState>(&id))
            .label(label.clone())
            .current((!current.is_empty()).then_some(current.as_str()))
            .placeholder(placeholder.clone())
            .disabled(disabled)
            .on_choose(move |app, option, tx| {
                deliver(app, Some(tx), || choose(option));
            })
            .on_search_change(move |app, query, tx| {
                deliver(app, Some(tx), || search(query));
            })
            .build(&paint.app.kit, &mut paint.layer)
    })
}

// --- shortcut recorder -------------------------------------------------------

fn parse_chord(chord: &str) -> Option<rune::Shortcut> {
    parse_bound(chord, |chord| chord.parse().ok())
}

/// Rune's spelling of `chord`, or "" if it is not one.
pub fn input_chord(chord: &str) -> String {
    chord.parse::<rune::Shortcut>().map(|chord| chord.to_string()).unwrap_or_default()
}

/// A recorded chord such as `ctrl+k`, or "" for none.
pub fn input_shortcut(chord: &str) -> StateId {
    new_state(rune_kit::ShortcutRecorderState::new(parse_chord(chord)))
}

pub fn input_shortcut_text(id: &StateId) -> String {
    read::<rune_kit::ShortcutRecorderState, _>(id, |recorder| {
        recorder.shortcut().map(|chord| chord.to_string()).unwrap_or_default()
    })
}

pub fn input_set_shortcut(id: &StateId, chord: &str) {
    let chord = parse_chord(chord);
    with_state::<rune_kit::ShortcutRecorderState, _>(id, |recorder| {
        *recorder = rune_kit::ShortcutRecorderState::new(chord);
    });
}

/// Press it, then a chord, to record. `changed` hears the new chord ("" when cleared); the
/// state holds it once the handler returns.
pub fn scene_shortcut(
    scene: ComponentScene,
    id: &StateId,
    key: impl Into<String>,
    label: impl Into<String>,
    allow_unmodified: bool,
    disabled: bool,
    changed: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let (id, key, label) = (id.clone(), key.into(), label.into());
    let changed: Rc<dyn Fn(&str) -> i64> = Rc::new(changed);
    scene.built(move |paint| {
        let recorder = state::<rune_kit::ShortcutRecorderState>(paint.app, &id);
        let changed = changed.clone();
        let mut field = rune_kit::ShortcutRecorder::<App>::new(
            key.clone(),
            recorder,
            lens::<rune_kit::ShortcutRecorderState>(&id),
        )
        .label(label.clone())
        .disabled(disabled)
        .on_change(move |app, chord: Option<&rune::Shortcut>, tx| {
            let chord = chord.map(|chord| chord.to_string()).unwrap_or_default();
            deliver(app, Some(tx), || changed(&chord));
            Ok(())
        });
        if allow_unmodified {
            field = field.allow_unmodified();
        }
        field.build(&paint.app.kit)
    })
}

// --- table -------------------------------------------------------------------

/// The columns and rows of a table. Cells are given in column order after their row.
pub struct TableData {
    columns: Vec<rune_kit::TableColumn>,
    ids: Vec<String>,
    rows: Vec<(String, Vec<String>)>,
}

impl TableData {
    pub fn new() -> Self {
        TableData { columns: Vec::new(), ids: Vec::new(), rows: Vec::new() }
    }

    /// `width` 0 shares the free width.
    pub fn column(&mut self, id: &str, title: &str, width: f64, sortable: bool, numeric: bool) {
        let mut column = rune_kit::TableColumn::new(id, title);
        if width > 0.0 {
            column = column.width(width as f32);
        }
        if sortable {
            column = column.sortable();
        }
        if numeric {
            column = column.align(rune::Align::End);
        }
        self.columns.push(column);
        self.ids.push(id.to_owned());
    }

    pub fn row(&mut self, id: &str) {
        self.rows.push((id.to_owned(), Vec::with_capacity(self.ids.len())));
    }

    pub fn cell(&mut self, text: &str) {
        self.rows.last_mut().expect("TableData.row before its cells").1.push(text.to_owned());
    }
}

fn cell_of<'a>(ids: &[String], rows: &'a [(String, Vec<String>)], row: usize, column: &str) -> &'a str {
    ids.iter()
        .position(|id| id == column)
        .and_then(|at| rows.get(row)?.1.get(at))
        .map_or("", String::as_str)
}

/// A table's selection, sort and column widths. `key` names its element.
pub fn input_table(key: impl Into<String>, multi: bool) -> StateId {
    new_state(rune_kit::TableState::new().key(key).multi_select(multi))
}

/// The selected row ids, one per line.
pub fn input_table_selected(id: &StateId) -> String {
    read::<rune_kit::TableState, _>(id, |table| {
        let mut rows: Vec<&str> = table.selected().collect();
        rows.sort_unstable();
        rows.join("\n")
    })
}

pub fn input_table_cursor(id: &StateId) -> String {
    read::<rune_kit::TableState, _>(id, |table| table.cursor().unwrap_or_default().to_owned())
}

pub fn input_table_sort_column(id: &StateId) -> String {
    read::<rune_kit::TableState, _>(id, |table| table.sort().map(|(column, _)| column.to_owned()).unwrap_or_default())
}

pub fn input_table_sort_ascending(id: &StateId) -> bool {
    read::<rune_kit::TableState, _>(id, |table| table.sort().is_some_and(|(_, dir)| dir.is_ascending()))
}

pub fn input_table_select(id: &StateId, row: &str) {
    with_state::<rune_kit::TableState, _>(id, |table| table.select(row));
}

pub fn input_table_clear_selection(id: &StateId) {
    with_state::<rune_kit::TableState, _>(id, |table| table.clear_selection());
}

/// A virtualised table. `height` 0 fills the space left. `select` hears the row the cursor moved
/// to, `sort` the column and whether ascending (the app orders its rows), `open` a double-clicked
/// row.
pub fn scene_table(
    scene: ComponentScene,
    id: &StateId,
    data: TableData,
    height: f32,
    zebra: bool,
    select: impl Fn(&str) -> i64 + 'static,
    sort: impl Fn(&str, bool) -> i64 + 'static,
    open: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let id = id.clone();
    let TableData { columns, ids, rows } = data;
    let (ids, rows) = (Rc::new(ids), Rc::new(rows));
    let select: Rc<dyn Fn(&str) -> i64> = Rc::new(select);
    let sort: Rc<dyn Fn(&str, bool) -> i64> = Rc::new(sort);
    let open: Rc<dyn Fn(&str) -> i64> = Rc::new(open);
    scene.built(move |paint| {
        let (get, get_mut) = (id.clone(), id.clone());
        let (len, keys, cells, ids) = (rows.clone(), rows.clone(), rows.clone(), ids.clone());
        let (select, sort, open) = (select.clone(), sort.clone(), open.clone());
        let mut table = rune_kit::Table::<App>::new(
            move |app| state::<rune_kit::TableState>(app, &get),
            move |app| state_mut::<rune_kit::TableState>(app, &get_mut),
            move |_| len.len(),
            move |_, row| keys[row].0.clone().into(),
        )
        .zebra(zebra)
        .cell(move |_, row, column| rune_kit::Cell::text(cell_of(&ids, &cells, row, column)))
        .on_select(move |app, row, tx| {
            deliver(app, Some(tx), || select(row));
        })
        .on_sort(move |app, column, dir, tx| {
            deliver(app, Some(tx), || sort(column, dir.is_ascending()));
        })
        .on_open(move |app, row, tx| {
            deliver(app, Some(tx), || open(row));
        });
        for column in &columns {
            table = table.column(column.clone());
        }
        sized(table.build(paint.app, &paint.app.kit), height)
    })
}

/// A box of `height` points around a view that fills its parent, or one taking the space left.
fn sized(view: El, height: f32) -> El {
    let frame = rune::col().w_full();
    // A virtualised view needs a height: without one it fills the parent, and stays usable where
    // the parent has none to give.
    let frame = if height > 0.0 { frame.h(height) } else { frame.grow(1.0).min_h(160.0) };
    frame.child(view.grow(1.0).min_h(0.0))
}

// --- tree --------------------------------------------------------------------

#[derive(PartialEq)]
struct TreeEntry {
    parent: String,
    id: String,
    label: String,
    branch: bool,
    open: bool,
}

/// The nodes of a tree, parents before their children.
pub struct TreeData {
    entries: Vec<TreeEntry>,
}

impl TreeData {
    pub fn new() -> Self {
        TreeData { entries: Vec::new() }
    }

    /// `parent` "" is the top level. `open` is how a branch starts the first time it appears.
    pub fn add(&mut self, parent: &str, id: &str, label: &str, branch: bool, open: bool) {
        self.entries.push(TreeEntry {
            parent: parent.to_owned(),
            id: id.to_owned(),
            label: label.to_owned(),
            branch,
            open,
        });
    }
}

struct Outline {
    model: rune_kit::TreeModel<String>,
    entries: Vec<TreeEntry>,
    key: String,
    multi: bool,
}

impl Outline {
    fn empty_model(key: &str, multi: bool) -> rune_kit::TreeModel<String> {
        rune_kit::TreeModel::new().key(key).multi_select(multi)
    }

    /// Takes new nodes, keeping which branches are open and what is selected.
    fn sync(&mut self, entries: Vec<TreeEntry>) {
        if self.entries == entries {
            return;
        }
        let mut model = Self::empty_model(&self.key, self.multi);
        for entry in &entries {
            let parent = (!entry.parent.is_empty()).then_some(entry.parent.as_str());
            let added = if entry.branch {
                model.insert_branch(parent, entry.id.clone(), entry.label.clone())
            } else {
                model.insert(parent, entry.id.clone(), entry.label.clone())
            };
            assert!(added, "tree node {:?} repeats or comes before its parent", entry.id);
            let open = if self.model.contains(&entry.id) { self.model.is_expanded(&entry.id) } else { entry.open };
            model.set_expanded(&entry.id, open);
        }
        if let Some(cursor) = self.model.cursor().filter(|id| model.contains(id)) {
            model.select(cursor);
        }
        for id in self.model.selected() {
            if model.contains(id) {
                model.set_selected(id, true);
            }
        }
        self.model = model;
        self.entries = entries;
    }
}

/// A tree's open branches and selection. `key` names its element.
pub fn input_tree(key: impl Into<String>, multi: bool) -> StateId {
    let key = key.into();
    new_state(Outline { model: Outline::empty_model(&key, multi), entries: Vec::new(), key, multi })
}

/// The selected node ids, one per line.
pub fn input_tree_selected(id: &StateId) -> String {
    read::<Outline, _>(id, |tree| tree.model.selected().collect::<Vec<_>>().join("\n"))
}

pub fn input_tree_is_expanded(id: &StateId, node: &str) -> bool {
    read::<Outline, _>(id, |tree| tree.model.is_expanded(node))
}

pub fn input_tree_set_expanded(id: &StateId, node: &str, open: bool) {
    with_state::<Outline, _>(id, |tree| tree.model.set_expanded(node, open));
}

pub fn input_tree_select(id: &StateId, node: &str) {
    with_state::<Outline, _>(id, |tree| tree.model.select(node));
}

pub fn input_tree_unselect(id: &StateId, node: &str) {
    with_state::<Outline, _>(id, |tree| tree.model.set_selected(node, false));
}

/// A virtualised tree. `height` 0 fills the space left. `select` hears the node the cursor moved
/// to, `open` a leaf opened by double-click or Enter, `toggle` a branch and whether it opened.
pub fn scene_tree(
    scene: ComponentScene,
    id: &StateId,
    data: TreeData,
    height: f32,
    select: impl Fn(&str) -> i64 + 'static,
    open: impl Fn(&str) -> i64 + 'static,
    toggle: impl Fn(&str, bool) -> i64 + 'static,
) -> ComponentScene {
    with_state::<Outline, _>(id, |tree| tree.sync(data.entries));
    let id = id.clone();
    let select: Rc<dyn Fn(&str) -> i64> = Rc::new(select);
    let open: Rc<dyn Fn(&str) -> i64> = Rc::new(open);
    let toggle: Rc<dyn Fn(&str, bool) -> i64> = Rc::new(toggle);
    scene.built(move |paint| {
        let (get, get_mut) = (id.clone(), id.clone());
        let (select, open, toggle) = (select.clone(), open.clone(), toggle.clone());
        let tree = rune_kit::Tree::<App, String>::new(
            move |app| &state::<Outline>(app, &get).model,
            move |app| &mut state_mut::<Outline>(app, &get_mut).model,
            String::as_str,
        )
        .on_select(move |app, node, tx| {
            deliver(app, Some(tx), || select(node));
        })
        .on_open(move |app, node, tx| {
            deliver(app, Some(tx), || open(node));
        })
        .on_toggle(move |app, node, expanded, tx| {
            deliver(app, Some(tx), || toggle(node, expanded));
        })
        .build(paint.app, &paint.app.kit);
        sized(tree, height)
    })
}

// --- editable grid -----------------------------------------------------------

/// The columns and rows of an editable grid. Cells are given in column order after their row.
pub struct GridData {
    columns: Vec<rune_kit::GridColumn>,
    ids: Vec<String>,
    rows: Vec<(String, Vec<String>)>,
}

impl GridData {
    pub fn new() -> Self {
        GridData { columns: Vec::new(), ids: Vec::new(), rows: Vec::new() }
    }

    /// `width` 0 shares the free width.
    pub fn column(&mut self, id: &str, title: &str, width: f64, editable: bool, sortable: bool, numeric: bool) {
        let mut column = rune_kit::GridColumn::new(id, title).editable(editable);
        if width > 0.0 {
            column = column.width(width as f32);
        }
        if sortable {
            column = column.sortable();
        }
        if numeric {
            column = column.align(rune::Align::End);
        }
        self.columns.push(column);
        self.ids.push(id.to_owned());
    }

    pub fn row(&mut self, id: &str) {
        self.rows.push((id.to_owned(), Vec::with_capacity(self.ids.len())));
    }

    pub fn cell(&mut self, text: &str) {
        self.rows.last_mut().expect("GridData.row before its cells").1.push(text.to_owned());
    }
}

/// A grid's cursor, selection and cell editor. `key` names its element.
pub fn input_grid(key: impl Into<String>) -> StateId {
    new_state(rune_kit::GridEditState::new().key(key))
}

pub fn input_grid_editing(id: &StateId) -> bool {
    read::<rune_kit::GridEditState, _>(id, |grid| grid.is_editing())
}

/// A grid of cells edited in place. `edit` hears each committed change (row id, column id, new
/// text), including every cell of a paste or clear; the app keeps the values. `sort` hears a
/// column and 1 (ascending), -1 (descending) or 0 (unsorted); `select` the active cell.
pub fn scene_grid(
    scene: ComponentScene,
    id: &StateId,
    data: GridData,
    height: f32,
    edit: impl Fn(&str, &str, &str) -> i64 + 'static,
    sort: impl Fn(&str, i64) -> i64 + 'static,
    select: impl Fn(&str, &str) -> i64 + 'static,
) -> ComponentScene {
    static VERSION: AtomicU64 = AtomicU64::new(0);
    let version = VERSION.fetch_add(1, Ordering::Relaxed);
    let id = id.clone();
    let GridData { columns, ids, rows } = data;
    let (ids, rows) = (Rc::new(ids), Rc::new(rows));
    let edit: Rc<dyn Fn(&str, &str, &str) -> i64> = Rc::new(edit);
    let sort: Rc<dyn Fn(&str, i64) -> i64> = Rc::new(sort);
    let select: Rc<dyn Fn(&str, &str) -> i64> = Rc::new(select);
    scene.built(move |paint| {
        let (get, get_mut) = (id.clone(), id.clone());
        let (len, keys, cells, texts) = (rows.clone(), rows.clone(), rows.clone(), ids.clone());
        let (edit, edit_rows, edit_ids) = (edit.clone(), rows.clone(), ids.clone());
        let (select, select_rows, select_ids) = (select.clone(), rows.clone(), ids.clone());
        let sort = sort.clone();
        let grid = rune_kit::EditableGrid::<App>::new(
            move |app| state::<rune_kit::GridEditState>(app, &get),
            move |app| state_mut::<rune_kit::GridEditState>(app, &get_mut),
            move |_| len.len(),
            move |_, row| keys[row].0.clone().into(),
        )
        .columns(columns.iter().cloned())
        .version(version)
        .cell_text(move |_, row, column| cell_of(&texts, &cells, row, column).to_owned())
        .on_commit_cell(move |app, change, _, tx| {
            let row = &edit_rows[change.coord.row].0;
            let column = &edit_ids[change.coord.col];
            deliver(app, Some(tx), || edit(row, column, &change.value));
        })
        .on_sort(move |app, column, dir, tx| {
            let dir = dir.map_or(0, |dir| if dir.is_ascending() { 1 } else { -1 });
            deliver(app, Some(tx), || sort(column, dir));
        })
        .on_select(move |app, cell, tx| {
            if let (Some(row), Some(column)) = (select_rows.get(cell.row), select_ids.get(cell.col)) {
                deliver(app, Some(tx), || select(&row.0, column));
            }
        })
        .build(paint.app, &paint.app.kit);
        sized(grid, height)
    })
}
