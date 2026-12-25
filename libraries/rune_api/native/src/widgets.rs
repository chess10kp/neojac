//! Value and display widgets from Rune Kit.
//!
//! Each function builds a controlled widget: Jac gives the value, and a handler hears the change.
//! Widgets that edit state of their own (pickers, wheels, tab strips, copy buttons) keep it
//! behind a `StateId` and are placed in the scene, where the view pass can read it.

use std::rc::Rc;
use std::time::Duration;

use rune::{Icon, OwnedIcon, Tx, TxHandler};
use rune_kit::glyphs;
use rune_kit::shell::{TabDragState, TabItem, TabOrientation, TabReorder, TabStrip};
use rune_kit::{
    Badge, BadgeVariant, Button, ButtonVariant, Callout, CalloutVariant, Checkbox, ColorPicker, CopyButton,
    CopyButtonState, DateValue, DateWheel, DateWheelState, Divider, Field, HourCycle, Hsv, IconButton,
    IconButtonVariant, Keybind, KeybindVariant, Link, LinkVariant, Loader, Progress, ProgressCircle,
    RadioGroup, RadioItem, RangeHandle, RangeSlider, RollingText, SegmentedControl, Skeleton, Slider, Spinner,
    Switch, TimeValue, TimeWheel, TimeWheelState, WheelOption, WheelPicker, WheelPickerState,
};

use super::commands::command;
use super::slots::{lens, new_state, state, state_mut, with_state};
use super::*;

/// The choices of a widget: a label each, and a second line or an id where one is used.
#[derive(Clone, Default)]
pub struct WidgetOptions {
    labels: Vec<String>,
    details: Vec<String>,
}

impl WidgetOptions {
    pub fn new() -> Self {
        WidgetOptions::default()
    }

    pub fn option(mut self, label: impl Into<String>, detail: impl Into<String>) -> Self {
        self.labels.push(label.into());
        self.details.push(detail.into());
        self
    }
}

/// A Jac handler of no argument, as a Rune handler that lends Jac the app's state.
fn pressed(f: impl Fn() -> i64 + 'static) -> impl Fn(&mut App, &mut Tx) + Clone + 'static {
    let f = Rc::new(f);
    move |app: &mut App, tx: &mut Tx| {
        deliver(app, Some(tx), || f());
    }
}

fn index(at: i64, count: usize) -> Option<usize> {
    usize::try_from(at).ok().filter(|at| *at < count)
}

// --- icons -----------------------------------------------------------------

fn glyph(name: &str) -> &'static Icon {
    match name {
        "arrow-right" => &glyphs::ARROW_RIGHT,
        "calendar" => &glyphs::CALENDAR,
        "caret-right" => &glyphs::CARET_RIGHT,
        "check" => &glyphs::CHECK,
        "check-small" => &glyphs::CHECK_SMALL,
        "chevron-down" => &glyphs::CHEVRON_DOWN,
        "chevron-left" => &glyphs::CHEVRON_LEFT,
        "chevron-right" => &glyphs::CHEVRON_RIGHT,
        "chevron-up" => &glyphs::CHEVRON_UP,
        "chevrons-left" => &glyphs::CHEVRONS_LEFT,
        "chevrons-right" => &glyphs::CHEVRONS_RIGHT,
        "circle-check" => &glyphs::CIRCLE_CHECK,
        "circle-x" => &glyphs::CIRCLE_X,
        "clock" => &glyphs::CLOCK,
        "close" => &glyphs::CLOSE,
        "copy" => &glyphs::COPY,
        "cursor-text" => &glyphs::CURSOR_TEXT,
        "dash" => &glyphs::DASH,
        "eye" => &glyphs::EYE,
        "eye-off" => &glyphs::EYE_OFF,
        "eyedropper" => &glyphs::EYEDROPPER,
        "file" => &glyphs::FILE,
        "file-code" => &glyphs::FILE_CODE,
        "file-image" => &glyphs::FILE_IMAGE,
        "file-text" => &glyphs::FILE_TEXT,
        "fit" => &glyphs::FIT,
        "folder" => &glyphs::FOLDER,
        "folder-open" => &glyphs::FOLDER_OPEN,
        "info" => &glyphs::INFO,
        "keyboard" => &glyphs::KEYBOARD,
        "lock" => &glyphs::LOCK,
        "mic" => &glyphs::MIC,
        "minus" => &glyphs::MINUS,
        "plus" => &glyphs::PLUS,
        "resize-grip" => &glyphs::RESIZE_GRIP,
        "search" => &glyphs::SEARCH,
        "sparkle" => &glyphs::SPARKLE,
        "star" => &glyphs::STAR,
        "star-filled" => &glyphs::STAR_FILLED,
        "triangle-down" => &glyphs::TRIANGLE_DOWN,
        "triangle-right" => &glyphs::TRIANGLE_RIGHT,
        "warning" => &glyphs::WARNING,
        _ => panic!("no icon named {name:?}"),
    }
}

