//! Menus, popovers, dialogs, selects, drawers and sheets.
//!
//! Each is placed in a scene and built at every view pass, its surface drawn in the window's
//! overlay layer. Jac holds what is open; a handler asks Jac to change it. Picks report the
//! number Jac gave the entry.

use std::cell::RefCell;
use std::collections::HashMap;
use std::rc::Rc;
use std::time::Duration;

use rune_kit::{
    context_menu, Button, ButtonVariant, Dialog, Drawer, DrawerState, HoverCard, Menu, MenuEntry, MenuItem, Menubar, MenubarMenu,
    Placement, Popover, PopupItem, PopupList, Select, SelectAppearance, SelectOption, Sheet,
    SheetDesktopPresentation, SheetState, Toast, ToastRegion, Tooltip,
};

use super::*;
use crate::slots::{new_state, state, state_mut};

type Act = Rc<dyn Fn() -> i64>;
type Pick = Rc<dyn Fn(i64) -> i64>;

fn placement(name: &str) -> Placement {
    match name {
        "top" => Placement::Top,
        "top-start" => Placement::TopStart,
        "top-end" => Placement::TopEnd,
        "bottom" => Placement::Bottom,
        "bottom-end" => Placement::BottomEnd,
        "left" => Placement::Left,
        "left-start" => Placement::LeftStart,
        "right" => Placement::Right,
        "right-start" => Placement::RightStart,
        _ => Placement::BottomStart,
    }
}

/// What a panel with no trigger leaves where it was placed.
fn nowhere() -> El {
    rune::el().absolute(0.0, 0.0).size(0.0, 0.0)
}

/// Renders an overlay's content, keeping the overlays opened from it apart so they are drawn
/// above it.
fn content(paint: &mut ScenePass, scene: &ComponentScene) -> (El, Vec<El>) {
    let outer = std::mem::take(&mut paint.layer);
    let element = scene.render(paint);
    (element, std::mem::replace(&mut paint.layer, outer))
}

// --- menus ----------------------------------------------------------------

#[derive(Clone)]
struct Item {
    at: i64,
    key: String,
    label: String,
    shortcut: String,
    description: String,
    disabled: bool,
    danger: bool,
    /// `Some((on, radio))` for a checkbox or radio item.
    mark: Option<(bool, bool)>,
    submenu: Option<OverlayEntries>,
}

#[derive(Clone)]
enum Entry {
    Item(Item),
    Separator,
    Heading(String),
}

/// The rows of a menu. The setters after `item` change the item added last.
#[derive(Clone, Default)]
pub struct OverlayEntries {
    rows: Vec<Entry>,
}

impl OverlayEntries {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn item(mut self, at: i64, key: impl Into<String>, label: impl Into<String>) -> Self {
        self.rows.push(Entry::Item(Item {
            at,
            key: key.into(),
            label: label.into(),
            shortcut: String::new(),
            description: String::new(),
            disabled: false,
            danger: false,
            mark: None,
            submenu: None,
        }));
        self
    }

    fn last(mut self, change: impl FnOnce(&mut Item)) -> Self {
        if let Some(Entry::Item(item)) = self.rows.last_mut() {
            change(item);
        }
        self
    }

    pub fn shortcut(self, shortcut: impl Into<String>) -> Self {
        let shortcut = shortcut.into();
        self.last(|item| item.shortcut = shortcut)
    }

    pub fn description(self, description: impl Into<String>) -> Self {
        let description = description.into();
        self.last(|item| item.description = description)
    }

    pub fn disabled(self) -> Self {
        self.last(|item| item.disabled = true)
    }

    pub fn danger(self) -> Self {
        self.last(|item| item.danger = true)
    }

    pub fn checkbox(self, on: bool) -> Self {
        self.last(|item| item.mark = Some((on, false)))
    }

    pub fn radio(self, on: bool) -> Self {
        self.last(|item| item.mark = Some((on, true)))
    }

    pub fn submenu(self, entries: OverlayEntries) -> Self {
        self.last(|item| item.submenu = Some(entries))
    }

