impl SceneView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    build = self.build;
    return build(scene, render);
}

impl ignore_text(value: str) {}

impl ignore_flag(value: bool) {}

impl ignore_cell(row: str, column: str) {}

impl ignore_edit(row: str, column: str, value: str) {}

impl ignore_sort(column: str, ascending: bool) {}

impl ignore_grid_sort(column: str, direction: int) {}

impl ignore_toggle(item: str, open: bool) {}

impl password_state(me: WindowHooks, name: str, initial: str = "") -> StateId {
    state = me.lazy(
        "password:" + name, lambda -> StateId { return input_password(initial); }
    );
    return state.read().clone();
}

impl password_text(state: StateId) -> str {
    return str(input_password_text(state).as_str());
}

impl set_password(state: StateId, text: str) {
    input_set_password(state, text);
}

impl PasswordField(
    state: StateId,
    label: str,
    id: str = "",
    on_change: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_password(
                scene,
                state,
                id or label,
                label,
                disabled,
                render.guard(on_change),
                render.guard(on_submit),
            );
        },
    );
}

impl TextField(
    box: EditorId,
    label: str,
    id: str = "",
    help: str = "",
    error: str = "",
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_text_field(
                scene,
                box,
                id or label,
                label,
                help,
                error,
                disabled,
                render.guard(on_change),
            );
        },
    );
}

impl TextArea(
    box: EditorId,
    label: str,
    id: str = "",
    placeholder: str = "",
    rows: int = 4,
    on_change: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    disabled: bool = False,
    spellcheck: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_text_area(
                scene,
                box,
                id or label,
                label,
                placeholder or label,
                rows,
                disabled,
                spellcheck,
                render.guard(on_change),
                render.guard(on_submit),
            );
        },
    );
}

impl number_state(me: WindowHooks, name: str, initial: float | None = None) -> StateId {
    state = me.lazy(
        "number:" + name,
        lambda -> StateId {
            if initial is None {
                return input_number(False, 0.0);
            }
            return input_number(True, initial);
        },
    );
    return state.read().clone();
}

impl number_value(state: StateId) -> float | None {
    value = input_number_value(state);
    if value.is_none() {
        return None;
    }
    return value.unwrap();
}

impl set_number(state: StateId, value: float | None) {
    if value is None {
        input_set_number(state, False, 0.0);
    } else {
        input_set_number(state, True, value);
    }
}

impl NumberField(
    state: StateId,
    label: str,
    id: str = "",
    min: float | None = None,
    max: float | None = None,
    step: float = 1.0,
    decimals: int | None = None,
    stepper: bool = False,
    prefix: str = "",
    suffix: str = "",
    on_change: Callable[[], None] = nothing,
    on_commit: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            spec = NumberSpec.new(step, stepper, disabled);
            if min is not None {
                spec.min(min);
            }
            if max is not None {
                spec.max(max);
            }
            if decimals is not None {
                spec.decimals(decimals);
            }
            spec.affixes(prefix, suffix);
            return scene_number(
                scene,
                state,
                id or label,
                label,
                spec,
                render.guard(on_change),
                render.guard(on_commit),
            );
        },
    );
}

impl date_state(me: WindowHooks, name: str, initial: str = "") -> StateId {
    state = me.lazy("date:" + name, lambda -> StateId { return input_date(initial); });
    return state.read().clone();
}

impl date_text(state: StateId) -> str {
    return str(input_date_text(state).as_str());
}

impl set_date(state: StateId, value: str) -> bool {
    return input_set_date(state, value);
}

impl DateField(
    state: StateId,
    label: str,
    id: str = "",
    min: str = "",
    max: str = "",
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
    on_commit: Callable[[], None] = nothing,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_date(
                scene,
                state,
                id or label,
                label,
                min,
                max,
                disabled,
                render.guard(on_change),
                render.guard(on_commit),
            );
        },
    );
}

impl time_state(me: WindowHooks, name: str, initial: str = "") -> StateId {
    state = me.lazy("time:" + name, lambda -> StateId { return input_time(initial); });
    return state.read().clone();
}

impl time_text(state: StateId) -> str {
    return str(input_time_text(state).as_str());
}

impl set_time(state: StateId, value: str) -> bool {
    return input_set_time(state, value);
}