/// One of Rune's built-in glyphs, by name.
pub fn widget_icon(name: &str, size: f64) -> El {
    rune::el::icon(glyph(name), size as f32)
}

/// An icon drawn from the program's own SVG document, `<svg viewBox="..">..</svg>`.
pub fn widget_svg_icon(name: &str, svg: &str, size: f64) -> El {
    rune::el::icon(OwnedIcon::svg(name, svg), size as f32)
}

// --- display ---------------------------------------------------------------

pub fn widget_badge(kit: &Kit, label: &str, variant: &str, icon: &str) -> El {
    let variant = match variant {
        "accent" => BadgeVariant::Accent,
        "subtle" => BadgeVariant::Subtle,
        "warning" => BadgeVariant::Warning,
        "danger" => BadgeVariant::Danger,
        "success" => BadgeVariant::Success,
        _ => BadgeVariant::Neutral,
    };
    let mut badge = Badge::new(label).variant(variant);
    if !icon.is_empty() {
        badge = badge.icon(glyph(icon));
    }
    badge.build(kit)
}

pub fn widget_divider(kit: &Kit, vertical: bool) -> El {
    if vertical { Divider::vertical() } else { Divider::horizontal() }.build(kit)
}

/// A callout without its content, for the caller to add children and a close handler to.
pub fn widget_callout(variant: &str, title: &str, description: &str) -> Callout {
    let variant = match variant {
        "warning" => CalloutVariant::Warning,
        "danger" => CalloutVariant::Danger,
        "success" => CalloutVariant::Success,
        "neutral" => CalloutVariant::Neutral,
        _ => CalloutVariant::Info,
    };
    Callout::new().variant(variant).title(title).description(description)
}

/// A bar filled to `value`, from 0 to 1; a negative value sweeps without one.
pub fn widget_progress(kit: &Kit, value: f64, label: &str, show_value: bool) -> El {
    let mut bar = Progress::new((value >= 0.0).then_some(value as f32)).label(label);
    if show_value {
        bar = bar.show_value();
    }
    bar.build(kit)
}

pub fn widget_progress_circle(kit: &Kit, value: f64, size: f64, label: &str) -> El {
    ProgressCircle::new(value as f32).size(size as f32).label(label).build(kit)
}

pub fn widget_spinner(kit: &Kit, size: f64) -> El {
    Spinner::new().size(size as f32).build(kit)
}

pub fn widget_loader(kit: &Kit, size: f64) -> El {
    Loader::new().size(size as f32).build(kit)
}

/// A placeholder block, or `lines` of them for text.
pub fn widget_skeleton(kit: &Kit, width: f64, height: f64, circle: bool, lines: i64) -> El {
    let mut skeleton = Skeleton::new().size(width as f32, height as f32);
    if circle {
        skeleton = skeleton.circle(width as f32);
    }
    if lines > 1 {
        skeleton = skeleton.lines(lines as usize);
    }
    skeleton.build(kit)
}

/// Text whose characters roll to the next value when it changes.
pub fn widget_rolling_text(kit: &Kit, key: &str, content: &str) -> El {
    RollingText::new(key, content).build(kit)
}

/// The keys of a shortcut, separated by spaces.
pub fn widget_keybind(kit: &Kit, keys: &str, ghost: bool) -> El {
    let keys: Vec<&str> = keys.split_whitespace().collect();
    let variant = if ghost { KeybindVariant::Ghost } else { KeybindVariant::Neutral };
    Keybind::new(&keys).variant(variant).build(kit)
}

// --- actions ---------------------------------------------------------------