    pub fn separator(mut self) -> Self {
        self.rows.push(Entry::Separator);
        self
    }

    pub fn heading(mut self, label: impl Into<String>) -> Self {
        self.rows.push(Entry::Heading(label.into()));
        self
    }
}

/// The open submenus of one menu or menu bar, by their items' numbers.
#[derive(Default)]
struct Submenus(Vec<i64>);

/// Makes the record of which submenus are open, which a menu keeps between renders.
pub fn overlay_submenus() -> StateId {
    new_state(Submenus::default())
}

/// What a menu's items need to report.
struct Picks<'a> {
    subs: &'a StateId,
    open: &'a [i64],
    pick: &'a Pick,
    /// Run after a plain item is picked.
    close: &'a Act,
}

impl Picks<'_> {
    fn item(&self, item: &Item) -> MenuItem {
        let mut out = MenuItem::new(item.label.clone()).key(item.key.clone()).danger(item.danger).aria_disabled(item.disabled);
        if !item.shortcut.is_empty() {
            out = out.shortcut(item.shortcut.clone());
        }
        if !item.description.is_empty() {
            out = out.description(item.description.clone());
        }
        if let Some((on, radio)) = item.mark {
            out = if radio { out.radio(on) } else { out.checked(on) };
        }
        let at = item.at;
        if let Some(entries) = &item.submenu {
            let subs = self.subs.clone();
            return out
                .submenu(self.entries(entries), self.open.contains(&at))
                .on_submenu::<App>(move |app, open| {
                    let subs = &mut state_mut::<Submenus>(app, &subs).0;
                    subs.retain(|sub| *sub != at);
                    if open {
                        subs.push(at);
                    }
                });
        }
        let pick = self.pick.clone();
        let close = item.mark.is_none().then(|| self.close.clone());
        out.on_select_tx::<App>(move |app, tx| {
            deliver(app, Some(tx), || pick(at));
            if let Some(close) = &close {
                deliver(app, Some(tx), || close());
            }
        })
    }

    fn entries(&self, entries: &OverlayEntries) -> Vec<MenuEntry> {
        entries
            .rows
            .iter()
            .map(|row| match row {
                Entry::Item(item) => MenuEntry::item(self.item(item)),
                Entry::Separator => MenuEntry::Separator,
                Entry::Heading(label) => MenuEntry::Label(label.clone()),
            })
            .collect()
    }

    fn fill(&self, mut menu: Menu, entries: &OverlayEntries) -> Menu {
        for row in &entries.rows {
            menu = match row {
                Entry::Item(item) => menu.item(self.item(item)),
                Entry::Separator => menu.separator(),
                Entry::Heading(label) => menu.group_label(label.clone()),
            };
        }
        menu
    }
}

/// A dropdown menu under `trigger`.
pub fn overlay_menu(
    scene: ComponentScene,
    subs: &StateId,
    key: impl Into<String>,
    trigger: El,
    entries: OverlayEntries,
    open: bool,
    side: impl Into<String>,
    pick: impl Fn(i64) -> i64 + 'static,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, subs, side) = (key.into(), subs.clone(), placement(&side.into()));
    let pick: Pick = Rc::new(pick);
    let close: Act = Rc::new(close);
    scene.built(move |paint| {
        let picks = Picks { subs: &subs, open: &state::<Submenus>(paint.app, &subs).0, pick: &pick, close: &close };
        let menu = Menu::new(key.clone()).trigger(trigger.clone()).open(open).placement(side).on_close_tx(jac_handler(&close));
        picks.fill(menu, &entries).build(&paint.app.kit, &mut paint.layer)
    })
}

/// Where the last secondary press on a context menu's area was.
#[derive(Default)]
struct PressedAt(Option<PointerPress>);

/// Makes the record of where a context menu was asked for, which it keeps between renders.
pub fn overlay_press_point() -> StateId {
    new_state(PressedAt::default())
}