impl TimeField(
    state: StateId,
    label: str,
    id: str = "",
    hour_12: bool = False,
    seconds: bool = False,
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
    on_commit: Callable[[], None] = nothing,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_time(
                scene,
                state,
                id or label,
                label,
                hour_12,
                seconds,
                disabled,
                render.guard(on_change),
                render.guard(on_commit),
            );
        },
    );
}

impl date_time_state(me: WindowHooks, name: str, initial: str = "") -> StateId {
    state = me.lazy(
        "date-time:" + name, lambda -> StateId { return input_date_time(initial); }
    );
    return state.read().clone();
}

impl date_time_text(state: StateId) -> str {
    return str(input_date_time_text(state).as_str());
}

impl set_date_time(state: StateId, value: str) -> bool {
    return input_set_date_time(state, value);
}

impl DateTimeField(
    state: StateId,
    label: str,
    id: str = "",
    hour_12: bool = False,
    seconds: bool = False,
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
    on_commit: Callable[[], None] = nothing,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_date_time(
                scene,
                state,
                id or label,
                label,
                hour_12,
                seconds,
                disabled,
                render.guard(on_change),
                render.guard(on_commit),
            );
        },
    );
}

impl picker_state(
    me: WindowHooks, name: str, initial: str = "", range: bool = False
) -> StateId {
    state = me.lazy(
        "picker:" + name, lambda -> StateId { return input_picker(initial, range); }
    );
    return state.read().clone();
}

impl picker_text(state: StateId) -> str {
    return str(input_picker_text(state).as_str());
}

impl DatePicker(
    state: StateId,
    id: str = "date-picker",
    min: str = "",
    max: str = "",
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_date_picker(
                scene, state, id, min, max, disabled, render.guard(on_change)
            );
        },
    );
}

impl FindBar(
    query: EditorId,
    id: str = "find",
    active: int = -1,
    total: int = 0,
    on_change: Callable[[], None] = nothing,
    on_step: Callable[[bool], None] = ignore_flag,
    on_close: Callable[[], None] = nothing,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_find_bar(
                scene,
                query,
                id,
                active,
                total,
                render.guard(on_change),
                render.guard1(on_step),
                render.guard(on_close),
            );
        },
    );
}

impl pad_state(me: WindowHooks, name: str, initial: str = "") -> StateId {
    state = me.lazy("pad:" + name, lambda -> StateId { return input_pad(initial); });
    return state.read().clone();
}

impl pad_value(state: StateId) -> str {
    return str(input_pad_value(state).as_str());
}

impl set_pad(state: StateId, value: str) {
    input_set_pad(state, value);
}

impl NumberPad(
    state: StateId,
    id: str = "pad",
    max_len: int = 0,
    decimal: bool = False,
    action: str = "",
    on_change: Callable[[], None] = nothing,
    on_complete: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_number_pad(
                scene,
                state,
                id,
                max_len,
                decimal,
                action,
                disabled,
                render.guard(on_change),
                render.guard(on_complete),
                render.guard(on_submit),
            );
        },
    );
}

impl combobox_state(me: WindowHooks, name: str) -> StateId {
    state = me.lazy("combobox:" + name, lambda -> StateId { return input_combobox(); });
    return state.read().clone();
}

impl combobox_query(state: StateId) -> str {
    return str(input_combobox_query(state).as_str());
}

impl combobox_open(state: StateId) -> bool {
    return input_combobox_open(state);
}

impl Combobox(
    state: StateId,
    label: str,
    options: list[ComboOption],
    on_choose: Callable[[str], None],
    current: str = "",
    id: str = "",
    placeholder: str = "",
    on_search: Callable[[str], None] = ignore_text,
    disabled: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            data = ComboData.new();
            for option in options {
                data.add(option.id, option.label, option.detail, option.disabled);
            }
            return scene_combobox(
                scene,
                state,
                id or label,
                label,
                data,
                current,
                placeholder or label,
                disabled,
                render.guard1(on_choose),
                render.guard1(on_search),
            );
        },
    );
}

impl shortcut_state(me: WindowHooks, name: str, initial: str = "") -> StateId {
    state = me.lazy(
        "shortcut:" + name, lambda -> StateId { return input_shortcut(initial); }
    );
    return state.read().clone();
}

impl shortcut_text(state: StateId) -> str {
    return str(input_shortcut_text(state).as_str());
}

impl set_shortcut(state: StateId, chord: str) {
    input_set_shortcut(state, chord);
}

