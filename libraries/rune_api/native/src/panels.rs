//! Containers and layouts: cards, lists, splits, docks, charts and logs.
//!
//! Each widget is placed as a built node, so the scenes it holds may carry anything a window
//! scene can: text boxes, lazy lists and other containers.

use std::collections::HashMap;
use std::rc::Rc;

use rune::{Color, DragPayload, El, TextStyle};
use rune_kit::{
    Accordion, AccordionItem, AnsiLog, AnsiLogView, BarChart, Card, Collapsible,
    DescriptionList, DescriptionListLayout, Dock, DockDropPreview, DockDropTarget, DockEdge,
    DockLayout, DockNode, DockPath, LineChart, LineNumberGutter, List, ListItem, ListRow, LogView,
    MasterDetail, NavigationPage, NavigationStack, NavigationStackState, NodeGraph,
    NodeGraphChange, NodeGraphState, Page, PaneState, ScrollOverflow, SortableItem, SortableList,
    SortableState, SplitAxis, SplitPane, SplitView, SwipeAction, SwipeRow,
    SwipeState, Timeline, TimelineClip, TimelineDragTransaction, TimelineState, TimelineTrack,
    Toolbar, WindowTitlebar, ZoomPan,
};
use rune_kit::shell::SidebarToggle;
use rune_kit::{GraphEdge, GraphNode, GraphNodeId, PortEndpoint, PortSpec};

use super::*;
use crate::commands::command;
use crate::scene::ScenePass;
use crate::slots::{lens, new_state, state, state_mut, with_state};

fn number(value: f32) -> String {
    let mut out = format!("{value:.2}");
    while out.ends_with('0') {
        out.pop();
    }
    if out.ends_with('.') {
        out.pop();
    }
    out
}

// --- children -------------------------------------------------------------

/// The children of a container, each a scene of its own.
#[derive(Default)]
pub struct PanelParts {
    parts: Vec<ComponentScene>,
}

impl PanelParts {
    fn els(&self, paint: &mut ScenePass) -> Vec<El> {
        self.parts.iter().map(|part| part.render(paint)).collect()
    }
}

pub fn panel_parts() -> PanelParts {
    PanelParts::default()
}

pub fn panel_add(mut parts: PanelParts, part: ComponentScene) -> PanelParts {
    parts.parts.push(part);
    parts
}

// --- cards, rows and lists ------------------------------------------------

pub fn scene_card(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    description: impl Into<String>,
    accent: &Color,
    actions: PanelParts,
    body: PanelParts,
) -> ComponentScene {
    let (key, title, description, accent) = (key.into(), title.into(), description.into(), *accent);
    scene.built(move |paint| {
        let actions = actions.els(paint);
        let body = body.els(paint);
        let mut card = Card::new().accent(accent);
        if !title.is_empty() {
            card = card.title(title.clone(), None);
        }
        if !description.is_empty() {
            card = card.description(description.clone());
        }
        for action in actions {
            card = card.action(action);
        }
        for child in body {
            card = card.child(child);
        }
        card.build(&paint.app.kit).key(key.clone())
    })
}

/// A row with a title, a description and accessory views. `pressed` runs when `interactive`.
pub fn scene_list_row(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    description: impl Into<String>,
    chevron: bool,
    selected: bool,
    interactive: bool,
    leading: PanelParts,
    trailing: PanelParts,
    pressed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, title, description) = (key.into(), title.into(), description.into());
    let pressed = Rc::new(pressed);
    scene.built(move |paint| {
        let leading = leading.els(paint);
        let trailing = trailing.els(paint);
        let mut row = ListRow::new(title.clone())
            .key(key.clone())
            .description(description.clone())
            .selected(selected);
        for el in leading {
            row = row.leading(el);
        }
        for el in trailing {
            row = row.trailing(el);
        }
        if chevron {
            row = row.chevron();
        }
        if interactive {
            row = row.on_press(jac_handler(&pressed));
        }
        row.build(&paint.app.kit)
    })
}

struct ListEntry {
    label: String,
    group: String,
    selected: bool,
}

/// The rows of a `List`, and its search box.
#[derive(Default)]
pub struct PanelList {
    entries: Vec<ListEntry>,
    search: Option<(EditorId, String)>,
    empty: String,
}

pub fn panel_list(empty: impl Into<String>) -> PanelList {
    PanelList { empty: empty.into(), ..PanelList::default() }
}

/// Adds a row. An empty `group` leaves it ungrouped.
pub fn panel_list_item(mut rows: PanelList, label: impl Into<String>, group: impl Into<String>, selected: bool) -> PanelList {
    rows.entries.push(ListEntry { label: label.into(), group: group.into(), selected });
    rows
}

/// Puts a search field over the rows, which show those whose label holds its text.
pub fn panel_list_search(mut rows: PanelList, id: &EditorId, placeholder: impl Into<String>) -> PanelList {
    rows.search = Some((id.clone(), placeholder.into()));
    rows
}

fn list_draft(id: EditorId) -> impl for<'a> Fn(&'a mut App) -> &'a mut rune::TextEdit {
    move |app| app.store.drafts.get_mut(&id.0).expect("text box held by the scene")
}

