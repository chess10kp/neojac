"""Record-valued hook cells for native components."""

obj RecordValue {
    has schema: str,
        kind: any,
        data: str;
}

obj RecordState[T] {
    has:priv owner: Lifetime,
             cell: Cell[RecordValue],
             encode: Callable[[T], str],
             decode: Callable[[str], T];

    def check_write;
    def read -> T;
    def assign(value: T);
    def update(reduce: Callable[[T], T]);
}

def record_state[T](
    ui: NativeRoot,
    frame: Frame,
    name: str,
    schema: str,
    initial: T,
    encode: Callable[[T], str],
    decode: Callable[[str], T],
) -> RecordState[T];