/// A menu at the point of a secondary press on `area`, which calls `opened`.
pub fn overlay_context_menu(
    scene: ComponentScene,
    point: &StateId,
    subs: &StateId,
    key: impl Into<String>,
    area: ComponentScene,
    entries: OverlayEntries,
    open: bool,
    opened: impl Fn() -> i64 + 'static,
    pick: impl Fn(i64) -> i64 + 'static,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, point, subs) = (key.into(), point.clone(), subs.clone());
    let pick: Pick = Rc::new(pick);
    let close: Act = Rc::new(close);
    let opened: Act = Rc::new(opened);
    let at = point.clone();
    scene.built(move |paint| {
        let at = at.clone();
        let opened = opened.clone();
        let area = rune::el().child(area.render(paint)).on_secondary_press::<App>(move |app, press, tx| {
            state_mut::<PressedAt>(app, &at).0 = Some(press);
            deliver(app, Some(tx), || opened());
        });
        let picks = Picks { subs: &subs, open: &state::<Submenus>(paint.app, &subs).0, pick: &pick, close: &close };
        let pressed = state::<PressedAt>(paint.app, &point).0;
        let menu = context_menu(key.clone(), area, pressed).open(open).on_close_tx(jac_handler(&close));
        picks.fill(menu, &entries).build(&paint.app.kit, &mut paint.layer)
    })
}

/// The menus of a menu bar, in order.
#[derive(Clone, Default)]
pub struct OverlayBar {
    menus: Vec<(String, String, OverlayEntries)>,
}

impl OverlayBar {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn menu(mut self, key: impl Into<String>, label: impl Into<String>, entries: OverlayEntries) -> Self {
        self.menus.push((key.into(), label.into(), entries));
        self
    }
}

/// A menu bar in the window. `open` is the open menu's position, or -1; `changed` asks for
/// another.
pub fn overlay_menubar(
    scene: ComponentScene,
    subs: &StateId,
    key: impl Into<String>,
    bar: OverlayBar,
    open: i64,
    changed: impl Fn(i64) -> i64 + 'static,
    pick: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let (key, subs) = (key.into(), subs.clone());
    let changed: Pick = Rc::new(changed);
    let pick: Pick = Rc::new(pick);
    let dismissed = changed.clone();
    let close: Act = Rc::new(move || dismissed(-1));
    let keys: Rc<[String]> = bar.menus.iter().map(|(key, ..)| key.clone()).collect();
    scene.built(move |paint| {
        let picks = Picks { subs: &subs, open: &state::<Submenus>(paint.app, &subs).0, pick: &pick, close: &close };
        let mut out = Menubar::new(key.clone());
        for (menu_key, label, entries) in &bar.menus {
            let menu = picks.fill(Menu::new(menu_key.clone()), entries);
            out = out.menu(MenubarMenu::new(label.clone(), menu));
        }
        let current = usize::try_from(open).ok().and_then(|at| keys.get(at)).map(String::as_str);
        let (changed, keys) = (changed.clone(), keys.clone());
        out.open(current)
            .on_open_change_tx::<App>(move |app, next, tx| {
                let at = next.and_then(|next| keys.iter().position(|key| key == next));
                deliver(app, Some(tx), || changed(at.map_or(-1, |at| at as i64)));
            })
            .build(&paint.app.kit, &mut paint.layer)
    })
}

// --- popovers, tooltips and hover cards -----------------------------------

/// A panel anchored to `trigger`. A `width` of 0 keeps the kit's.
pub fn overlay_popover(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    trigger: El,
    body: ComponentScene,
    open: bool,
    side: impl Into<String>,
    width: f32,
    arrow: bool,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, title, side) = (key.into(), title.into(), placement(&side.into()));
    let close: Act = Rc::new(close);
    scene.built(move |paint| {
        let mut popover = Popover::new(key.clone())
            .trigger(trigger.clone())
            .open(open)
            .placement(side)
            .arrow(arrow)
            .close_on_escape(true)
            .on_close_tx(jac_handler(&close));
        if !title.is_empty() {
            popover = popover.title(title.clone());
        }
        if width > 0.0 {
            popover = popover.width(width);
        }
        let mut nested = Vec::new();
        if open {
            let (inner, above) = content(paint, &body);
            popover = popover.child(inner);
            nested = above;
        }
        let out = popover.build(&paint.app.kit, &mut paint.layer);
        paint.layer.append(&mut nested);
        out
    })
}