/// `chosen` gets the index of the row in the order added, searched or not.
pub fn scene_kit_list(
    scene: ComponentScene,
    key: impl Into<String>,
    rows: PanelList,
    footer: PanelParts,
    chosen: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let key = key.into();
    let chosen = Rc::new(chosen);
    scene.built(move |paint| {
        let footer = footer.els(paint);
        let mut out = List::new().empty_message(rows.empty.clone());
        let mut needle = String::new();
        if let Some((id, placeholder)) = &rows.search {
            let edit = paint.app.store.drafts.get(&id.0).expect("text box held by the scene");
            needle = edit.text.to_lowercase();
            out = out.search(edit, placeholder.clone()).on_search_edit::<App>(list_draft(id.clone()));
        }
        for (at, entry) in rows.entries.iter().enumerate() {
            if !entry.label.to_lowercase().contains(&needle) {
                continue;
            }
            let chosen = chosen.clone();
            let mut item = ListItem::new(entry.label.clone())
                .selected(entry.selected)
                .on_select::<App>(move |app, tx| {
                    deliver(app, Some(tx), || chosen(at as i64));
                });
            if !entry.group.is_empty() {
                item = item.group(entry.group.clone());
            }
            out = out.item(item);
        }
        for el in footer {
            out = out.add_row(el);
        }
        out.build(&paint.app.kit).key(key.clone())
    })
}

// --- disclosure -----------------------------------------------------------

struct Section {
    key: String,
    title: String,
    open: bool,
    body: ComponentScene,
}

#[derive(Default)]
pub struct PanelSections {
    sections: Vec<Section>,
}

pub fn panel_sections() -> PanelSections {
    PanelSections::default()
}

pub fn panel_section(
    mut sections: PanelSections,
    key: impl Into<String>,
    title: impl Into<String>,
    open: bool,
    body: ComponentScene,
) -> PanelSections {
    sections.sections.push(Section { key: key.into(), title: title.into(), open, body });
    sections
}

/// `toggled` gets the index of the section whose header was pressed.
pub fn scene_accordion(
    scene: ComponentScene,
    key: impl Into<String>,
    sections: PanelSections,
    toggled: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let key = key.into();
    let toggled = Rc::new(toggled);
    scene.built(move |paint| {
        let mut accordion = Accordion::new();
        for (at, section) in sections.sections.iter().enumerate() {
            let body = section.body.render(paint);
            let toggled = toggled.clone();
            accordion = accordion.item(
                AccordionItem::new(section.title.clone())
                    .key(section.key.clone())
                    .expanded(section.open)
                    .child(body)
                    .on_toggle_tx::<App>(move |app, tx| {
                        deliver(app, Some(tx), || toggled(at as i64));
                    }),
            );
        }
        accordion.build(&paint.app.kit).key(key.clone())
    })
}

pub fn scene_collapsible(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    open: bool,
    body: ComponentScene,
    toggled: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, title) = (key.into(), title.into());
    let toggled = Rc::new(toggled);
    scene.built(move |paint| {
        let body = body.render(paint);
        Collapsible::new(title.clone(), open)
            .key(key.clone())
            .child(body)
            .on_toggle_tx::<App>(jac_handler(&toggled))
            .build(&paint.app.kit)
    })
}

// --- description lists ----------------------------------------------------

enum Fact {
    Text(String, bool),
    View(ComponentScene),
}

#[derive(Default)]
pub struct PanelFacts {
    facts: Vec<(String, Fact)>,
}

pub fn panel_facts() -> PanelFacts {
    PanelFacts::default()
}

pub fn panel_fact(mut facts: PanelFacts, label: &str, value: &str, mono: bool) -> PanelFacts {
    facts.facts.push((label.into(), Fact::Text(value.into(), mono)));
    facts
}

pub fn panel_fact_view(mut facts: PanelFacts, label: &str, value: ComponentScene) -> PanelFacts {
    facts.facts.push((label.into(), Fact::View(value)));
    facts
}

pub fn scene_description_list(
    scene: ComponentScene,
    key: impl Into<String>,
    facts: PanelFacts,
    stacked: bool,
    dividers: bool,
) -> ComponentScene {
    let key = key.into();
    scene.built(move |paint| {
        let layout = if stacked { DescriptionListLayout::Stacked } else { DescriptionListLayout::Horizontal };
        let mut list = DescriptionList::new().key(key.clone()).layout(layout).dividers(dividers);
        for (label, fact) in &facts.facts {
            list = match fact {
                Fact::Text(value, false) => list.item(label.clone(), value.clone()),
                Fact::Text(value, true) => list.item_mono(label.clone(), value.clone()),
                Fact::View(view) => {
                    let value = view.render(paint);
                    list.item_el(label.clone(), value)
                }
            };
        }
        list.build(&paint.app.kit)
    })
}

// --- charts ---------------------------------------------------------------

/// Labelled values of one or more series.
#[derive(Default)]
pub struct PanelChart {
    labels: Vec<String>,
    series: Vec<(String, Vec<f32>)>,
    unit: String,
}

/// `unit` follows each value the chart writes.
pub fn panel_chart(unit: impl Into<String>) -> PanelChart {
    PanelChart { unit: unit.into(), ..PanelChart::default() }
}

pub fn panel_chart_series(mut chart: PanelChart, name: impl Into<String>) -> PanelChart {
    chart.series.push((name.into(), Vec::new()));
    chart
}

/// Adds a value to the last series; the first series names the points.
pub fn panel_chart_point(mut chart: PanelChart, label: impl Into<String>, value: f32) -> PanelChart {
    if chart.series.is_empty() {
        chart.series.push((String::new(), Vec::new()));
    }
    if chart.series.len() == 1 {
        chart.labels.push(label.into());
    }
    if let Some((_, values)) = chart.series.last_mut() {
        values.push(value);
    }
    chart
}

/// Which point of a chart the pointer is over.
pub fn chart_state() -> StateId {
    new_state::<Option<usize>>(None)
}

/// The hovered point, or -1.
pub fn chart_hovered(id: &StateId) -> i64 {
    with_state::<Option<usize>, _>(id, |at| at.map_or(-1, |at| at as i64)).unwrap_or(-1)
}