pub fn widget_link(kit: &Kit, label: &str, variant: &str, on_press: impl Fn() -> i64 + 'static) -> El {
    let variant = match variant {
        "neutral" => LinkVariant::Neutral,
        "muted" => LinkVariant::Muted,
        "danger" => LinkVariant::Danger,
        _ => LinkVariant::Accent,
    };
    Link::new(label).variant(variant).on_press(TxHandler::new(pressed(on_press))).build(kit)
}

/// A button showing only a glyph; `label` names it.
pub fn widget_icon_button(
    kit: &Kit,
    icon: &str,
    label: &str,
    disabled: bool,
    on_press: impl Fn() -> i64 + 'static,
) -> El {
    IconButton::new(glyph(icon))
        .variant(IconButtonVariant::Ghost)
        .label(label)
        .help(label)
        .disabled(disabled)
        .on_press(TxHandler::new(pressed(on_press)))
        .build(kit)
}

/// A button that stays down while `on`.
pub fn widget_toggle(kit: &Kit, label: &str, on: bool, disabled: bool, on_toggle: impl Fn() -> i64 + 'static) -> El {
    Button::new(label)
        .variant(ButtonVariant::Ghost)
        .pressed(on)
        .disabled(disabled)
        .on_press(TxHandler::new(pressed(on_toggle)))
        .build(kit)
}

// --- boolean and choice controls -------------------------------------------

pub fn widget_checkbox(
    kit: &Kit,
    checked: bool,
    indeterminate: bool,
    disabled: bool,
    label: &str,
    description: &str,
    on_toggle: impl Fn() -> i64 + 'static,
) -> El {
    let mut checkbox = Checkbox::new(checked)
        .indeterminate(indeterminate)
        .disabled(disabled)
        .label(label)
        .on_toggle_tx(pressed(on_toggle));
    if !description.is_empty() {
        checkbox = checkbox.description(description);
    }
    checkbox.build(kit)
}

pub fn widget_switch(
    kit: &Kit,
    key: &str,
    checked: bool,
    disabled: bool,
    label: &str,
    description: &str,
    on_toggle: impl Fn() -> i64 + 'static,
) -> El {
    let mut switch = Switch::new(checked).key(key).disabled(disabled).label(label).on_toggle_tx(pressed(on_toggle));
    if !description.is_empty() {
        switch = switch.description(description);
    }
    switch.build(kit)
}

/// Radio buttons, item `i` keyed `<key>-<i>`.
pub fn widget_radio_group(
    kit: &Kit,
    key: &str,
    label: &str,
    options: &WidgetOptions,
    selected: i64,
    horizontal: bool,
    on_select: impl Fn(i64) -> i64 + 'static,
) -> El {
    let on_select = Rc::new(on_select);
    let mut group = RadioGroup::new().key(key).label(label);
    if horizontal {
        group = group.horizontal();
    }
    let chosen = index(selected, options.labels.len());
    for (i, (name, detail)) in options.labels.iter().zip(&options.details).enumerate() {
        let on_select = on_select.clone();
        let mut item = RadioItem::new(name.as_str(), chosen == Some(i))
            .key(format!("{key}-{i}"))
            .on_select_tx(move |app: &mut App, tx: &mut Tx| {
                deliver(app, Some(tx), || on_select(i as i64));
            });
        if !detail.is_empty() {
            item = item.description(detail.as_str());
        }
        group = group.item(item);
    }
    group.build(kit)
}

/// A segmented control, segment `i` keyed `<key>-<i>`; `as_tabs` gives it the roles of a tab list.
pub fn widget_segmented(
    kit: &Kit,
    key: &str,
    label: &str,
    options: &WidgetOptions,
    selected: i64,
    as_tabs: bool,
    on_pick: impl Fn(i64) -> i64 + 'static,
) -> El {
    let on_pick = Rc::new(on_pick);
    let mut control = SegmentedControl::new(&options.labels, index(selected, options.labels.len()))
        .key(key)
        .label(label)
        .fit();
    for i in 0..options.labels.len() {
        control = control.segment_key(i, format!("{key}-{i}"));
    }
    if as_tabs {
        control = control.as_tabs();
    }
    control
        .on_pick(move |app: &mut App, i, tx: &mut Tx| {
            deliver(app, Some(tx), || on_pick(i as i64));
        })
        .build(kit)
}