/// A label shown beside `trigger` while open. `hover` reports the pointer entering and leaving
/// the trigger.
pub fn overlay_tooltip(
    scene: ComponentScene,
    key: impl Into<String>,
    text: impl Into<String>,
    trigger: El,
    open: bool,
    side: impl Into<String>,
    hover: impl Fn(bool) -> i64 + 'static,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, text, side) = (key.into(), text.into(), placement(&side.into()));
    let close: Act = Rc::new(close);
    let trigger = trigger.on_hover_change::<App>(move |app, inside, tx| {
        deliver(app, Some(tx), || hover(inside));
    });
    scene.built(move |paint| {
        let kit = &paint.app.kit;
        Tooltip::new(key.clone())
            .trigger(trigger.clone())
            .text(kit, text.clone())
            .open(open)
            .placement(side)
            .on_escape(jac_handler(&close))
            .build(kit, &mut paint.layer)
    })
}

/// How long the pointer may be off both a hover card and its trigger before the card closes:
/// enough to cross the gap between them (Rune's hover card preset).
const HOVER_CARD_CLOSE: f64 = 0.2;

thread_local! {
    /// The pending close of each hover card the pointer left, by the card's key.
    static LEAVING: RefCell<HashMap<String, i64>> = RefCell::new(HashMap::new());
}

/// Entering a hover card or its trigger opens at once; leaving closes after a delay, unless the
/// pointer comes back first.
fn hover_card_pointer(
    app: &mut App,
    tx: &mut Tx,
    key: &str,
    inside: bool,
    hover: &Rc<dyn Fn(bool) -> i64>,
    leave: &Rc<dyn Fn() -> i64>,
) {
    if let Some(timer) = LEAVING.with(|leaving| leaving.borrow_mut().remove(key)) {
        shell_timer_cancel(timer);
    }
    if inside {
        deliver(app, Some(tx), || hover(true));
        return;
    }
    let leave = leave.clone();
    let timer = shell_timer(HOVER_CARD_CLOSE, false, move || leave());
    LEAVING.with(|leaving| leaving.borrow_mut().insert(key.to_string(), timer));
    // The next poll starts the timer.
    tx.wake_after(Duration::ZERO);
}

/// A card of content beside `trigger`. `hover` hears the pointer reach the trigger or the card,
/// and `leave` that it has left both; `leave` must answer for whichever view is then on screen.
#[allow(clippy::too_many_arguments)]
pub fn overlay_hover_card(
    scene: ComponentScene,
    key: impl Into<String>,
    trigger: El,
    body: ComponentScene,
    open: bool,
    side: impl Into<String>,
    width: f32,
    hover: impl Fn(bool) -> i64 + 'static,
    leave: impl Fn() -> i64 + 'static,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, side): (String, _) = (key.into(), placement(&side.into()));
    let hover: Rc<dyn Fn(bool) -> i64> = Rc::new(hover);
    let leave: Rc<dyn Fn() -> i64> = Rc::new(leave);
    let close: Act = Rc::new(close);
    // The kit hears the pointer on the card alone, so the trigger reports its own.
    let trigger = {
        let (key, hover, leave) = (key.clone(), hover.clone(), leave.clone());
        trigger.on_hover_change::<App>(move |app, inside, tx| {
            hover_card_pointer(app, tx, &key, inside, &hover, &leave);
        })
    };
    scene.built(move |paint| {
        let (card_key, hover, leave) = (key.clone(), hover.clone(), leave.clone());
        let mut card = HoverCard::new(key.clone())
            .trigger(trigger.clone())
            .open(open)
            .placement(side)
            .on_hover_tx::<App>(move |app, inside, tx| {
                hover_card_pointer(app, tx, &card_key, inside, &hover, &leave);
            })
            .on_escape(jac_handler(&close));
        if width > 0.0 {
            card = card.width(width);
        }
        let mut nested = Vec::new();
        if open {
            let (inner, above) = content(paint, &body);
            card = card.child(inner);
            nested = above;
        }
        // The kit's anchor is as wide as its parent; the row keeps it to its trigger's width.
        let out = rune::row().child(card.build(&paint.app.kit, &mut paint.layer));
        paint.layer.append(&mut nested);
        out
    })
}