fn hover(id: &StateId) -> impl Fn(&mut App, Option<usize>) + 'static {
    let id = id.clone();
    move |app, at| *state_mut::<Option<usize>>(app, &id) = at
}

/// Bars of the first series. `low` and `high` set the value axis when `low < high`.
pub fn scene_bar_chart(
    scene: ComponentScene,
    key: impl Into<String>,
    chart: PanelChart,
    horizontal: bool,
    height: f32,
    low: f32,
    high: f32,
    hovered: &StateId,
) -> ComponentScene {
    let (key, hovered) = (key.into(), hovered.clone());
    scene.built(move |paint| {
        let unit = chart.unit.clone();
        let mut bars = BarChart::new(key.clone())
            .height(height)
            .format(move |value| format!("{}{unit}", number(value)))
            .hovered(*state::<Option<usize>>(paint.app, &hovered))
            .on_hover::<App>(hover(&hovered));
        if let Some((name, values)) = chart.series.first() {
            bars = bars.label(name.clone());
            for (label, value) in chart.labels.iter().zip(values) {
                bars = bars.bar(label.clone(), *value);
            }
        }
        if horizontal {
            bars = bars.horizontal();
        }
        if low < high {
            bars = bars.range(low, high);
        }
        bars.build(&paint.app.kit)
    })
}

pub fn scene_line_chart(
    scene: ComponentScene,
    key: impl Into<String>,
    chart: PanelChart,
    height: f32,
    low: f32,
    high: f32,
    hovered: &StateId,
) -> ComponentScene {
    let (key, hovered) = (key.into(), hovered.clone());
    scene.built(move |paint| {
        let unit = chart.unit.clone();
        let mut lines = LineChart::new(key.clone())
            .height(height)
            .labels(chart.labels.iter().cloned())
            .format(move |value| format!("{}{unit}", number(value)))
            .hovered(*state::<Option<usize>>(paint.app, &hovered))
            .on_hover::<App>(hover(&hovered));
        for (name, values) in &chart.series {
            lines = lines.series(name.clone(), values.clone());
        }
        if low < high {
            lines = lines.range(low, high);
        }
        lines.build(&paint.app.kit)
    })
}

// --- pages and bars -------------------------------------------------------

pub fn scene_page(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    leading: PanelParts,
    trailing: PanelParts,
    main: ComponentScene,
) -> ComponentScene {
    let (key, title) = (key.into(), title.into());
    scene.built(move |paint| {
        let leading = leading.els(paint);
        let trailing = trailing.els(paint);
        let main = main.render(paint);
        let mut page = Page::new(main).key(key.clone()).title(title.clone()).window_drag(false).titlebar(false);
        for el in leading {
            page = page.leading(el);
        }
        for el in trailing {
            page = page.trailing(el);
        }
        page.build(&paint.app.kit)
    })
}

/// A toolbar. `drag` makes its bare band move the window. A `center` part replaces the title.
pub fn scene_toolbar(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    drag: bool,
    leading: PanelParts,
    center: PanelParts,
    trailing: PanelParts,
) -> ComponentScene {
    let (key, title) = (key.into(), title.into());
    scene.built(move |paint| {
        let leading = leading.els(paint);
        let center = center.els(paint);
        let trailing = trailing.els(paint);
        let mut bar = Toolbar::new().window_drag(drag);
        if !title.is_empty() {
            bar = bar.title(title.clone());
        }
        for el in leading {
            bar = bar.leading(el);
        }
        for el in center {
            bar = bar.center(el);
        }
        for el in trailing {
            bar = bar.trailing(el);
        }
        bar.build(&paint.app.kit).key(key.clone())
    })
}

/// A titlebar that keeps clear of the window's own controls. `height` 0 takes the window's.
pub fn scene_titlebar(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    height: f32,
    leading: PanelParts,
    trailing: PanelParts,
) -> ComponentScene {
    let (key, title) = (key.into(), title.into());
    scene.built(move |paint| {
        let leading = leading.els(paint);
        let trailing = trailing.els(paint);
        let mut bar = WindowTitlebar::from_insets(paint.cx.chrome_insets()).key(key.clone()).title(title.clone());
        if height > 0.0 {
            bar = bar.height(height);
        }
        for el in leading {
            bar = bar.leading(el);
        }
        for el in trailing {
            bar = bar.trailing(el);
        }
        bar.build(&paint.app.kit)
    })
}

/// Side by side while the detail keeps `detail_min` points, stacked below that.
pub fn scene_master_detail(
    scene: ComponentScene,
    key: impl Into<String>,
    master_width: f32,
    detail_min: f32,
    master: ComponentScene,
    detail: ComponentScene,
) -> ComponentScene {
    let key = key.into();
    scene.built(move |paint| {
        let master = master.render(paint);
        let detail = detail.render(paint);
        MasterDetail::new(master, detail)
            .key(key.clone())
            .master_width(master_width)
            .detail_min_width(detail_min)
            .build(&paint.app.kit)
    })
}

// --- scrolling ------------------------------------------------------------

/// Scrolls a row sideways, with a chevron at each end that has more.
pub fn scene_scroll_overflow(scene: ComponentScene, key: impl Into<String>, content: ComponentScene) -> ComponentScene {
    let key = key.into();
    scene.built(move |paint| {
        let viewport = content.render(paint).scroll_x();
        ScrollOverflow::new(key.clone(), viewport).build(&paint.app.kit)
    })
}

