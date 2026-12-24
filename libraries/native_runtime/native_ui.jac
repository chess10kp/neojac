"""The native component runtime: roots, frames, state, effects and keyed subtrees."""

obj Schedule {
    has dirty: bool = True,
        rendering: bool = False,
        busy: bool = False,
        closed: bool = False,
        feedback: int = 0;
}

obj Lifetime {
    has schedule: Schedule,
        mounted: bool = False,
        retired: bool = False;
}

obj Cell[T] {
    has:priv access: Access;
    def read -> T;
    def write(value: T);

    has reactive: bool;
}

obj Effect {
    has deps: list[any],
        enter: Callable[[], Callable[[], None] | None],
        cleanup: Callable[[], None] | None = None,
        active: bool = False,
        layout: bool = False;
}

obj Waiting {
    has frame: str,
        slot: str,
        item: Effect,
        token: int;
}

obj Frame {
    has identity: str,
        token: int,
        owner: Lifetime,
        cells: dict[str, any],
        effects: dict[str, Effect],
        slots: set[str];
}

obj NativeRoot {
    has schedule: Schedule,
        live: dict[str, Frame],
        staged: dict[str, Frame],
        ordinals: dict[str, int],
        serial: int = 0,
        installed: int = 0,
        shown: int = 0,
        pending: int = 0,
        waiting: list[Waiting] = [];
}

def native_root -> NativeRoot;

def ensure_ui(ok: bool, why: str);

def begin_view(ui: NativeRoot) -> int;

def segment(value: str) -> str;

def component(ui: NativeRoot, kind: str, key: str = "", parent: str = "") -> Frame;

def check_frame(ui: NativeRoot, frame: Frame);

def claim_slot(ui: NativeRoot, frame: Frame, name: str);

def:priv kept_cell(ui: NativeRoot, frame: Frame, name: str) -> any;

def:priv new_cell[T](frame: Frame, name: str, value: T, reactive: bool) -> Cell[T];

def hook_cell[T](
    ui: NativeRoot, frame: Frame, name: str, initial: T, reactive: bool
) -> Cell[T];

def state_cell[T](ui: NativeRoot, frame: Frame, name: str, initial: T) -> Cell[T];

def lazy_cell[T](
    ui: NativeRoot, frame: Frame, name: str, make: Callable[[], T]
) -> Cell[T];

def effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[any],
    enter: Callable[[], Callable[[], None] | None],
);

def layout_effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[any],
    enter: Callable[[], Callable[[], None] | None],
);

def place_effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[any],
    enter: Callable[[], Callable[[], None] | None],
    layout: bool,
);

def submit_view(ui: NativeRoot, token: int);

def abort_view(ui: NativeRoot, token: int);

def:priv start_effect(item: Effect, errors: list[Exception]);

def install_frames(ui: NativeRoot, token: int);

def commit_view(ui: NativeRoot, token: int);

def mark_shown(ui: NativeRoot, token: int);

def dispatch(ui: NativeRoot, token: int, handler: Callable[[], int]) -> int;

def close_root(ui: NativeRoot);

obj Access {
    has fetch: Callable[[], any],
        store_value: Callable[[any], None];
}

def make_access(owner: Lifetime, initial: any, reactive: bool) -> Access;
def poll_view(ui: NativeRoot, publish: Callable[[int], None]) -> int;
