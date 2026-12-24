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

impl ListState.read -> list[T] {
    return [item for item in self.cell.read().items];
}

impl ListState.write(items: list[T]) {
    self.cell.write(list_value(self.cell.read().sample, items));
}

impl ListState.append(item: T) {
    items = self.read();
    items.append(item);
    self.write(items);
}

impl MapState.read -> dict[str, T] {
    items = self.cell.read().items;
    return {key: items[key] for key in items};
}

impl MapState.write(items: dict[str, T]) {
    self.cell.write(map_value(self.cell.read().sample, items));
}

impl MapState.put(key: str, item: T) {
    items = self.read();
    items[key] = item;
    self.write(items);
}
