"""Components for a Rune window, written as JSX tags that return views."""

import from stdjac.native_ui {
    NativeRoot,
    Frame,
    Cell,
    component,
    state_cell,
    write_cell,
    effect,
    dispatch,
}

obj Stamp {
    has root_ui: NativeRoot | None = None,
        token: int = 0;
}

glob kit: KitHandle = KitHandle.neutral(True),
     stamp: Stamp = Stamp(),
     boxes: dict[str, EditorId] = {};

obj Hooks {
    has root_ui: NativeRoot,
        frame: Frame;

    def state[T](name: str, initial: T) -> Cell[T];

    def on_change(name: str, deps: list[str], enter: Callable[[], Callable[[], None]]);

    def text_box(name: str, initial: str = "") -> EditorId;
}

def use(kind: str, id: str = "") -> Hooks;

def guard(handler: Callable[[], int]) -> Callable[[], int];

obj View {
    def el -> El;

    def place(scene: ComponentScene) -> ComponentScene;
}

obj ColumnView(View) {
    has children: list[View],
        gap: f32,
        padding: f32;

    def base -> El;

    override def el -> El;

    override def place(scene: ComponentScene) -> ComponentScene;
}

obj ButtonView(View) {
    has text: str,
        id: str,
        press: Callable[[], int];

    override def el -> El;
}

obj TextBoxView(View) {
    has box: EditorId,
        label: str,
        changed: Callable[[], int];

    override def place(scene: ComponentScene) -> ComponentScene;
}

obj LazyListView(View) {
    has count: int,
        row_height: f32,
        row_id: Callable[[int], int],
        row: Callable[[int], View],
        root_ui: NativeRoot | None,
        token: int;

    override def place(scene: ComponentScene) -> ComponentScene;
}

def Column(children: list[View], gap: f32 = 0.0, padding: f32 = 0.0) -> View;

def Button(text: str, on_press: Callable[[], int], id: str = "") -> View;

def TextBox(box: EditorId, label: str, on_change: Callable[[], int]) -> View;

def LazyList(
    count: int, row_height: f32, row_id: Callable[[int], int], row: Callable[[int], View]
) -> View;

def text_of(box: EditorId) -> str;

def mount(view: View) -> ComponentScene;

def run_app(app: Callable[[], View]);