// --- sliders ---------------------------------------------------------------

/// `on_change` hears each value while dragging, with true once it is committed.
pub fn widget_slider(
    kit: &Kit,
    key: &str,
    label: &str,
    value: f64,
    min: f64,
    max: f64,
    step: f64,
    disabled: bool,
    on_change: impl Fn(f64, bool) -> i64 + 'static,
) -> El {
    Slider::new(key, value as f32)
        .range(min as f32..=max as f32)
        .step(step as f32)
        .label(label)
        .disabled(disabled)
        .on_change_tx(move |app: &mut App, value, committed, tx: &mut Tx| {
            deliver(app, Some(tx), || on_change(f64::from(value), committed));
        })
        .build(kit)
}

/// Two handles, keyed `<key>-low` and `<key>-high`; `on_change` hears both ends.
pub fn widget_range_slider(
    kit: &Kit,
    key: &str,
    label: &str,
    low: f64,
    high: f64,
    min: f64,
    max: f64,
    step: f64,
    disabled: bool,
    on_change: impl Fn(f64, f64) -> i64 + 'static,
) -> El {
    RangeSlider::new(key, low as f32, high as f32)
        .range(min as f32..=max as f32)
        .step(step as f32)
        .label(label)
        .disabled(disabled)
        .on_change_tx(move |app: &mut App, handle, value, _committed, tx: &mut Tx| {
            let value = f64::from(value);
            let (low, high) = match handle {
                RangeHandle::Low => (value, high),
                RangeHandle::High => (low, value),
            };
            deliver(app, Some(tx), || on_change(low, high));
        })
        .build(kit)
}

// --- forms -----------------------------------------------------------------

/// A labelled field around the control placed in `control`, with help and error text.
pub fn widget_field(
    scene: ComponentScene,
    control: ComponentScene,
    label: &str,
    prefix: &str,
    suffix: &str,
    error: &str,
    info: bool,
) -> ComponentScene {
    let [label, prefix, suffix, error] = [label, prefix, suffix, error].map(str::to_owned);
    scene.built(move |paint| {
        let inner = control.render(paint);
        let mut field = Field::new().label(label.as_str()).control(inner);
        if info {
            field = field.info();
        }
        if !prefix.is_empty() {
            field = field.prefix(prefix.as_str());
        }
        if !suffix.is_empty() {
            field = field.suffix(suffix.as_str());
        }
        if !error.is_empty() {
            field = field.error(error.as_str());
        }
        field.build(&paint.app.kit)
    })
}

// --- colour ----------------------------------------------------------------

struct ColorState {
    hsv: Hsv,
    hex: rune::TextEdit,
}

/// The state of a colour picker, starting at a `#rrggbb` code.
pub fn widget_color_state(hex: &str) -> StateId {
    let hsv = Hsv::from_hex(hex).unwrap_or_default();
    new_state(ColorState { hsv, hex: rune::TextEdit::new(hsv.hex()) })
}

/// The colour as `#rrggbb`.
pub fn widget_color_hex(id: &StateId) -> String {
    with_state::<ColorState, _>(id, |color| color.hsv.hex()).unwrap_or_default()
}

/// Sets the colour; false if `hex` is not a colour code.
pub fn widget_color_set(id: &StateId, hex: &str) -> bool {
    let Some(hsv) = Hsv::from_hex(hex) else { return false };
    with_state::<ColorState, _>(id, |color| {
        color.hsv = hsv;
        ColorPicker::sync_hex(&mut color.hex, hsv);
    })
    .is_some()
}

/// A colour picker with a hex field; swatch `i` is keyed `swatch<i>`. `swatches` are hex codes.
pub fn widget_color_picker(
    scene: ComponentScene,
    key: &str,
    label: &str,
    color: &StateId,
    swatches: &WidgetOptions,
    on_change: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, label, id) = (key.to_owned(), label.to_owned(), color.clone());
    let swatches: Vec<Hsv> = swatches.labels.iter().filter_map(|hex| Hsv::from_hex(hex)).collect();
    let on_change = Rc::new(on_change);
    scene.built(move |paint| {
        let color = state::<ColorState>(paint.app, &id);
        let (changed, on_change, hex) = (id.clone(), on_change.clone(), id.clone());
        ColorPicker::new(color.hsv)
            .label(label.as_str())
            .swatches(swatches.iter().copied())
            .hex_field(&color.hex, move |app: &mut App| &mut state_mut::<ColorState>(app, &hex).hex)
            .on_change(move |app: &mut App, hsv, tx: &mut Tx| {
                state_mut::<ColorState>(app, &changed).hsv = hsv;
                deliver(app, Some(tx), || on_change());
            })
            .build(&paint.app.kit)
            .key(key.as_str())
    })
}