/// Scrolls down, under the kit's scroll bar.
pub fn scene_scroll_bar(scene: ComponentScene, key: impl Into<String>, content: ComponentScene) -> ComponentScene {
    let key = key.into();
    scene.built(move |paint| {
        let viewport = content
            .render(paint)
            .scroll(rune::ScrollSpec { stick_bottom: false })
            .grow(1.0)
            .min_h(0.0);
        rune_kit::scroll_bar(&paint.app.kit, &format!("{key}-area"), &key, viewport).grow(1.0).min_h(0.0)
    })
}

// --- splits ---------------------------------------------------------------

/// Two panes with a divider. `changed` gets the first pane's new share, which the program keeps.
pub fn scene_split_pane(
    scene: ComponentScene,
    key: impl Into<String>,
    vertical: bool,
    ratio: f32,
    first: ComponentScene,
    second: ComponentScene,
    changed: impl Fn(f64) -> i64 + 'static,
) -> ComponentScene {
    let key = key.into();
    let changed = Rc::new(changed);
    scene.built(move |paint| {
        let first = first.render(paint);
        let second = second.render(paint);
        let axis = if vertical { SplitAxis::Vertical } else { SplitAxis::Horizontal };
        let changed = changed.clone();
        SplitPane::new(axis, ratio, first, second)
            .key(key.clone())
            .tab_stop(true)
            .on_change_tx::<App>(move |app, ratio, tx| {
                deliver(app, Some(tx), || changed(f64::from(ratio)));
            })
            .build(&paint.app.kit)
    })
}

/// The width and openness of a `SplitView` side pane.
pub fn pane_state(width: f32) -> StateId {
    new_state(PaneState::new(width))
}

pub fn pane_is_open(id: &StateId) -> bool {
    with_state::<PaneState, _>(id, |pane| pane.is_open()).unwrap_or(false)
}

pub fn pane_width(id: &StateId) -> f64 {
    with_state::<PaneState, _>(id, |pane| f64::from(pane.width())).unwrap_or(0.0)
}

pub fn pane_toggle(id: &StateId) {
    with_state::<PaneState, _>(id, |pane| pane.toggle());
}

/// A sidebar, a main pane and an inspector under a toolbar. A side pane shows when its `with_`
/// flag is set. `resized` runs after a grip changes a width.
pub fn scene_split_view(
    scene: ComponentScene,
    key: impl Into<String>,
    title: impl Into<String>,
    trailing: PanelParts,
    main: ComponentScene,
    with_sidebar: bool,
    sidebar_state: &StateId,
    sidebar: ComponentScene,
    with_inspector: bool,
    inspector_state: &StateId,
    inspector: ComponentScene,
    resized: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, title) = (key.into(), title.into());
    let (sidebar_state, inspector_state) = (sidebar_state.clone(), inspector_state.clone());
    let resized = Rc::new(resized);
    scene.built(move |paint| {
        let trailing = trailing.els(paint);
        let main = main.render(paint);
        let side = with_sidebar.then(|| sidebar.render(paint));
        let inspect = with_inspector.then(|| inspector.render(paint));
        let mut bar = Toolbar::new().title(title.clone());
        for el in trailing {
            bar = bar.trailing(el);
        }
        let (first, second) = (resized.clone(), resized.clone());
        let mut view = SplitView::new(main)
            .key(key.clone())
            .titlebar(false)
            .window_drag(false)
            // Without the title bar the toggle is drawn only when asked for.
            .sidebar_toggle(SidebarToggle::new())
            .sidebar_toggle_key(format!("{key}-toggle"))
            .grip_keys(format!("{key}-sidebar-grip"), format!("{key}-inspector-grip"))
            .toolbar(bar)
            .on_sidebar_width_change_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || first());
            })
            .on_inspector_width_change_tx::<App>(move |app, _, tx| {
                deliver(app, Some(tx), || second());
            });
        if let Some(side) = side {
            let pane = state::<PaneState>(paint.app, &sidebar_state);
            view = view.sidebar::<App>(pane, lens(&sidebar_state), side);
        }
        if let Some(inspect) = inspect {
            let pane = state::<PaneState>(paint.app, &inspector_state);
            view = view.inspector::<App>(pane, lens(&inspector_state), inspect);
        }
        view.build(&paint.app.kit)
    })
}

// --- sortable lists -------------------------------------------------------

#[derive(Default)]
pub struct PanelItems {
    items: Vec<(String, String, ComponentScene)>,
}

pub fn panel_items() -> PanelItems {
    PanelItems::default()
}

/// An item with a stable id, the name a screen reader hears, and its view.
pub fn panel_item(mut items: PanelItems, id: impl Into<String>, label: impl Into<String>, content: ComponentScene) -> PanelItems {
    items.items.push((id.into(), label.into(), content));
    items
}

pub fn sortable_state() -> StateId {
    new_state(SortableState::new())
}

/// A list reordered by dragging, or by Space, arrows and Space. `moved` gets the item's id and its
/// old and new index; the program reorders its items to match.
pub fn scene_sortable(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    items: PanelItems,
    moved: impl Fn(&str, i64, i64) -> i64 + 'static,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    let moved = Rc::new(moved);
    scene.built(move |paint| {
        let rows: Vec<SortableItem> = items
            .items
            .iter()
            .map(|(id, label, content)| SortableItem::new(id.clone(), label.clone(), content.render(paint)))
            .collect();
        let app = paint.app;
        let moved = moved.clone();
        SortableList::<App>::new(key.clone())
            .state(state::<SortableState>(app, &held), lens(&held))
            .items(rows)
            .on_move_tx(move |app, mv, tx| {
                deliver(app, Some(tx), || moved(&mv.item_id, mv.from_index as i64, mv.to_index as i64));
            })
            .build_layered(&app.kit, &mut paint.layer)
    })
}