impl ShortcutRecorder(
    state: StateId,
    label: str,
    id: str = "",
    on_change: Callable[[str], None] = ignore_text,
    allow_unmodified: bool = False,
    disabled: bool = False,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_shortcut(
                scene,
                state,
                id or label,
                label,
                allow_unmodified,
                disabled,
                render.guard1(on_change),
            );
        },
    );
}

impl table_state(me: WindowHooks, name: str, multi: bool = False) -> StateId {
    state = me.lazy(
        "table:" + name, lambda -> StateId { return input_table(name, multi); }
    );
    return state.read().clone();
}

impl table_selected(state: StateId) -> list[str] {
    rows = str(input_table_selected(state).as_str());
    return rows.split("\n") if rows else [];
}

impl table_cursor(state: StateId) -> str {
    return str(input_table_cursor(state).as_str());
}

impl table_sort_column(state: StateId) -> str {
    return str(input_table_sort_column(state).as_str());
}

impl table_sort_ascending(state: StateId) -> bool {
    return input_table_sort_ascending(state);
}

impl table_select(state: StateId, row: str) {
    input_table_select(state, row);
}

impl table_clear_selection(state: StateId) {
    input_table_clear_selection(state);
}

impl Table(
    state: StateId,
    columns: list[TableColumn],
    rows: list[TableRow],
    height: float = 0.0,
    zebra: bool = False,
    on_select: Callable[[str], None] = ignore_text,
    on_sort: Callable[[str, bool], None] = ignore_sort,
    on_open: Callable[[str], None] = ignore_text,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            data = TableData.new();
            for column in columns {
                data.column(
                    column.id,
                    column.title,
                    column.width,
                    column.sortable,
                    column.numeric,
                );
            }
            for row in rows {
                data.row(row.id);
                for cell in row.cells {
                    data.cell(cell);
                }
            }
            return scene_table(
                scene,
                state,
                data,
                f32(height),
                zebra,
                render.guard1(on_select),
                render.guard2(on_sort),
                render.guard1(on_open),
            );
        },
    );
}

impl tree_state(me: WindowHooks, name: str, multi: bool = False) -> StateId {
    state = me.lazy(
        "tree:" + name, lambda -> StateId { return input_tree(name, multi); }
    );
    return state.read().clone();
}

impl tree_selected(state: StateId) -> list[str] {
    nodes = str(input_tree_selected(state).as_str());
    return nodes.split("\n") if nodes else [];
}

impl tree_is_expanded(state: StateId, item: str) -> bool {
    return input_tree_is_expanded(state, item);
}

impl tree_set_expanded(state: StateId, item: str, open: bool) {
    input_tree_set_expanded(state, item, open);
}

impl tree_select(state: StateId, item: str) {
    input_tree_select(state, item);
}

impl Tree(
    state: StateId,
    nodes: list[TreeNode],
    height: float = 0.0,
    on_select: Callable[[str], None] = ignore_text,
    on_open: Callable[[str], None] = ignore_text,
    on_toggle: Callable[[str, bool], None] = ignore_toggle,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            data = TreeData.new();
            for item in nodes {
                data.add(item.parent, item.id, item.label, item.branch, item.open);
            }
            return scene_tree(
                scene,
                state,
                data,
                f32(height),
                render.guard1(on_select),
                render.guard1(on_open),
                render.guard2(on_toggle),
            );
        },
    );
}

impl grid_state(me: WindowHooks, name: str) -> StateId {
    state = me.lazy("grid:" + name, lambda -> StateId { return input_grid(name); });
    return state.read().clone();
}

impl grid_editing(state: StateId) -> bool {
    return input_grid_editing(state);
}

impl EditableGrid(
    state: StateId,
    columns: list[GridColumn],
    rows: list[TableRow],
    height: float = 0.0,
    on_edit: Callable[[str, str, str], None] = ignore_edit,
    on_sort: Callable[[str, int], None] = ignore_grid_sort,
    on_select: Callable[[str, str], None] = ignore_cell,
) -> View {
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            data = GridData.new();
            for column in columns {
                data.column(
                    column.id,
                    column.title,
                    column.width,
                    column.editable,
                    column.sortable,
                    column.numeric,
                );
            }
            for row in rows {
                data.row(row.id);
                for cell in row.cells {
                    data.cell(cell);
                }
            }
            return scene_grid(
                scene,
                state,
                data,
                f32(height),
                render.guard3(on_edit),
                render.guard2(on_sort),
                render.guard2(on_select),
            );
        },
    );
}