// --- copy ------------------------------------------------------------------

/// The state of a copy button: whether it is showing that it copied.
pub fn widget_copy_state() -> StateId {
    new_state(CopyButtonState::new())
}

/// Puts the button back once its confirmation is over. A command runs on every poll, so it asks
/// again until then, waking the window for the deadline.
fn expire_copy(id: StateId) {
    command(move |app, tx| {
        let now = tx.clock();
        let copy = state_mut::<CopyButtonState>(app, &id);
        if !copy.is_copied() || copy.poll(now) {
            return;
        }
        if let Some((_, due)) = copy.due() {
            tx.wake_after(Duration::from_secs_f64((due - now).max(0.0)));
            expire_copy(id);
        }
    });
}

/// A button that puts `value` on the clipboard and says so for `seconds`.
pub fn widget_copy_button(
    scene: ComponentScene,
    key: &str,
    value: &str,
    label: &str,
    show_label: bool,
    seconds: f64,
    copy: &StateId,
    on_copy: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, value, label, id) = (key.to_owned(), value.to_owned(), label.to_owned(), copy.clone());
    let on_copy = Rc::new(on_copy);
    scene.built(move |paint| {
        let (on_copy, expired) = (on_copy.clone(), id.clone());
        let mut button = CopyButton::new(value.as_str())
            .show_label(show_label)
            .duration(seconds)
            .bind(state::<CopyButtonState>(paint.app, &id), lens::<CopyButtonState>(&id))
            .on_copy(move |app: &mut App, tx: &mut Tx| {
                expire_copy(expired.clone());
                deliver(app, Some(tx), || on_copy());
            });
        if !label.is_empty() {
            button = button.label(label.as_str());
        }
        button.build(&paint.app.kit).key(key.as_str())
    })
}

// --- wheels ----------------------------------------------------------------

/// The scroll state of a wheel picker, starting at option `selected`.
pub fn widget_wheel_state(selected: i64) -> StateId {
    new_state(WheelPickerState::at(selected.max(0) as usize))
}

/// A scrolling wheel of choices, row `i` keyed `<key>-row-<i>`.
pub fn widget_wheel(
    scene: ComponentScene,
    key: &str,
    label: &str,
    wheel: &StateId,
    options: &WidgetOptions,
    selected: i64,
    width: f64,
    on_change: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let (key, label, id) = (key.to_owned(), label.to_owned(), wheel.clone());
    let items: Rc<[WheelOption<i64>]> =
        options.labels.iter().enumerate().map(|(i, name)| WheelOption::new(i as i64, name.as_str())).collect();
    let on_change = Rc::new(on_change);
    scene.built(move |paint| {
        let on_change = on_change.clone();
        WheelPicker::shared(state::<WheelPickerState>(paint.app, &id), items.clone())
            .key(key.as_str())
            .label(label.as_str())
            .value(Some(selected))
            .width(width as f32)
            .momentum_poll(false)
            .on_edit(lens::<WheelPickerState>(&id))
            .on_change(move |app: &mut App, at| {
                deliver(app, None, || on_change(at));
            })
            .build(&paint.app.kit)
    })
}

/// The state of a date wheel; an impossible date starts at 2000-01-01.
pub fn widget_date_state(year: i64, month: i64, day: i64) -> StateId {
    let date = DateValue::new(year as i32, month as u8, day as u8).or(DateValue::new(2000, 1, 1));
    new_state(date.map(DateWheelState::new).unwrap_or_default())
}

/// The date as `YYYY-MM-DD`.
pub fn widget_date_text(id: &StateId) -> String {
    with_state::<DateWheelState, _>(id, |date| date.value().to_string()).unwrap_or_default()
}

