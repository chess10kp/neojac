impl list_value[T](sample: T, items: list[T]) -> ListValue[T] {
    ensure_ui(isinstance(sample, (int, float, str, bool)), "list requires scalar type");
    copy: list[T] = [];
    for item in items {
        ensure_ui(type(item) == type(sample), "invalid list item");
        copy.append(item);
    }
    return ListValue[T](sample=sample, kind=type(sample), items=copy);
}

impl map_value[T](sample: T, items: dict[str, T]) -> MapValue[T] {
    ensure_ui(isinstance(sample, (int, float, str, bool)), "map requires scalar type");
    copy: dict[str, any] = {};
    for key in items {
        ensure_ui(type(key) == type(""), "invalid map key");
        item = items[key];
        ensure_ui(type(item) == type(sample), "invalid map item");
        copy[key] = item;
    }
    return MapValue[T](sample=sample, kind=type(sample), items=copy);
}

impl list_state[T](
    ui: NativeRoot, frame: Frame, name: str, sample: T, initial: list[T]
) -> ListState[T] {
    cell = hook_cell(ui, frame, name, list_value(sample, initial), True);
    if cell.read().kind != type(sample) {
        frame.cells.pop(name);
        raise RuntimeError("changed list type");
    }
    return ListState[T](cell=cell);
}

impl map_state[T](
    ui: NativeRoot, frame: Frame, name: str, sample: T, initial: dict[str, T]
) -> MapState[T] {
    cell = hook_cell(ui, frame, name, map_value(sample, initial), True);
    if cell.read().kind != type(sample) {
        frame.cells.pop(name);
        raise RuntimeError("changed map type");
    }
    return MapState[T](cell=cell);
}

impl assign_list[T](state: ListState[T], items: list[T]) {
    write_cell(state.cell, list_value(state.cell.read().sample, items));
}

impl ListState.append(item: T) {
    items = read_list(self);
    items.append(item);
    write_cell(self.cell, list_value(self.cell.read().sample, items));
}

impl assign_map[T](state: MapState[T], items: dict[str, T]) {
    write_cell(state.cell, map_value(state.cell.read().sample, items));
}

impl MapState.put(key: str, item: T) {
    items = read_map(self);
    items[key] = item;
    write_cell(self.cell, map_value(self.cell.read().sample, items));
}

impl read_map[T](state: MapState[T]) -> dict[str, T] {
    items = state.cell.read().items;
    return {key: items[key] for key in items};
}

impl read_list[T](state: ListState[T]) -> list[T] {
    return [item for item in state.cell.read().items];
}
