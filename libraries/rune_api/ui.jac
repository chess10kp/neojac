"""Components for a Rune window, written as JSX tags that return views."""

import from native_runtime { NativeRoot, Hooks, component, dispatch, invalidate_root }
import from stdjac { Binding, Observation }

obj WindowHooks(Hooks) {
    def text_box(name: str, initial: str = "") -> EditorId;
}

obj Render {
    has ui: NativeRoot,
        token: int,
        kit: Kit,
        parents: list[str] = [],
        row_watches: list[dict[int, Observation]] = [];

    def guard(handler: Callable[[], None]) -> Callable[[], int];

    def guard1[A](handler: Callable[[A], None]) -> Callable[[A], int];

    def guard2[A, B](handler: Callable[[A, B], None]) -> Callable[[A, B], int];

    def guard3[A, B, C](handler: Callable[[A, B, C], None]) -> Callable[[A, B, C], int];

    def later(handler: Callable[[], None]) -> Callable[[], int];

    def __enter__ -> Render;

    def __exit__(exc_type: any, exc: any, trace: any) -> bool;
}

def watched_row(
    ui: NativeRoot, watches: dict[int, Observation], at: int, build: Callable[[], El]
) -> El;

def drop_rows(
    watches: dict[int, list[dict[int, Observation]]], before: int | None = None
);

glob rendering: Render | None = None;

obj Style {
    has width: float | None = None,
        height: float | None = None,
        grow: float | None = None,
        padding: float | None = None,
        pad_x: float | None = None,
        pad_y: float | None = None,
        gap: float | None = None,
        radius: float | None = None,
        size: float | None = None,
        weight: float | None = None,
        center: bool = False,
        middle: bool = False,
        fill: Color | None = None,
        color: Color | None = None,
        hover: Color | None = None;

    def apply(element: El, kit: Kit) -> El;
}

def dispatch_event(ui: NativeRoot, token: int, handler: Callable[[], int]) -> int;

def styled(element: El, style: Style | None, id: str, kit: Kit) -> El;

def nothing;

obj Scope {
    has render: Render,
        kind: str,
        id: str;

    def __enter__ -> WindowHooks;

    def __exit__(exc_type: any, exc: any, trace: any) -> bool;
}

def use(kind: str, id: str = "") -> Scope;

obj View {
    def el(render: Render) -> El;

    def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj BoxView(View) {
    has children: list[View],
        across: bool,
        scrolls: bool,
        style: Style | None,
        id: str;

    def base(render: Render) -> El;

    override def el(render: Render) -> El;

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj TextView(View) {
    has content: str,
        style: Style | None;

    override def el(render: Render) -> El;
}

obj ButtonView(View) {
    has label: str,
        id: str,
        style: Style | None,
        press: Callable[[], None],
        variant: str,
        disabled: bool,
        icon: str;

    override def el(render: Render) -> El;
}

obj PressableView(BoxView) {
    has press: Callable[[], None];

    override def el(render: Render) -> El;

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj TextBoxView(View) {
    has box: EditorId,
        label: str,
        id: str,
        changed: Callable[[], None],
        submit: Callable[[], None],
        placeholder: str,
        disabled: bool,
        secret: bool,
        spellcheck: bool;

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj CodeView(View) {
    has box: EditorId,
        label: str,
        id: str,
        changed: Callable[[], None],
        language: str,
        spellcheck: bool;

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj LazyListView(View) {
    has id: str,
        count: int,
        row_height: f32,
        follow_end: bool,
        row_id: Callable[[int], int],
        item: Callable[[int], View];

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj SidebarView(View) {
    has title: str,
        children: list[View],
        footer: list[View],
        style: Style | None;

    override def el(render: Render) -> El;
}

obj SidebarItemView(View) {
    has label: str,
        id: str,
        press: Callable[[], None],
        selected: bool,
        badge: str,
        depth: int;

    override def el(render: Render) -> El;
}

obj SidebarSectionView(View) {
    has title: str,
        children: list[View],
        collapsed: bool,
        toggle: Callable[[], None];

    override def el(render: Render) -> El;
}

type Children = View | list[View];

def as_list(children: Children) -> list[View];

def Column(
    children: Children, style: Style | None = None, id: str = "", scroll: bool = False
) -> View;

def Row(children: Children, style: Style | None = None, id: str = "") -> View;

def Spacer -> View;

def Text(content: str, style: Style | None = None) -> View;

def Button(
    text: str,
    on_press: Callable[[], None],
    id: str = "",
    style: Style | None = None,
    variant: str = "neutral",
    disabled: bool = False,
    icon: str = "",
) -> View;

def Pressable(
    children: Children,
    on_press: Callable[[], None],
    id: str,
    style: Style | None = None,
    across: bool = True,
) -> View;

def TextBox(
    box: EditorId,
    label: str,
    id: str = "",
    on_change: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    placeholder: str = "",
    disabled: bool = False,
    secret: bool = False,
    spellcheck: bool = False,
) -> View;

def CodeEditor(
    box: EditorId,
    label: str,
    id: str,
    on_change: Callable[[], None] = nothing,
    language: str = "",
    spellcheck: bool = False,
) -> View;

def LazyList(
    count: int,
    row_height: f32,
    row_id: Callable[[int], int],
    item: Callable[[int], View],
    id: str = "list",
    follow_end: bool = False,
) -> View;

def Sidebar(
    children: Children,
    title: str = "",
    footer: Children = [],
    style: Style | None = None,
) -> View;

def SidebarItem(
    label: str,
    on_press: Callable[[], None],
    id: str = "",
    selected: bool = False,
    badge: str = "",
    depth: int = 0,
) -> View;

def SidebarSection(
    title: str, children: Children, collapsed: bool, on_toggle: Callable[[], None]
) -> View;

def BoundSidebarSection(
    title: str, children: Children, collapsed: Binding[bool]
) -> View;

def text_of(box: EditorId) -> str;

def set_text(box: EditorId, content: str);

def run_app(
    app: Callable[[], View],
    title: str = "Jac/Rune",
    width: f32 = 320.0,
    height: f32 = 240.0,
    kit: Kit = Kit.neutral(True),
);