// --- dialogs ----------------------------------------------------------------

/// What a dialog or alert dialog shows around its content.
#[derive(Clone)]
pub struct OverlayDialog {
    key: String,
    title: String,
    description: String,
    alert: bool,
    width: f32,
    click_outside: bool,
}

impl OverlayDialog {
    pub fn new(key: impl Into<String>, title: impl Into<String>) -> Self {
        OverlayDialog {
            key: key.into(),
            title: title.into(),
            description: String::new(),
            alert: false,
            width: 0.0,
            click_outside: true,
        }
    }

    /// An alert dialog: announced at once, and not closed by a press outside it.
    pub fn alert(mut self) -> Self {
        self.alert = true;
        self.click_outside = false;
        self
    }

    pub fn description(mut self, description: impl Into<String>) -> Self {
        self.description = description.into();
        self
    }

    pub fn width(mut self, width: f32) -> Self {
        self.width = width;
        self
    }

    pub fn keep_open_outside(mut self) -> Self {
        self.click_outside = false;
        self
    }
}

/// A modal dialog. `close` answers its close button, Escape and a press outside.
pub fn overlay_dialog(
    scene: ComponentScene,
    spec: OverlayDialog,
    body: ComponentScene,
    footer: ComponentScene,
    open: bool,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let close: Act = Rc::new(close);
    scene.built(move |paint| {
        if !open {
            return nowhere();
        }
        let (key, title) = (spec.key.clone(), spec.title.clone());
        let dialog = if spec.alert { Dialog::alert(key, title) } else { Dialog::new(key, title) };
        let mut dialog = dialog.open(true).fit().click_outside(spec.click_outside).on_close_tx(jac_handler(&close));
        if !spec.description.is_empty() {
            dialog = dialog.description(spec.description.clone());
        }
        if spec.width > 0.0 {
            dialog = dialog.width(spec.width);
        }
        let (inner, mut nested) = content(paint, &body);
        let (buttons, above) = content(paint, &footer);
        nested.extend(above);
        dialog.child(inner).footer(buttons).build(&paint.app.kit, &mut paint.layer);
        paint.layer.append(&mut nested);
        nowhere()
    })
}

// --- selects and popup lists -----------------------------------------------

/// The options of a select or the rows of a popup list.
#[derive(Clone, Default)]
pub struct OverlayChoices {
    rows: Vec<Choice>,
}

#[derive(Clone)]
struct Choice {
    key: String,
    label: String,
    detail: String,
    group: String,
    disabled: bool,
}

impl OverlayChoices {
    pub fn new() -> Self {
        Self::default()
    }

    /// Adds a choice; a `group` starts or continues a headed section.
    pub fn choice(
        mut self,
        key: impl Into<String>,
        label: impl Into<String>,
        detail: impl Into<String>,
        group: impl Into<String>,
        disabled: bool,
    ) -> Self {
        self.rows.push(Choice {
            key: key.into(),
            label: label.into(),
            detail: detail.into(),
            group: group.into(),
            disabled,
        });
        self
    }

    fn options(&self) -> Vec<SelectOption> {
        self.rows
            .iter()
            .map(|row| {
                SelectOption::new(row.key.clone(), row.label.clone())
                    .detail(row.detail.clone())
                    .group(row.group.clone())
                    .disabled(row.disabled)
            })
            .collect()
    }