impl draft_writer(
    me: WindowHooks,
    key: str,
    now: str,
    model_text: Callable[[], str],
    reload: Callable[[str], None],
    write: Callable[[str], None],
) -> Callable[[str], None] {
    sync = me.lazy(
        key, lambda -> DraftSync { return DraftSync(model_text=now); }
    ).read();
    if now != sync.model_text {
        sync.model_text = now;
        reload(now);
    }
    return lambda (text: str) {
        write(text);
        sync.model_text = model_text();
    };
}

impl draft_slot(
    me: WindowHooks, key: str, now: str, make: Callable[[str], StateId]
) -> DraftSlot {
    return me.lazy(
        key + ":state", lambda -> DraftSlot { return DraftSlot(state=make(now)); }
    ).read();
}

impl bound_text(me: WindowHooks, name: str, value: Binding[str]) -> BoundText {
    get = value.get;
    now = get();
    box = me.text_box("bound:" + name, now);
    target = box.clone();
    write = draft_writer(
        me,
        "bound-text:" + name,
        now,
        get,
        lambda (text: str) { set_text(target, text); },
        value.put,
    );
    edited = box.clone();
    return BoundText(box=box, on_change=lambda { write(text_of(edited)); });
}

impl bound_number(
    me: WindowHooks, name: str, value: Binding[float | None]
) -> BoundNumber {
    get = value.get;
    now = get();
    state = number_state(me, "bound:" + name, now);
    seen = me.lazy(
        "bound-number:" + name,
        lambda -> Seen[float | None] { return Seen[float | None](value=now); },
    ).read();
    if now != seen.value {
        seen.value = now;
        set_number(state, now);
    }
    edited = state.clone();
    return BoundNumber(
        state=state,
        on_change=lambda {
            put = value.put;
            put(number_value(edited));
            seen.value = get();
        },
    );
}

impl bound_password(me: WindowHooks, name: str, value: Binding[str]) -> BoundField {
    get = value.get;
    now = get();
    state = password_state(me, "bound:" + name, now);
    target = state.clone();
    write = draft_writer(
        me,
        "bound-password:" + name,
        now,
        get,
        lambda (text: str) { set_password(target, text); },
        value.put,
    );
    edited = state.clone();
    return BoundField(state=state, on_change=lambda { write(password_text(edited)); });
}

impl temporal_field(
    me: WindowHooks,
    key: str,
    state: StateId,
    now: str,
    model_text: Callable[[], str],
    set_field: Callable[[StateId, str], bool],
    field_text: Callable[[StateId], str],
    is_partial: Callable[[StateId], bool],
    write: Callable[[str], None],
) -> BoundTemporal {
    target = state.clone();
    commit = draft_writer(
        me, key, now, model_text, lambda (text: str) { set_field(target, text); }, write
    );
    edited = state.clone();
    left = state.clone();
    return BoundTemporal(
        state=state,
        on_change=lambda {
            if not is_partial(edited) {
                commit(field_text(edited));
            }
        },
        on_commit=lambda {
            if field_text(left) == "" and not is_partial(left) and model_text() != "" {
                commit("");
            }
        },
    );
}

impl bound_date(
    me: WindowHooks, name: str, value: Binding[CalendarDate | None]
) -> BoundTemporal {
    get = value.get;
    current = lambda -> str {
        model = get();
        return "" if model is None else model.format();
    };
    now = current();
    return temporal_field(
        me,
        "bound-date:" + name,
        date_state(me, "bound:" + name, now),
        now,
        current,
        set_date,
        date_text,
        lambda (state: StateId) -> bool { return input_date_partial(state); },
        lambda (text: str) {
            put = value.put;
            put(None if text == "" else parse_date(text));
        },
    );
}

impl bound_time(
    me: WindowHooks, name: str, value: Binding[ClockTime | None]
) -> BoundTemporal {
    get = value.get;
    current = lambda -> str {
        model = get();
        return "" if model is None else model.format();
    };
    now = current();
    return temporal_field(
        me,
        "bound-time:" + name,
        time_state(me, "bound:" + name, now),
        now,
        current,
        set_time,
        time_text,
        lambda (state: StateId) -> bool { return input_time_partial(state); },
        lambda (text: str) {
            put = value.put;
            put(None if text == "" else parse_time(text));
        },
    );
}

