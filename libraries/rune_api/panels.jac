"""Containers and layouts: cards, lists, splits, docks, charts and logs."""

import from stdjac { Binding }

obj PanelView(View) {
    has build: Callable[[ComponentScene, Render], ComponentScene];

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

def:priv part(view: View, render: Render, fill: bool = False) -> ComponentScene;

def:priv parts(views: Children, render: Render) -> PanelParts;

def use_chart(me: WindowHooks, name: str) -> StateId;

def use_pane(me: WindowHooks, name: str, width: float = 200.0) -> StateId;

def use_sortable(me: WindowHooks, name: str) -> StateId;

def use_dock(me: WindowHooks, name: str, panes: list[tuple[str, str, str]]) -> StateId;

def use_nav(me: WindowHooks, name: str, home: str) -> StateId;

def use_swipes(me: WindowHooks, name: str) -> StateId;

def use_zoom(me: WindowHooks, name: str) -> StateId;

def use_graph(me: WindowHooks, name: str, setup: Callable[[StateId], None]) -> StateId;

def use_timeline(
    me: WindowHooks, name: str, setup: Callable[[StateId], None]
) -> StateId;

def use_log(me: WindowHooks, name: str, max_lines: int = 10000) -> StateId;

def Card(
    children: Children,
    id: str,
    title: str = "",
    description: str = "",
    actions: Children = [],
    accent: Color | None = None,
) -> View;

def ListRow(
    title: str,
    id: str,
    description: str = "",
    leading: Children = [],
    trailing: Children = [],
    chevron: bool = False,
    selected: bool = False,
    on_press: Callable[[], None] | None = None,
) -> View;

obj ListEntry {
    has label: str,
        on_select: Callable[[], None],
        group: str = "",
        selected: bool = False;
}

def KitList(
    entries: list[ListEntry],
    id: str,
    footer: Children = [],
    search: EditorId | None = None,
    placeholder: str = "Search",
    empty: str = "No results",
) -> View;

obj Section {
    has title: str,
        body: View,
        open: bool,
        on_toggle: Callable[[], None],
        id: str = "";
}

def Accordion(sections: list[Section], id: str) -> View;

def Collapsible(
    title: str, open: bool, on_toggle: Callable[[], None], body: View, id: str
) -> View;

obj Fact {
    has label: str,
        value: str | View,
        mono: bool = False;
}

def DescriptionList(
    facts: list[Fact], id: str, stacked: bool = False, dividers: bool = False
) -> View;

def BarChart(
    bars: list[tuple[str, float]],
    state: StateId,
    id: str,
    name: str = "",
    horizontal: bool = False,
    height: float = 160.0,
    unit: str = "",
    low: float = 0.0,
    high: float = 0.0,
) -> View;

def LineChart(
    labels: list[str],
    series: dict[str, list[float]],
    state: StateId,
    id: str,
    height: float = 160.0,
    unit: str = "",
    low: float = 0.0,
    high: float = 0.0,
) -> View;

def Page(
    body: View,
    id: str,
    title: str = "",
    leading: Children = [],
    trailing: Children = [],
) -> View;

def Toolbar(
    id: str,
    title: str = "",
    leading: Children = [],
    center: Children = [],
    trailing: Children = [],
    window_drag: bool = False,
) -> View;

def WindowTitlebar(
    id: str,
    title: str = "",
    leading: Children = [],
    trailing: Children = [],
    height: float = 0.0,
) -> View;

def MasterDetail(
    master: View,
    detail: View,
    id: str,
    master_width: float = 240.0,
    detail_min_width: float = 340.0,
) -> View;

def ScrollOverflow(children: Children, id: str, gap: float = 8.0) -> View;

def ScrollArea(children: Children, id: str) -> View;

def SplitPane(
    first: View,
    second: View,
    ratio: float,
    on_change: Callable[[float], None],
    id: str,
    vertical: bool = False,
) -> View;

def SplitView(
    body: View,
    id: str,
    title: str = "",
    sidebar: View | None = None,
    sidebar_state: StateId | None = None,
    inspector: View | None = None,
    inspector_state: StateId | None = None,
    trailing: Children = [],
    on_resize: Callable[[], None] = nothing,
) -> View;

obj SortItem {
    has id: str,
        label: str,
        view: View;
}

def SortableList(
    items: list[SortItem],
    state: StateId,
    on_move: Callable[[str, int, int], None],
    id: str,
) -> View;

obj DockPane {
    has id: str,
        title: str,
        view: View;
}

def Dock(
    panes: list[DockPane],
    state: StateId,
    id: str,
    on_change: Callable[[], None] = nothing,
) -> View;

def DockPreview(side: str, under: View, id: str) -> View;

obj NavPage {
    has id: str,
        title: str,
        view: View;
}

def NavigationStack(
    pages: list[NavPage],
    state: StateId,
    id: str,
    on_pop: Callable[[str], None] | None = None,
) -> View;

obj SwipeButton {
    has id: str,
        label: str,
        on_press: Callable[[], None],
        leading: bool = False,
        danger: bool = False;
}

def SwipeRow(body: View, actions: list[SwipeButton], state: StateId, id: str) -> View;

obj Mark {
    def draw(drawing: PanelDrawing) -> PanelDrawing;
}

obj RectMark(Mark) {
    has x: float,
        y: float,
        width: float,
        height: float,
        color: Color,
        radius: float = 0.0;

    override def draw(drawing: PanelDrawing) -> PanelDrawing;
}

obj CircleMark(Mark) {
    has x: float,
        y: float,
        radius: float,
        color: Color;

    override def draw(drawing: PanelDrawing) -> PanelDrawing;
}

obj PathMark(Mark) {
    has points: list[tuple[float, float]],
        color: Color,
        width: float = 0.0;

    override def draw(drawing: PanelDrawing) -> PanelDrawing;
}

obj TextMark(Mark) {
    has x: float,
        y: float,
        text: str,
        color: Color,
        size: float = 13.0;

    override def draw(drawing: PanelDrawing) -> PanelDrawing;
}

def Canvas(
    marks: list[Mark], width: float, height: float, id: str, label: str = "Drawing"
) -> View;

def ZoomCanvas(
    body: View,
    state: StateId,
    content_width: float,
    content_height: float,
    width: float,
    height: float,
    id: str,
) -> View;

def NodeGraph(
    state: StateId,
    width: float,
    height: float,
    id: str,
    on_change: Callable[[str], None] | None = None,
    read_only: bool = False,
) -> View;

def Timeline(
    state: StateId,
    width: float,
    height: float,
    id: str,
    on_change: Callable[[str], None] | None = None,
    read_only: bool = False,
) -> View;

def LineNumberGutter(
    source: str,
    id: str,
    on_press: Callable[[int], None] | None = None,
    first_line: int = 1,
    active_line: int = 0,
) -> View;

def log_push(state: StateId, chunk: str);

def log_clear(state: StateId);

def log_line_count(state: StateId) -> int;

def log_text(state: StateId) -> str;

def LogView(
    state: StateId,
    height: float,
    id: str,
    line_numbers: bool = False,
    virtual_rows: bool = True,
    follow: bool = True,
    on_at_bottom: Callable[[bool], None] | None = None,
) -> View;

def BoundCollapsible(title: str, value: Binding[bool], body: View, id: str) -> View;

def BoundSplitPane(
    first: View, second: View, value: Binding[float], id: str, vertical: bool = False
) -> View;