    /// Rows with a header where the group changes.
    fn items(&self) -> Vec<PopupItem> {
        let mut out = Vec::with_capacity(self.rows.len());
        let mut group = "";
        for row in &self.rows {
            if row.group != group {
                group = &row.group;
                if !group.is_empty() {
                    out.push(PopupItem::section_header(format!("group-{group}"), group));
                }
            }
            let mut item = PopupItem::new(row.key.clone(), row.label.clone()).disabled(row.disabled);
            if !row.detail.is_empty() {
                item = item.description(row.detail.clone());
            }
            out.push(item);
        }
        out
    }
}

/// A field showing the chosen option, with the list under it while open. `chosen` is a
/// position, or -1 for none.
pub fn overlay_select(
    scene: ComponentScene,
    key: impl Into<String>,
    label: impl Into<String>,
    placeholder: impl Into<String>,
    choices: OverlayChoices,
    chosen: i64,
    open: bool,
    width: f32,
    toggle: impl Fn() -> i64 + 'static,
    close: impl Fn() -> i64 + 'static,
    choose: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let (key, label, placeholder) = (key.into(), label.into(), placeholder.into());
    let toggle: Act = Rc::new(toggle);
    let close: Act = Rc::new(close);
    let choose: Pick = Rc::new(choose);
    let options = choices.options();
    let ids: Rc<[String]> = choices.rows.into_iter().map(|row| row.key).collect();
    scene.built(move |paint| {
        let current = usize::try_from(chosen).ok().and_then(|at| ids.get(at)).map(String::as_str);
        let (choose, ids_then) = (choose.clone(), ids.clone());
        let mut select = Select::options(key.clone(), &options)
            .current(current)
            .label(label.clone())
            .placeholder(placeholder.clone())
            .appearance(SelectAppearance::Field)
            .open(open)
            .on_toggle_tx(jac_handler(&toggle))
            .on_close_tx(jac_handler(&close))
            .on_choose::<App>(move |app, id, tx| {
                if let Some(at) = ids_then.iter().position(|known| known == id) {
                    deliver(app, Some(tx), || choose(at as i64));
                }
            });
        if width > 0.0 {
            select = select.width(width);
        }
        select.build(&paint.app.kit, &mut paint.layer)
    })
}

/// A list of rows beside `anchor`, which keeps the keyboard, as for completions. `active` is
/// the highlighted row's position, or -1.
pub fn overlay_popup_list(
    scene: ComponentScene,
    key: impl Into<String>,
    label: impl Into<String>,
    anchor: ComponentScene,
    choices: OverlayChoices,
    open: bool,
    active: i64,
    side: impl Into<String>,
    hover: impl Fn(i64) -> i64 + 'static,
    choose: impl Fn(i64) -> i64 + 'static,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, label, side) = (key.into(), label.into(), placement(&side.into()));
    let anchor_key = format!("{key}-anchor");
    let hover: Pick = Rc::new(hover);
    let choose: Pick = Rc::new(choose);
    let close: Act = Rc::new(close);
    let items = choices.items();
    // Rows count the section headers, which Jac's positions do not.
    let ids: Rc<[String]> = choices.rows.into_iter().map(|row| row.key).collect();
    let rows: Rc<[String]> = items.iter().map(|item| item.id().to_string()).collect();
    scene.built(move |paint| {
        let highlighted = usize::try_from(active)
            .ok()
            .and_then(|at| ids.get(at))
            .and_then(|id| rows.iter().position(|row| row == id));
        let (hover, choose, close) = (hover.clone(), choose.clone(), close.clone());
        let (ids_over, rows_over, ids_picked) = (ids.clone(), rows.clone(), ids.clone());
        PopupList::<App>::new(key.clone(), anchor_key.clone())
            .label(label.clone())
            .items(items.clone())
            .open(open)
            .placement(side)
            .active(highlighted)
            .on_active_tx(move |app, row, tx| {
                let at = rows_over.get(row).and_then(|id| ids_over.iter().position(|known| known == id));
                if let Some(at) = at {
                    deliver(app, Some(tx), || hover(at as i64));
                }
            })
            .on_choose(move |app, id, tx| {
                if let Some(at) = ids_picked.iter().position(|known| known == id) {
                    deliver(app, Some(tx), || choose(at as i64));
                }
            })
            .on_close(move |app| {
                deliver(app, None, || close());
            })
            .build(&paint.app.kit, &mut paint.layer);
        rune::el().key(anchor_key.clone()).child(anchor.render(paint))
    })
}