impl bound_date_time(
    me: WindowHooks, name: str, value: Binding[CalendarDateTime | None]
) -> BoundTemporal {
    get = value.get;
    current = lambda -> str {
        model = get();
        return "" if model is None else model.format();
    };
    now = current();
    return temporal_field(
        me,
        "bound-date-time:" + name,
        date_time_state(me, "bound:" + name, now),
        now,
        current,
        set_date_time,
        date_time_text,
        lambda (state: StateId) -> bool { return input_date_time_partial(state); },
        lambda (text: str) {
            put = value.put;
            put(None if text == "" else parse_date_time(text));
        },
    );
}

impl bound_pad(me: WindowHooks, name: str, value: Binding[str]) -> BoundField {
    get = value.get;
    now = get();
    state = pad_state(me, "bound:" + name, now);
    target = state.clone();
    write = draft_writer(
        me,
        "bound-pad:" + name,
        now,
        get,
        lambda (text: str) { set_pad(target, text); },
        value.put,
    );
    edited = state.clone();
    return BoundField(state=state, on_change=lambda { write(pad_value(edited)); });
}

impl bound_picker(
    me: WindowHooks, name: str, value: Binding[CalendarDate | None]
) -> BoundField {
    get = value.get;
    current = lambda -> str {
        model = get();
        return "" if model is None else model.format();
    };
    now = current();
    make = lambda (text: str) -> StateId { return input_picker(text, False); };
    slot = draft_slot(me, "bound-picker:" + name, now, make);
    write = draft_writer(
        me,
        "bound-picker:" + name,
        now,
        current,
        lambda (text: str) { slot.state = make(text); },
        lambda (text: str) {
            put = value.put;
            put(None if text == "" else parse_date(text));
        },
    );
    edited = slot.state.clone();
    return BoundField(
        state=slot.state.clone(), on_change=lambda { write(picker_text(edited)); }
    );
}

impl bound_range_picker(
    me: WindowHooks, name: str, value: Binding[CalendarRange | None]
) -> BoundField {
    get = value.get;
    current = lambda -> str {
        model = get();
        return "" if model is None else model.format();
    };
    now = current();
    make = lambda (text: str) -> StateId { return input_picker(text, True); };
    slot = draft_slot(me, "bound-range-picker:" + name, now, make);
    write = draft_writer(
        me,
        "bound-range-picker:" + name,
        now,
        current,
        lambda (text: str) { slot.state = make(text); },
        lambda (text: str) {
            put = value.put;
            put(None if text == "" else parse_range(text));
        },
    );
    edited = slot.state.clone();
    return BoundField(
        state=slot.state.clone(), on_change=lambda { write(picker_text(edited)); }
    );
}

impl bound_shortcut(
    me: WindowHooks, name: str, value: Binding[KeyChord | None]
) -> BoundValue {
    get = value.get;
    current = lambda -> str {
        model = get();
        return "" if model is None else model.format();
    };
    now = current();
    state = shortcut_state(me, "bound:" + name, now);
    target = state.clone();
    write = draft_writer(
        me,
        "bound-shortcut:" + name,
        now,
        current,
        lambda (text: str) { set_shortcut(target, text); },
        lambda (text: str) {
            put = value.put;
            put(None if text == "" else KeyChord(chord=text));
        },
    );
    return BoundValue(state=state, on_change=write);
}

impl bound_color(me: WindowHooks, name: str, value: Binding[HexColor]) -> BoundValue {
    get = value.get;
    current = lambda -> str {
        model = get();
        return model.format();
    };
    now = current();
    state = color_state(me, "bound:" + name, now);
    target = state.clone();
    write = draft_writer(
        me,
        "bound-color:" + name,
        now,
        current,
        lambda (text: str) { set_color(target, text); },
        lambda (text: str) {
            put = value.put;
            put(HexColor(code=text));
        },
    );
    return BoundValue(state=state, on_change=write);
}

impl bound_date_wheel(
    me: WindowHooks, name: str, value: Binding[CalendarDate]
) -> BoundValue {
    get = value.get;
    current = lambda -> str {
        model = get();
        return model.format();
    };
    now = current();
    make = lambda (text: str) -> StateId {
        date = parse_date(text);
        return widget_date_state(date.year, date.month, date.day);
    };
    slot = draft_slot(me, "bound-date-wheel:" + name, now, make);
    write = draft_writer(
        me,
        "bound-date-wheel:" + name,
        now,
        current,
        lambda (text: str) { slot.state = make(text); },
        lambda (text: str) {
            put = value.put;
            put(parse_date(text));
        },
    );
    return BoundValue(state=slot.state.clone(), on_change=write);
}