// --- docks ----------------------------------------------------------------

fn dock_edge(edge: &str) -> DockEdge {
    match edge {
        "left" => DockEdge::Left,
        "top" => DockEdge::Top,
        "bottom" => DockEdge::Bottom,
        "center" => DockEdge::Center,
        _ => DockEdge::Right,
    }
}

/// An empty docking layout.
pub fn dock_layout() -> StateId {
    new_state(DockLayout::<String>::empty())
}

/// Docks `pane` at the `edge` of the pane `beside`, or of the whole dock when `beside` is empty.
pub fn dock_add(id: &StateId, pane: impl Into<String>, beside: impl Into<String>, side: impl Into<String>) {
    let (pane, beside, side) = (pane.into(), beside.into(), dock_edge(&side.into()));
    with_state::<DockLayout<String>, _>(id, |layout| {
        if layout.is_empty() {
            layout.set_root(pane);
        } else if beside.is_empty() {
            layout.dock_at_root(pane, side, 0.25);
        } else {
            layout.dock_at_leaf(pane, &beside, side, 0.5);
        }
    });
}

pub fn dock_remove(id: &StateId, pane: impl Into<String>) {
    let pane = pane.into();
    with_state::<DockLayout<String>, _>(id, |layout| layout.remove(&pane));
}

pub fn dock_toggle_maximize(id: &StateId, pane: impl Into<String>) {
    let pane = pane.into();
    with_state::<DockLayout<String>, _>(id, |layout| layout.toggle_maximize(pane));
}

fn describe(node: &DockNode<String>, out: &mut String) {
    match node {
        DockNode::Leaf(id) => out.push_str(id),
        DockNode::Split { axis, first, second, .. } => {
            out.push(if *axis == rune_kit::DockAxis::Horizontal { 'h' } else { 'v' });
            out.push('(');
            describe(first, out);
            out.push(',');
            describe(second, out);
            out.push(')');
        }
    }
}

/// The split tree, as `h(files,v(editor,log))`.
pub fn dock_shape(id: &StateId) -> String {
    with_state::<DockLayout<String>, _>(id, |layout| {
        let mut out = String::new();
        if let Some(root) = layout.root() {
            describe(root, &mut out);
        }
        out
    })
    .unwrap_or_default()
}

/// Draws a layout's panes, each under a grip that drags it elsewhere in the dock. `changed` runs
/// after a pane is moved or a divider dragged.
pub fn scene_dock(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    panes: PanelItems,
    changed: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    let changed = Rc::new(changed);
    scene.built(move |paint| {
        let k = &paint.app.kit;
        let layout = state::<DockLayout<String>>(paint.app, &held);
        let mut built = HashMap::new();
        for (id, title, content) in &panes.items {
            if !layout.contains(id) {
                continue;
            }
            let body = content.render(paint);
            let (payload, name) = (id.clone(), title.clone());
            let grip = rune::row()
                .key(format!("{key}-grip-{id}"))
                .px(8.0)
                .py(4.0)
                .fill(k.c.layer_01)
                .child(rune::text(title.clone()))
                .on_drag_payload::<App>(move |_| Some(DragPayload::new(payload.clone())))
                .drag_preview::<App>(move |_| rune::text(name.clone()));
            built.insert(id.clone(), rune::col().key(format!("{key}-pane-{id}")).child(grip).child(body));
        }
        let (on_drop, on_ratio) = (held.clone(), held.clone());
        let (dropped, resized) = (changed.clone(), changed.clone());
        Dock::new(layout, |id: &String| built.get(id).cloned().unwrap_or_else(rune::el))
            .key(key.clone())
            .min_pane_size(80.0)
            .on_pane_drop::<App>(move |app, pane: &String, target: DockDropTarget<String>, tx| {
                state_mut::<DockLayout<String>>(app, &on_drop).apply_drop(pane.clone(), &target, 0.5);
                deliver(app, Some(tx), || dropped());
            })
            .on_ratio_change_tx::<App>(move |app, path: DockPath, ratio, tx| {
                state_mut::<DockLayout<String>>(app, &on_ratio).set_ratio(path.branches(), ratio);
                deliver(app, Some(tx), || resized());
            })
            .build(k)
    })
}

/// The mark a dock draws where a dragged pane would land, over `under`.
pub fn scene_dock_preview(
    scene: ComponentScene,
    key: impl Into<String>,
    side: impl Into<String>,
    under: ComponentScene,
) -> ComponentScene {
    let (key, side) = (key.into(), dock_edge(&side.into()));
    scene.built(move |paint| {
        let under = under.render(paint);
        let mark = DockDropPreview::new(side).key(key.clone()).build(&paint.app.kit);
        rune::el().key(format!("{key}-under")).child(under).child(mark)
    })
}

// --- navigation stacks ----------------------------------------------------

/// A stack of pages, showing `root`.
pub fn nav_state(home: impl Into<String>) -> StateId {
    new_state(NavigationStackState::new(home.into()))
}

/// The id of the page on top.
pub fn nav_top(id: &StateId) -> String {
    with_state::<NavigationStackState<String>, _>(id, |stack| stack.top().clone()).unwrap_or_default()
}

pub fn nav_depth(id: &StateId) -> i64 {
    with_state::<NavigationStackState<String>, _>(id, |stack| stack.depth() as i64).unwrap_or(0)
}

/// Pushes a page once the window has drawn the handler's changes.
pub fn nav_push(id: &StateId, page: impl Into<String>) {
    let (id, page) = (id.clone(), page.into());
    command(move |app, tx| {
        let stack = state_mut::<NavigationStackState<String>>(app, &id);
        NavigationStack::<String>::push(stack, page, tx);
    });
}

