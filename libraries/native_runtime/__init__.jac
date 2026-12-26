"""The native component runtime: roots, frames, state, effects and keyed subtrees."""

import from stdjac { Observation, batch }

obj Schedule {
    has dirty: bool = True,
        rendering: bool = False,
        busy: bool = False,
        closed: bool = False,
        signalled: bool = False,
        running_effects: bool = False,
        effect_wrote: bool = False,
        feedback: int = 0,
        wake: Callable[[], None] | None = None;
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

obj ListValue[T] {
    has:priv sample: T,
             kind: any,
             items: list[T];
}

obj ListState[T] {
    has:priv cell: Cell[ListValue[T]];
    def read -> list[T];
    def write(items: list[T]);
    def append(item: T);
}

obj MapValue[T] {
    has:priv sample: T,
             kind: any,
             items: dict[str, any];
}

obj MapState[T] {
    has:priv cell: Cell[MapValue[T]];
    def read -> dict[str, T];
    def write(items: dict[str, T]);
    def put(key: str, item: T);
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
        observation: Observation,
        live: dict[str, Frame],
        staged: dict[str, Frame],
        ordinals: dict[str, int],
        serial: int = 0,
        installed: int = 0,
        shown: int = 0,
        pending: int = 0,
        waiting: list[Waiting] = [];
}

obj Hooks {
    has ui: NativeRoot,
        frame: Frame;

    def state[T](name: str, initial: T) -> Cell[T];

    def lazy[T](name: str, make: Callable[[], T]) -> Cell[T];

    def list_state[T](name: str, sample: T, initial: list[T]) -> ListState[T];

    def map_state[T](name: str, sample: T, initial: dict[str, T]) -> MapState[T];

    def effect(
        name: str, deps: list[any], enter: Callable[[], Callable[[], None] | None]
    );

    def layout_effect(
        name: str, deps: list[any], enter: Callable[[], Callable[[], None] | None]
    );
}

def native_root -> NativeRoot;

def ensure_ui(ok: bool, why: str);

def on_wake(ui: NativeRoot, wake: Callable[[], None]);

def invalidate_root(ui: NativeRoot);

def:priv request_view(s: Schedule);

def:priv observed_change(s: Schedule);

def begin_view(ui: NativeRoot) -> int;

def segment(value: str) -> str;

def component(ui: NativeRoot, kind: str, key: str = "", parent: str = "") -> Frame;

def check_frame(ui: NativeRoot, frame: Frame);

def claim_slot(ui: NativeRoot, frame: Frame, name: str);

def:priv kept_cell(ui: NativeRoot, frame: Frame, name: str) -> any;

def:priv new_cell[T](frame: Frame, name: str, value: T, reactive: bool) -> Cell[T];

def:priv hook_cell[T](
    ui: NativeRoot, frame: Frame, name: str, initial: T, reactive: bool
) -> Cell[T];

def:priv list_value[T](sample: T, items: list[T]) -> ListValue[T];

def:priv map_value[T](sample: T, items: dict[str, T]) -> MapValue[T];

def:priv place_effect(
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

def:priv start_waiting(ui: NativeRoot, token: int, errors: list[Exception]);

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