// --- toasts -----------------------------------------------------------------

#[derive(Clone)]
struct Note {
    at: i64,
    key: String,
    title: String,
    description: String,
    action: String,
    progress: Option<f32>,
}

/// The toasts on screen. The setters after `toast` change the toast added last.
#[derive(Clone, Default)]
pub struct OverlayToasts {
    notes: Vec<Note>,
}

impl OverlayToasts {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn toast(mut self, at: i64, key: impl Into<String>, title: impl Into<String>) -> Self {
        self.notes.push(Note {
            at,
            key: key.into(),
            title: title.into(),
            description: String::new(),
            action: String::new(),
            progress: None,
        });
        self
    }

    pub fn description(mut self, description: impl Into<String>) -> Self {
        if let Some(note) = self.notes.last_mut() {
            note.description = description.into();
        }
        self
    }

    pub fn action(mut self, label: impl Into<String>) -> Self {
        if let Some(note) = self.notes.last_mut() {
            note.action = label.into();
        }
        self
    }

    /// A bar along the toast's foot, filled to `fraction`.
    pub fn progress(mut self, fraction: f32) -> Self {
        if let Some(note) = self.notes.last_mut() {
            note.progress = Some(fraction);
        }
        self
    }
}

/// Stacks toasts in the window's bottom right corner. `action` and `close` report a toast's
/// number; `hover` also whether the pointer is over it, to hold a timeout.
pub fn overlay_toasts(
    scene: ComponentScene,
    toasts: OverlayToasts,
    action: impl Fn(i64) -> i64 + 'static,
    close: impl Fn(i64) -> i64 + 'static,
    hover: impl Fn(i64, bool) -> i64 + 'static,
) -> ComponentScene {
    let action: Pick = Rc::new(action);
    let close: Pick = Rc::new(close);
    let hover: Rc<dyn Fn(i64, bool) -> i64> = Rc::new(hover);
    scene.built(move |paint| {
        let kit = &paint.app.kit;
        let mut region = ToastRegion::new();
        for note in &toasts.notes {
            let at = note.at;
            let (close, hover) = (close.clone(), hover.clone());
            let mut toast = Toast::new(note.key.clone(), note.title.clone())
                .on_close::<App>(move |app| {
                    deliver(app, None, || close(at));
                })
                .on_hover_change::<App>(move |app, inside, tx| {
                    deliver(app, Some(tx), || hover(at, inside));
                });
            if !note.description.is_empty() {
                toast = toast.description(note.description.clone());
            }
            if !note.action.is_empty() {
                let action = action.clone();
                let button = Button::new(note.action.clone())
                    .variant(ButtonVariant::Neutral)
                    .on_press(move |app: &mut App, tx: &mut Tx| {
                        deliver(app, Some(tx), || action(at));
                    })
                    .build(kit)
                    .key(format!("{}-action", note.key));
                toast = toast.child(button);
            }
            if let Some(fraction) = note.progress {
                toast = toast.progress(fraction);
            }
            region = region.toast(toast.build(kit));
        }
        paint.layer.push(region.build(kit));
        nowhere()
    })
}

// --- drawers and sheets -----------------------------------------------------

/// Makes a drawer's drag and slide state, which it keeps between renders.
pub fn overlay_drawer_state() -> StateId {
    new_state(DrawerState::new())
}

/// The state a drawer's handlers change. Jac says whether it is open, so the state is opened
/// before a handler closes it.
fn drawer_lens(id: &StateId, open: bool) -> impl for<'a> Fn(&'a mut App) -> &'a mut DrawerState + 'static {
    let id = id.clone();
    move |app| {
        let drawer = state_mut::<DrawerState>(app, &id);
        if open && !drawer.is_open() && !drawer.is_dragging() {
            let _ = drawer.open();
        }
        drawer
    }
}