pub fn nav_pop(id: &StateId) {
    let id = id.clone();
    command(move |app, tx| {
        let stack = state_mut::<NavigationStackState<String>>(app, &id);
        NavigationStack::<String>::pop(stack, tx);
    });
}

/// The stack over `pages`, one per id. `popped` gets the id of a page the user backed out of.
pub fn scene_navigation(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    pages: PanelItems,
    popped: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    let popped = Rc::new(popped);
    scene.built(move |paint| {
        let stack = state::<NavigationStackState<String>>(paint.app, &held);
        let leaving = match stack.phase() {
            rune_kit::NavigationPhase::Popping { removed, .. } => Some(removed),
            _ => None,
        };
        let mut built = HashMap::new();
        for (id, title, content) in &pages.items {
            if stack.entries().contains(id) || leaving == Some(id) {
                built.insert(id.clone(), (title.clone(), content.render(paint)));
            }
        }
        let popped = popped.clone();
        NavigationStack::new(key.clone(), stack)
            .page(|id: &String| {
                let (title, content) = built.get(id).cloned().unwrap_or_else(|| (id.clone(), rune::el()));
                NavigationPage::new(id.clone(), title, content)
            })
            .bind::<App>(lens(&held))
            .on_pop::<App>(move |app, id: &String, tx| {
                deliver(app, Some(tx), || popped(id));
            })
            .build(&paint.app.kit)
    })
}

// --- swipe rows -----------------------------------------------------------

/// Which row of a group is swiped open.
pub fn swipe_state() -> StateId {
    new_state(SwipeState::<String>::new())
}

struct Swipe {
    id: String,
    label: String,
    leading: bool,
    danger: bool,
}

#[derive(Default)]
pub struct PanelSwipes {
    actions: Vec<Swipe>,
}

pub fn panel_swipes() -> PanelSwipes {
    PanelSwipes::default()
}

pub fn panel_swipe(
    mut swipes: PanelSwipes,
    id: impl Into<String>,
    label: impl Into<String>,
    leading: bool,
    danger: bool,
) -> PanelSwipes {
    swipes.actions.push(Swipe { id: id.into(), label: label.into(), leading, danger });
    swipes
}

/// A row whose actions a touch swipe or a secondary click brings out. Rows sharing `held` keep
/// one open at a time. `acted` gets the action's id.
pub fn scene_swipe_row(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    swipes: PanelSwipes,
    content: ComponentScene,
    acted: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    let acted: Rc<dyn Fn(&str) -> i64> = Rc::new(acted);
    scene.built(move |paint| {
        let content = content.render(paint);
        let app = paint.app;
        let rows = state::<SwipeState<String>>(app, &held);
        let action = |swipe: &Swipe| {
            let (acted, id) = (acted.clone(), swipe.id.clone());
            let action = SwipeAction::new(swipe.id.clone(), swipe.label.clone()).on_trigger_tx::<App>(move |app, tx| {
                deliver(app, Some(tx), || acted(&id));
            });
            if swipe.danger { action.danger() } else { action }
        };
        let mut row = SwipeRow::new(key.clone(), key.clone(), rows, content);
        for swipe in &swipes.actions {
            row = if swipe.leading { row.leading(action(swipe)) } else { row.trailing(action(swipe)) };
        }
        if rows.context_menu().is_some_and(|menu| menu.id == key) {
            rune_kit::swipe_context_menu::<String, App>(
                key.clone(),
                rows,
                lens(&held),
                |_| {
                    let mut actions = rune_kit::SwipeActions::new();
                    for swipe in &swipes.actions {
                        actions = if swipe.leading {
                            actions.leading(action(swipe))
                        } else {
                            actions.trailing(action(swipe))
                        };
                    }
                    actions
                },
                &app.kit,
                &mut paint.layer,
            );
        }
        row.bind::<App>(lens(&held)).build(&app.kit)
    })
}

// --- drawings -------------------------------------------------------------

/// Shapes and labels, drawn in the order added except that labels sit on top.
pub struct PanelDrawing {
    shape: rune::Shape,
    points: Vec<[f32; 2]>,
    labels: Vec<(f32, f32, String, f32, Color)>,
}

pub fn panel_drawing() -> PanelDrawing {
    PanelDrawing { shape: rune::Shape::new(), points: Vec::new(), labels: Vec::new() }
}

pub fn draw_rect(mut drawing: PanelDrawing, x: f32, y: f32, width: f32, height: f32, radius: f32, color: &Color) -> PanelDrawing {
    drawing.shape = drawing.shape.rounded_rect([x, y, width, height], radius, *color);
    drawing
}

pub fn draw_circle(drawing: PanelDrawing, x: f32, y: f32, radius: f32, color: &Color) -> PanelDrawing {
    draw_rect(drawing, x - radius, y - radius, 2.0 * radius, 2.0 * radius, radius, color)
}

/// Adds a point to the path the next `draw_stroke` or `draw_fill` takes.
pub fn draw_point(mut drawing: PanelDrawing, x: f32, y: f32) -> PanelDrawing {
    drawing.points.push([x, y]);
    drawing
}

pub fn draw_stroke(mut drawing: PanelDrawing, width: f32, color: &Color) -> PanelDrawing {
    let points = std::mem::take(&mut drawing.points);
    drawing.shape = drawing.shape.stroke(points, width, *color);
    drawing
}

pub fn draw_fill(mut drawing: PanelDrawing, color: &Color) -> PanelDrawing {
    let points = std::mem::take(&mut drawing.points);
    drawing.shape = drawing.shape.fill(points, *color);
    drawing
}

