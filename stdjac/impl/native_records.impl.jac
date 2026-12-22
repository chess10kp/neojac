impl record_state[T](
    ui: NativeRoot,
    frame: Frame,
    name: str,
    schema: str,
    initial: T,
    encode: Callable[[T], str],
    decode: Callable[[str], T],
) -> RecordState[T] {
    check_frame(ui, frame);
    ensure_ui(len(schema) > 0, "missing record schema");
    data = "";
    if frame.identity not in ui.live {
        data = encode(initial);
        ensure_ui(type(decode(data)) == type(initial), "invalid record encoding");
    }
    first = RecordValue(schema=schema, kind=type(initial), data=data);
    cell = hook_cell(ui, frame, name, first, True);
    prior = cell.read();
    if prior.schema != schema or prior.kind != type(initial) {
        frame.cells.pop(name);
        raise RuntimeError("changed record schema");
    }
    return RecordState[T](owner=frame.owner, cell=cell, encode=encode, decode=decode);
}

impl RecordState.read -> T {
    snapshot = self.cell.read();
    decode = self.decode;
    value = decode(snapshot.data);
    ensure_ui(type(value) == snapshot.kind, "invalid record decode");
    return value;
}

impl RecordState.check_write {
    schedule = self.owner.schedule;
    ensure_ui(
        self.owner.mounted and not schedule.closed and not schedule.rendering,
        "inactive write",
    );
}

impl RecordState.assign(value: T) {
    self.check_write();
    prior = self.cell.read();
    ensure_ui(type(value) == prior.kind, "invalid record type");
    encode = self.encode;
    data = encode(value);
    decode = self.decode;
    ensure_ui(type(decode(data)) == prior.kind, "invalid record encoding");
    write_cell(self.cell, RecordValue(schema=prior.schema, kind=prior.kind, data=data));
}

impl RecordState.update(reduce: Callable[[T], T]) {
    self.check_write();
    self.assign(reduce(self.read()));
}
