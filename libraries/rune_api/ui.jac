"""Components for a Rune window, written as JSX tags that return views."""

import from native_runtime.native_ui {
    NativeRoot,
    Frame,
    Cell,
    component,
    state_cell,
    lazy_cell,
    effect,
    dispatch,
}
import from native_runtime.native_collections {
    ListState,
    MapState,
    list_state,
    map_state,
}

obj Stamp {
    has live: NativeRoot | None = None,
        token: int = 0,
        parents: list[str] = [];
}

glob kit: Kit = Kit.neutral(True),
     stamp: Stamp = Stamp();

obj Style {
    has width: f32 = 0.0,
        height: f32 = 0.0,
        grow: f32 = 0.0,
        padding: f32 = 0.0,
        pad_x: f32 = 0.0,
        pad_y: f32 = 0.0,
        gap: f32 = 0.0,
        radius: f32 = 0.0,
        size: f32 = 0.0,
        weight: f32 = 400.0,
        center: bool = False,
        middle: bool = False,
        fill: Color | None = None,
        color: Color | None = None,
        hover: Color | None = None;

    def apply(element: El) -> El;
}

def styled(element: El, style: Style | None, id: str) -> El;

def nothing;

obj Hooks {
    has live: NativeRoot,
        frame: Frame;

    def state[T](name: str, initial: T) -> Cell[T];

    def list_state[T](name: str, sample: T, initial: list[T]) -> ListState[T];

    def map_state[T](name: str, sample: T, initial: dict[str, T]) -> MapState[T];

    def effect(
        name: str, deps: list[any], enter: Callable[[], Callable[[], None] | None]
    );

    def text_box(name: str, initial: str = "") -> EditorId;
}

obj Scope {
    has kind: str,
        id: str;

    def __enter__ -> Hooks;

    def __exit__(exc_type: any, exc: any, trace: any) -> bool;
}

def use(kind: str, id: str = "") -> Scope;

def guard(handler: Callable[[], None]) -> Callable[[], int];

obj View {
    def el -> El;

    def place(scene: ComponentScene) -> ComponentScene;
}

obj BoxView(View) {
    has children: list[View],
        across: bool,
        scrolls: bool,
        style: Style | None,
        id: str;

    def base -> El;

    override def el -> El;

    override def place(scene: ComponentScene) -> ComponentScene;
}

obj TextView(View) {
    has content: str,
        style: Style | None;

    override def el -> El;
}

obj ButtonView(View) {
    has label: str,
        id: str,
        style: Style | None,
        press: Callable[[], int];

    override def el -> El;
}

obj PressableView(BoxView) {
    has press: Callable[[], int];

    override def el -> El;

    override def place(scene: ComponentScene) -> ComponentScene;
}

obj TextBoxView(View) {
    has box: EditorId,
        label: str,
        id: str,
        changed: Callable[[], int],
        submit: Callable[[], int];

    override def place(scene: ComponentScene) -> ComponentScene;
}

obj CodeView(View) {
    has box: EditorId,
        label: str,
        id: str,
        changed: Callable[[], int];

    override def place(scene: ComponentScene) -> ComponentScene;
}

obj LazyListView(View) {
    has id: str,
        count: int,
        row_height: f32,
        follow_end: bool,
        row_id: Callable[[int], int],
        item: Callable[[int], View],
        live: NativeRoot | None,
        token: int;

    override def place(scene: ComponentScene) -> ComponentScene;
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
    text: str, on_press: Callable[[], None], id: str = "", style: Style | None = None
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
) -> View;

def CodeEditor(
    box: EditorId, label: str, id: str, on_change: Callable[[], None] = nothing
) -> View;

def LazyList(
    count: int,
    row_height: f32,
    row_id: Callable[[int], int],
    item: Callable[[int], View],
    id: str = "list",
    follow_end: bool = False,
) -> View;

def text_of(box: EditorId) -> str;

def set_text(box: EditorId, content: str);

def mount(view: View) -> ComponentScene;

def never -> bool;

def run_app(
    app: Callable[[], View],
    title: str = "Jac/Rune",
    width: f32 = 320.0,
    height: f32 = 240.0,
    until: Callable[[], bool] = never,
);