/// A panel sliding in from the left edge, or the right with `right`.
pub fn overlay_drawer(
    scene: ComponentScene,
    drawer: &StateId,
    key: impl Into<String>,
    title: impl Into<String>,
    right: bool,
    width: f32,
    body: ComponentScene,
    footer: ComponentScene,
    open: bool,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, title, id) = (key.into(), title.into(), drawer.clone());
    let close: Act = Rc::new(close);
    scene.built(move |paint| {
        let mut shown = state::<DrawerState>(paint.app, &id).clone();
        if !open {
            let _ = shown.close();
        } else if !shown.is_visible() {
            let _ = shown.open();
        }
        let mut drawer = Drawer::new(key.clone(), &shown)
            .edge(if right { rune::SwipeEdge::Right } else { rune::SwipeEdge::Left })
            .close_button(true)
            .bind::<App>(drawer_lens(&id, open))
            .on_close_tx(jac_handler(&close));
        if !title.is_empty() {
            drawer = drawer.title(title.clone());
        }
        if width > 0.0 {
            drawer = drawer.width(width);
        }
        let mut nested = Vec::new();
        if open {
            let (inner, above) = content(paint, &body);
            let (buttons, more) = content(paint, &footer);
            drawer = drawer.child(inner).footer(buttons);
            nested = above;
            nested.extend(more);
        }
        drawer.build(&paint.app.kit, paint.cx, &mut paint.layer);
        paint.layer.append(&mut nested);
        nowhere()
    })
}

/// Makes a sheet's detent and drag state, which it keeps between renders.
pub fn overlay_sheet_state() -> StateId {
    new_state(SheetState::new())
}

fn sheet_lens(id: &StateId, open: bool) -> impl for<'a> Fn(&'a mut App) -> &'a mut SheetState + 'static {
    let id = id.clone();
    move |app| {
        let sheet = state_mut::<SheetState>(app, &id);
        if open && !sheet.is_open() {
            let _ = sheet.open();
        }
        sheet
    }
}

/// A sheet rising from the bottom edge. In a wide window it is shown as `desktop` says:
/// "sheet", "popover" beside `trigger` (when `anchored`), or else a dialog.
pub fn overlay_sheet(
    scene: ComponentScene,
    sheet: &StateId,
    key: impl Into<String>,
    title: impl Into<String>,
    description: impl Into<String>,
    desktop: impl Into<String>,
    trigger: El,
    anchored: bool,
    body: ComponentScene,
    footer: ComponentScene,
    open: bool,
    close: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, title, description, id) = (key.into(), title.into(), description.into(), sheet.clone());
    let desktop = match desktop.into().as_str() {
        "sheet" => SheetDesktopPresentation::Sheet,
        "popover" => SheetDesktopPresentation::Popover,
        _ => SheetDesktopPresentation::Dialog,
    };
    let close: Act = Rc::new(close);
    scene.built(move |paint| {
        let mut shown = state::<SheetState>(paint.app, &id).clone();
        if !open {
            let _ = shown.close();
        } else if !shown.is_open() {
            let _ = shown.open();
        }
        let mut nested = Vec::new();
        let mut parts = None;
        if open {
            let (inner, above) = content(paint, &body);
            let (buttons, more) = content(paint, &footer);
            parts = Some((inner, buttons));
            nested = above;
            nested.extend(more);
        }
        let mut sheet = Sheet::new(key.clone(), &shown)
            .title(title.clone())
            .description(description.clone())
            .desktop_presentation(desktop)
            .close_button(true)
            .bind::<App>(sheet_lens(&id, open))
            .on_close_tx(jac_handler(&close));
        if anchored {
            sheet = sheet.trigger(trigger.clone());
        }
        if let Some((inner, buttons)) = parts {
            sheet = sheet.child(inner).footer(buttons);
        }
        let returned = sheet.build_with_trigger(&paint.app.kit, paint.cx, &mut paint.layer);
        paint.layer.append(&mut nested);
        if anchored { returned } else { nowhere() }
    })
}