/// Year, month and day wheels, keyed `<key>-year`, `<key>-month` and `<key>-day`.
pub fn widget_date_wheel(
    scene: ComponentScene,
    key: &str,
    date: &StateId,
    on_change: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, id) = (key.to_owned(), date.clone());
    let on_change = Rc::new(on_change);
    scene.built(move |paint| {
        let on_change = on_change.clone();
        DateWheel::new(state::<DateWheelState>(paint.app, &id))
            .key(key.as_str())
            .momentum_poll(false)
            .on_edit(lens::<DateWheelState>(&id))
            .on_change(move |app: &mut App, _| {
                deliver(app, None, || on_change());
            })
            .build(&paint.app.kit)
    })
}

/// The state of a time wheel, on a 24-hour clock.
pub fn widget_time_state(hour: i64, minute: i64) -> StateId {
    let time = TimeValue::hm(hour as u8, minute as u8).unwrap_or(TimeValue::MIDNIGHT);
    new_state(TimeWheelState::new(time))
}

/// The time as `HH:MM`.
pub fn widget_time_text(id: &StateId) -> String {
    with_state::<TimeWheelState, _>(id, |time| time.value().format_24(false)).unwrap_or_default()
}

/// Hour and minute wheels, keyed `<key>-hour` and `<key>-minute`, with `<key>-period` on a
/// 12-hour clock.
pub fn widget_time_wheel(
    scene: ComponentScene,
    key: &str,
    time: &StateId,
    minute_step: i64,
    twelve_hour: bool,
    on_change: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, id) = (key.to_owned(), time.clone());
    let cycle = if twelve_hour { HourCycle::H12 } else { HourCycle::H24 };
    let step = minute_step.clamp(1, 60) as u8;
    let on_change = Rc::new(on_change);
    scene.built(move |paint| {
        let on_change = on_change.clone();
        TimeWheel::new(state::<TimeWheelState>(paint.app, &id))
            .key(key.as_str())
            .hour_cycle(cycle)
            .minute_step(step)
            .momentum_poll(false)
            .on_edit(lens::<TimeWheelState>(&id))
            .on_change(move |app: &mut App, _| {
                deliver(app, None, || on_change());
            })
            .build(&paint.app.kit)
    })
}

// --- tab strip -------------------------------------------------------------

/// The gestures of a tab strip.
pub fn widget_tabs_state() -> StateId {
    new_state(TabDragState::new())
}

/// Document tabs that select, close and drag to reorder; tab `id` is keyed `t-<id>`. Each
/// option is a title with its id.
pub fn widget_tab_strip(
    scene: ComponentScene,
    key: &str,
    tabs: &WidgetOptions,
    active: &str,
    drag: &StateId,
    on_select: impl Fn(&str) -> i64 + 'static,
    on_close: impl Fn(&str) -> i64 + 'static,
    on_reorder: impl Fn(i64, i64) -> i64 + 'static,
) -> ComponentScene {
    let (key, active, tabs, id) = (key.to_owned(), active.to_owned(), tabs.clone(), drag.clone());
    let (on_select, on_close, on_reorder) = (Rc::new(on_select), Rc::new(on_close), Rc::new(on_reorder));
    scene.built(move |paint| {
        let (on_select, on_close, on_reorder) = (on_select.clone(), on_close.clone(), on_reorder.clone());
        let items = tabs.details.iter().zip(&tabs.labels).map(|(id, title)| TabItem::new(id.as_str(), title.as_str()));
        TabStrip::new(key.as_str(), TabOrientation::Horizontal)
            .tabs(items)
            .active(Some(active.as_str()))
            .drag_state(state::<TabDragState>(paint.app, &id), lens::<TabDragState>(&id))
            .on_select(move |app: &mut App, tab: &str, tx: &mut Tx| {
                deliver(app, Some(tx), || on_select(tab));
            })
            .on_close(move |app: &mut App, tab: &str, tx: &mut Tx| {
                deliver(app, Some(tx), || on_close(tab));
            })
            .on_reorder(move |app: &mut App, moved: TabReorder, tx: &mut Tx| {
                deliver(app, Some(tx), || on_reorder(moved.from as i64, moved.to as i64));
            })
            .build_layered(&paint.app.kit, &mut paint.layer)
    })
}