impl bound_time_wheel(
    me: WindowHooks, name: str, value: Binding[ClockTime]
) -> BoundValue {
    get = value.get;
    current = lambda -> str {
        model = get();
        if model.second != 0 {
            raise ValueError(f"a time wheel has no seconds: {model.format()}");
        }
        return model.format();
    };
    now = current();
    make = lambda (text: str) -> StateId {
        time = parse_time(text);
        return widget_time_state(time.hour, time.minute);
    };
    slot = draft_slot(me, "bound-time-wheel:" + name, now, make);
    write = draft_writer(
        me,
        "bound-time-wheel:" + name,
        now,
        current,
        lambda (text: str) { slot.state = make(text); },
        lambda (text: str) {
            put = value.put;
            put(parse_time(text));
        },
    );
    return BoundValue(state=slot.state.clone(), on_change=write);
}

impl BoundCombobox(
    state: StateId,
    label: str,
    options: list[ComboOption],
    value: Binding[str],
    id: str = "",
    placeholder: str = "",
    on_search: Callable[[str], None] = ignore_text,
    disabled: bool = False,
) -> View {
    get = value.get;
    return Combobox(
        state,
        label,
        options,
        value.put,
        current=get(),
        id=id,
        placeholder=placeholder,
        on_search=on_search,
        disabled=disabled,
    );
}

impl BoundTable(
    state: StateId,
    columns: list[TableColumn],
    rows: list[TableRow],
    value: Binding[str],
    height: float = 0.0,
    zebra: bool = False,
    on_sort: Callable[[str, bool], None] = ignore_sort,
    on_open: Callable[[str], None] = ignore_text,
) -> View {
    table = Table(
        state,
        columns,
        rows,
        height=height,
        zebra=zebra,
        on_select=value.put,
        on_sort=on_sort,
        on_open=on_open,
    );
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            get = value.get;
            now = get();
            selected = table_selected(state);
            if now == "" {
                if selected {
                    table_clear_selection(state);
                }
            } elif selected != [now] {
                table_select(state, now);
            }
            return table.place(scene, render);
        },
    );
}

impl BoundTree(
    state: StateId,
    nodes: list[TreeNode],
    value: Binding[str],
    height: float = 0.0,
    on_open: Callable[[str], None] = ignore_text,
    on_toggle: Callable[[str, bool], None] = ignore_toggle,
) -> View {
    tree = Tree(
        state,
        nodes,
        height=height,
        on_select=value.put,
        on_open=on_open,
        on_toggle=on_toggle,
    );
    return SceneView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            placed = tree.place(scene, render);
            get = value.get;
            now = get();
            selected = tree_selected(state);
            if now == "" {
                for item in selected {
                    input_tree_unselect(state, item);
                }
            } elif selected != [now] {
                tree_select(state, now);
            }
            return placed;
        },
    );
}

impl with_cell(
    columns: list[GridColumn], rows: list[TableRow], row: str, column: str, text: str
) -> list[TableRow] {
    at = -1;
    for i in range(len(columns)) {
        if columns[i].id == column {
            at = i;
        }
    }
    if at < 0 {
        return rows;
    }
    changed: list[TableRow] = [];
    for held in rows {
        if held.id != row {
            changed.append(held);
            continue;
        }
        cells = list(held.cells);
        while len(cells) <= at {
            cells.append("");
        }
        cells[at] = text;
        changed.append(TableRow(id=held.id, cells=cells));
    }
    return changed;
}

impl BoundGrid(
    state: StateId,
    columns: list[GridColumn],
    value: Binding[list[TableRow]],
    height: float = 0.0,
    on_sort: Callable[[str, int], None] = ignore_grid_sort,
    on_select: Callable[[str, str], None] = ignore_cell,
) -> View {
    get = value.get;
    return EditableGrid(
        state,
        columns,
        get(),
        height=height,
        on_edit=lambda (row: str, column: str, text: str) {
            put = value.put;
            put(with_cell(columns, get(), row, column, text));
        },
        on_sort=on_sort,
        on_select=on_select,
    );
}