/// Text whose top left corner is at `x`, `y`.
pub fn draw_label(mut drawing: PanelDrawing, x: f32, y: f32, content: impl Into<String>, size: f32, color: &Color) -> PanelDrawing {
    drawing.labels.push((x, y, content.into(), size, *color));
    drawing
}

pub fn scene_drawing(
    scene: ComponentScene,
    key: impl Into<String>,
    name: impl Into<String>,
    width: f32,
    height: f32,
    drawing: PanelDrawing,
) -> ComponentScene {
    let mut out = rune::el()
        .key(key.into())
        .label(name.into())
        .w(width)
        .h(height)
        .child(rune::canvas(drawing.shape).w(width).h(height));
    for (x, y, content, size, color) in drawing.labels {
        out = out.child(rune::text(content).absolute(x, y).font(TextStyle::new(size, 400.0)).color(color));
    }
    scene.child(out)
}

// --- zoom and pan ---------------------------------------------------------

/// The camera of a zoomable canvas.
pub fn zoom_state() -> StateId {
    new_state(ZoomPan::new())
}

pub fn zoom_scale(id: &StateId) -> f64 {
    with_state::<ZoomPan, _>(id, |zoom| f64::from(zoom.scale())).unwrap_or(1.0)
}

pub fn zoom_by(id: &StateId, factor: f32) {
    let id = id.clone();
    command(move |app, tx| state_mut::<ZoomPan>(app, &id).zoom_by(factor, tx));
}

pub fn zoom_fit(id: &StateId) {
    let id = id.clone();
    command(move |app, tx| state_mut::<ZoomPan>(app, &id).fit(tx));
}

/// Content of a fixed size in a pane that zooms and pans.
pub fn scene_zoom_canvas(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    content_width: f32,
    content_height: f32,
    width: f32,
    height: f32,
    content: ComponentScene,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    scene.built(move |paint| {
        let content = content.render(paint);
        let zoom = state::<ZoomPan>(paint.app, &held);
        rune_kit::Canvas::<App>::new(lens(&held), [content_width, content_height], content)
            .key(key.clone())
            .build(zoom, [width, height])
    })
}

// --- node graphs ----------------------------------------------------------

pub fn graph_state() -> StateId {
    new_state(NodeGraphState::new())
}

pub fn graph_node(id: &StateId, name_of: impl Into<String>, title: impl Into<String>, subtitle: impl Into<String>, x: f32, y: f32) {
    let name_of = GraphNode::new(name_of.into(), title, [x, y]).subtitle(subtitle);
    with_state::<NodeGraphState, _>(id, |graph| graph.add_node(name_of));
}

pub fn graph_port(id: &StateId, name_of: impl Into<String>, port: impl Into<String>, label: impl Into<String>, output: bool) {
    let name_of = GraphNodeId::new(name_of);
    let (port, label) = (port.into(), label.into());
    let spec = if output { PortSpec::output(port.as_str(), label) } else { PortSpec::input(port.as_str(), label) };
    with_state::<NodeGraphState, _>(id, |graph| {
        if let Some(mut found) = graph.node(&name_of).cloned() {
            found.ports.push(spec);
            graph.add_node(found);
        }
    });
}

pub fn graph_edge(
    id: &StateId,
    wire: impl Into<String>,
    from: impl Into<String>,
    from_port: impl Into<String>,
    to: impl Into<String>,
    to_port: impl Into<String>,
) {
    let from = PortEndpoint::new(from.into().as_str(), from_port.into().as_str());
    let to = PortEndpoint::new(to.into().as_str(), to_port.into().as_str());
    let wire = GraphEdge::new(wire.into().as_str(), from, to);
    with_state::<NodeGraphState, _>(id, |graph| graph.add_edge(wire));
}

pub fn graph_edge_count(id: &StateId) -> i64 {
    with_state::<NodeGraphState, _>(id, |graph| graph.edges().len() as i64).unwrap_or(0)
}

/// The selected nodes' ids, joined by commas.
pub fn graph_selected(id: &StateId) -> String {
    with_state::<NodeGraphState, _>(id, |graph| {
        graph.selected_nodes().iter().map(|node| node.as_str()).collect::<Vec<_>>().join(",")
    })
    .unwrap_or_default()
}

/// Where a node is, as `x,y`.
pub fn graph_position(id: &StateId, name_of: impl Into<String>) -> String {
    let name_of = GraphNodeId::new(name_of);
    with_state::<NodeGraphState, _>(id, |graph| {
        graph.node(&name_of).map(|n| format!("{},{}", number(n.position[0]), number(n.position[1])))
    })
    .flatten()
    .unwrap_or_default()
}

/// `changed` gets what happened: "move", "reparent", "connect", "remove" or "select".
pub fn scene_node_graph(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    width: f32,
    height: f32,
    read_only: bool,
    changed: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    let changed = Rc::new(changed);
    scene.built(move |paint| {
        let graph = state::<NodeGraphState>(paint.app, &held);
        let changed = changed.clone();
        let view = NodeGraph::<App>::new(lens(&held))
            .key(key.clone())
            .read_only(read_only)
            .on_change(move |app, change, tx| {
                let kind = match change {
                    NodeGraphChange::MoveNodes { .. } => "move",
                    NodeGraphChange::Reparent { .. } => "reparent",
                    NodeGraphChange::Connect { .. } => "connect",
                    NodeGraphChange::RemoveNodes { .. } | NodeGraphChange::RemoveEdges { .. } => "remove",
                    NodeGraphChange::SelectionChanged { .. } => "select",
                };
                deliver(app, Some(tx), || changed(kind));
            })
            .build(graph, [width, height], &paint.app.kit);
        // The size culls what is drawn; the element itself fills its parent.
        rune::col().w(width).h(height).child(view)
    })
}

