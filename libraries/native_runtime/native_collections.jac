"""Collection-valued hook cells for native components."""

obj ListValue[T] {
    has:priv sample: T,
             kind: any,
             items: list[T];
}

obj ListState[T] {
    has:priv cell: Cell[ListValue[T]];
    def append(item: T);
}

obj MapValue[T] {
    has:priv sample: T,
             kind: any,
             items: dict[str, any];
}

obj MapState[T] {
    has:priv cell: Cell[MapValue[T]];
    def put(key: str, item: T);
}

def list_value[T](sample: T, items: list[T]) -> ListValue[T];

def map_value[T](sample: T, items: dict[str, T]) -> MapValue[T];

def list_state[T](
    ui: NativeRoot, frame: Frame, name: str, sample: T, initial: list[T]
) -> ListState[T];

def map_state[T](
    ui: NativeRoot, frame: Frame, name: str, sample: T, initial: dict[str, T]
) -> MapState[T];

def assign_list[T](state: ListState[T], items: list[T]);

def assign_map[T](state: MapState[T], items: dict[str, T]);

def read_map[T](state: MapState[T]) -> dict[str, T];

def read_list[T](state: ListState[T]) -> list[T];