// --- timelines ------------------------------------------------------------

pub fn timeline_state() -> StateId {
    new_state(TimelineState::new())
}

pub fn timeline_track(id: &StateId, track: impl Into<String>, name: impl Into<String>) {
    let track = TimelineTrack::new(track.into().as_str(), name);
    with_state::<TimelineState, _>(id, |timeline| timeline.add_track(track));
}

/// Adds a clip; `start` and `frames` count frames.
pub fn timeline_clip(
    id: &StateId,
    clip: impl Into<String>,
    track: impl Into<String>,
    label: impl Into<String>,
    start: i64,
    frames: i64,
) {
    let clip = TimelineClip::new(clip.into().as_str(), track.into().as_str(), start, frames).label(label);
    with_state::<TimelineState, _>(id, |timeline| timeline.add_clip(clip));
}

pub fn timeline_playhead(id: &StateId) -> i64 {
    with_state::<TimelineState, _>(id, |timeline| timeline.playhead()).unwrap_or(0)
}

pub fn timeline_seek(id: &StateId, frame: i64) {
    with_state::<TimelineState, _>(id, |timeline| timeline.set_playhead(frame));
}

/// Where a clip starts, or -1.
pub fn timeline_clip_start(id: &StateId, clip: impl Into<String>) -> i64 {
    let clip = clip.into();
    with_state::<TimelineState, _>(id, |timeline| {
        timeline.clips().iter().find(|c| c.id.as_str() == clip).map(|c| c.start)
    })
    .flatten()
    .unwrap_or(-1)
}

/// `changed` gets "clips" after a drag commits and "playhead" after it moves.
pub fn scene_timeline(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    width: f32,
    height: f32,
    read_only: bool,
    changed: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    let changed = Rc::new(changed);
    scene.built(move |paint| {
        let timeline = state::<TimelineState>(paint.app, &held);
        let (committed, sought) = (changed.clone(), changed.clone());
        let view = Timeline::<App>::new(lens(&held))
            .key(key.clone())
            .read_only(read_only)
            .on_transaction(move |app, transaction, tx| {
                if matches!(transaction, TimelineDragTransaction::Commit { .. }) {
                    deliver(app, Some(tx), || committed("clips"));
                }
            })
            .on_playhead(move |app, _, tx| {
                deliver(app, Some(tx), || sought("playhead"));
            })
            .build(timeline, [width, height], &paint.app.kit);
        rune::col().w(width).h(height).child(view)
    })
}

// --- source and logs ------------------------------------------------------

/// Line numbers of `source`. `pressed` gets the line a press starts on, counted from 1.
pub fn scene_gutter(
    scene: ComponentScene,
    key: impl Into<String>,
    source: impl Into<String>,
    first_line: i64,
    active: i64,
    pressed: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let (key, source) = (key.into(), source.into());
    let pressed = Rc::new(pressed);
    scene.built(move |paint| {
        let pressed = pressed.clone();
        LineNumberGutter::new(&source)
            .key(key.clone())
            .first_line(first_line.max(1) as usize)
            .active_line((active > 0).then(|| active as usize - 1))
            .on_gutter_press::<App>(move |app, event, tx| {
                if event.phase == rune_kit::GutterPhase::Down {
                    deliver(app, Some(tx), || pressed(event.line_number() as i64));
                }
                true
            })
            .build(&paint.app.kit)
    })
}

/// A log of terminal output, keeping its last `max_lines` lines.
pub fn panel_log_state(max_lines: i64) -> StateId {
    new_state(AnsiLog::with_max_lines(max_lines.max(1) as usize))
}

/// Appends output, ANSI escapes and all.
pub fn panel_log_push(id: &StateId, chunk: &str) {
    with_state::<AnsiLog, _>(id, |log| log.push(chunk));
}

pub fn panel_log_clear(id: &StateId) {
    with_state::<AnsiLog, _>(id, |log| log.clear());
}

pub fn panel_log_lines(id: &StateId) -> i64 {
    with_state::<AnsiLog, _>(id, |log| log.line_count() as i64).unwrap_or(0)
}

/// The retained lines without their escape codes.
pub fn panel_log_text(id: &StateId) -> String {
    with_state::<AnsiLog, _>(id, |log| log.plain_text()).unwrap_or_default()
}

/// A log. `virtual_rows` builds only the lines on screen, for long logs; `follow` keeps the
/// newest line in view, and `at_bottom` hears that view reaching or leaving the end.
#[allow(clippy::too_many_arguments)]
pub fn scene_log(
    scene: ComponentScene,
    key: impl Into<String>,
    held: &StateId,
    height: f32,
    line_numbers: bool,
    virtual_rows: bool,
    follow: bool,
    at_bottom: impl Fn(bool) -> i64 + 'static,
) -> ComponentScene {
    let (key, held) = (key.into(), held.clone());
    let at_bottom = Rc::new(at_bottom);
    scene.built(move |paint| {
        let app = paint.app;
        let view = if virtual_rows {
            let get = held.clone();
            let at_bottom = at_bottom.clone();
            LogView::<App>::new(move |app: &App| state::<AnsiLog>(app, &get))
                .height(height)
                .line_numbers(line_numbers)
                .stick_bottom(follow)
                .on_at_bottom(move |app, bottom| {
                    deliver(app, None, || at_bottom(bottom));
                })
                .build(app, &app.kit)
        } else {
            AnsiLogView::new(state::<AnsiLog>(app, &held)).height(height).line_numbers(line_numbers).build(&app.kit)
        };
        rune::col().key(key.clone()).child(view)
    })
}
