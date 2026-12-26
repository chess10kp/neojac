"""Fields, pickers, tables, trees, grids and logs, whose state Rune edits."""

import from stdjac { Binding }

obj SceneView(View) {
    has build: Callable[[ComponentScene, Render], ComponentScene];

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj ComboOption {
    has id: str,
        label: str,
        detail: str = "",
        disabled: bool = False;
}

obj TableColumn {
    has id: str,
        title: str,
        width: float = 0.0,
        sortable: bool = False,
        numeric: bool = False;
}

obj GridColumn {
    has id: str,
        title: str,
        width: float = 0.0,
        editable: bool = True,
        sortable: bool = False,
        numeric: bool = False;
}

obj TableRow {
    has id: str,
        cells: list[str];
}

obj TreeNode {
    has id: str,
        label: str,
        parent: str = "",
        branch: bool = False,
        open: bool = False;
}

def:priv ignore_text(value: str);

def:priv ignore_flag(value: bool);

def:priv ignore_cell(row: str, column: str);

def:priv ignore_edit(row: str, column: str, value: str);

def:priv ignore_sort(column: str, ascending: bool);

def:priv ignore_grid_sort(column: str, direction: int);

def:priv ignore_toggle(item: str, open: bool);

def password_state(me: WindowHooks, name: str, initial: str = "") -> StateId;

def password_text(state: StateId) -> str;

def set_password(state: StateId, text: str);

def PasswordField(
    state: StateId,
    label: str,
    id: str = "",
    on_change: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View;

def TextField(
    box: EditorId,
    label: str,
    id: str = "",
    help: str = "",
    error: str = "",
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View;

def TextArea(
    box: EditorId,
    label: str,
    id: str = "",
    placeholder: str = "",
    rows: int = 4,
    on_change: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    disabled: bool = False,
    spellcheck: bool = False,
) -> View;

def number_state(me: WindowHooks, name: str, initial: float | None = None) -> StateId;

def number_value(state: StateId) -> float | None;

def set_number(state: StateId, value: float | None);

def NumberField(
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
) -> View;

def date_state(me: WindowHooks, name: str, initial: str = "") -> StateId;

def date_text(state: StateId) -> str;

def set_date(state: StateId, value: str) -> bool;

def DateField(
    state: StateId,
    label: str,
    id: str = "",
    min: str = "",
    max: str = "",
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
    on_commit: Callable[[], None] = nothing,
) -> View;

def time_state(me: WindowHooks, name: str, initial: str = "") -> StateId;

def time_text(state: StateId) -> str;

def set_time(state: StateId, value: str) -> bool;

def TimeField(
    state: StateId,
    label: str,
    id: str = "",
    hour_12: bool = False,
    seconds: bool = False,
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
    on_commit: Callable[[], None] = nothing,
) -> View;

def date_time_state(me: WindowHooks, name: str, initial: str = "") -> StateId;

def date_time_text(state: StateId) -> str;

def set_date_time(state: StateId, value: str) -> bool;

def DateTimeField(
    state: StateId,
    label: str,
    id: str = "",
    hour_12: bool = False,
    seconds: bool = False,
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
    on_commit: Callable[[], None] = nothing,
) -> View;

def picker_state(
    me: WindowHooks, name: str, initial: str = "", range: bool = False
) -> StateId;

def picker_text(state: StateId) -> str;

def DatePicker(
    state: StateId,
    id: str = "date-picker",
    min: str = "",
    max: str = "",
    on_change: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View;

def FindBar(
    query: EditorId,
    id: str = "find",
    active: int = -1,
    total: int = 0,
    on_change: Callable[[], None] = nothing,
    on_step: Callable[[bool], None] = ignore_flag,
    on_close: Callable[[], None] = nothing,
) -> View;

def pad_state(me: WindowHooks, name: str, initial: str = "") -> StateId;

def pad_value(state: StateId) -> str;

def set_pad(state: StateId, value: str);

def NumberPad(
    state: StateId,
    id: str = "pad",
    max_len: int = 0,
    decimal: bool = False,
    action: str = "",
    on_change: Callable[[], None] = nothing,
    on_complete: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    disabled: bool = False,
) -> View;

def combobox_state(me: WindowHooks, name: str) -> StateId;

def combobox_query(state: StateId) -> str;

def combobox_open(state: StateId) -> bool;

def Combobox(
    state: StateId,
    label: str,
    options: list[ComboOption],
    on_choose: Callable[[str], None],
    current: str = "",
    id: str = "",
    placeholder: str = "",
    on_search: Callable[[str], None] = ignore_text,
    disabled: bool = False,
) -> View;

def shortcut_state(me: WindowHooks, name: str, initial: str = "") -> StateId;

def shortcut_text(state: StateId) -> str;

def set_shortcut(state: StateId, chord: str);

def ShortcutRecorder(
    state: StateId,
    label: str,
    id: str = "",
    on_change: Callable[[str], None] = ignore_text,
    allow_unmodified: bool = False,
    disabled: bool = False,
) -> View;

def table_state(me: WindowHooks, name: str, multi: bool = False) -> StateId;

def table_selected(state: StateId) -> list[str];

def table_cursor(state: StateId) -> str;

def table_sort_column(state: StateId) -> str;

def table_sort_ascending(state: StateId) -> bool;

def table_select(state: StateId, row: str);

def table_clear_selection(state: StateId);

def Table(
    state: StateId,
    columns: list[TableColumn],
    rows: list[TableRow],
    height: float = 0.0,
    zebra: bool = False,
    on_select: Callable[[str], None] = ignore_text,
    on_sort: Callable[[str, bool], None] = ignore_sort,
    on_open: Callable[[str], None] = ignore_text,
) -> View;

def tree_state(me: WindowHooks, name: str, multi: bool = False) -> StateId;

def tree_selected(state: StateId) -> list[str];

def tree_is_expanded(state: StateId, item: str) -> bool;

def tree_set_expanded(state: StateId, item: str, open: bool);

def tree_select(state: StateId, item: str);

def Tree(
    state: StateId,
    nodes: list[TreeNode],
    height: float = 0.0,
    on_select: Callable[[str], None] = ignore_text,
    on_open: Callable[[str], None] = ignore_text,
    on_toggle: Callable[[str, bool], None] = ignore_toggle,
) -> View;

def grid_state(me: WindowHooks, name: str) -> StateId;

def grid_editing(state: StateId) -> bool;

def EditableGrid(
    state: StateId,
    columns: list[GridColumn],
    rows: list[TableRow],
    height: float = 0.0,
    on_edit: Callable[[str, str, str], None] = ignore_edit,
    on_sort: Callable[[str, int], None] = ignore_grid_sort,
    on_select: Callable[[str, str], None] = ignore_cell,
) -> View;

obj Seen[T] {
    has value: T;
}

obj BoundText {
    has box: EditorId,
        on_change: Callable[[], None];
}

obj BoundNumber {
    has state: StateId,
        on_change: Callable[[], None];
}

obj BoundField {
    has state: StateId,
        on_change: Callable[[], None];
}

obj BoundTemporal {
    has state: StateId,
        on_change: Callable[[], None],
        on_commit: Callable[[], None];
}

obj BoundValue {
    has state: StateId,
        on_change: Callable[[str], None];
}

obj DraftSync {
    has model_text: str;
}

obj DraftSlot {
    has state: StateId;
}

def bound_text(me: WindowHooks, name: str, value: Binding[str]) -> BoundText;

def bound_number(
    me: WindowHooks, name: str, value: Binding[float | None]
) -> BoundNumber;

def:priv draft_writer(
    me: WindowHooks,
    key: str,
    now: str,
    model_text: Callable[[], str],
    reload: Callable[[str], None],
    write: Callable[[str], None],
) -> Callable[[str], None];

def:priv draft_slot(
    me: WindowHooks, key: str, now: str, make: Callable[[str], StateId]
) -> DraftSlot;

def:priv temporal_field(
    me: WindowHooks,
    key: str,
    state: StateId,
    now: str,
    model_text: Callable[[], str],
    set_field: Callable[[StateId, str], bool],
    field_text: Callable[[StateId], str],
    is_partial: Callable[[StateId], bool],
    write: Callable[[str], None],
) -> BoundTemporal;

def bound_password(me: WindowHooks, name: str, value: Binding[str]) -> BoundField;

def bound_date(
    me: WindowHooks, name: str, value: Binding[CalendarDate | None]
) -> BoundTemporal;

def bound_time(
    me: WindowHooks, name: str, value: Binding[ClockTime | None]
) -> BoundTemporal;

def bound_date_time(
    me: WindowHooks, name: str, value: Binding[CalendarDateTime | None]
) -> BoundTemporal;

def bound_pad(me: WindowHooks, name: str, value: Binding[str]) -> BoundField;

def bound_picker(
    me: WindowHooks, name: str, value: Binding[CalendarDate | None]
) -> BoundField;

def bound_range_picker(
    me: WindowHooks, name: str, value: Binding[CalendarRange | None]
) -> BoundField;

def bound_shortcut(
    me: WindowHooks, name: str, value: Binding[KeyChord | None]
) -> BoundValue;

def bound_color(me: WindowHooks, name: str, value: Binding[HexColor]) -> BoundValue;

def bound_date_wheel(
    me: WindowHooks, name: str, value: Binding[CalendarDate]
) -> BoundValue;

def bound_time_wheel(
    me: WindowHooks, name: str, value: Binding[ClockTime]
) -> BoundValue;

def BoundCombobox(
    state: StateId,
    label: str,
    options: list[ComboOption],
    value: Binding[str],
    id: str = "",
    placeholder: str = "",
    on_search: Callable[[str], None] = ignore_text,
    disabled: bool = False,
) -> View;

def BoundTable(
    state: StateId,
    columns: list[TableColumn],
    rows: list[TableRow],
    value: Binding[str],
    height: float = 0.0,
    zebra: bool = False,
    on_sort: Callable[[str, bool], None] = ignore_sort,
    on_open: Callable[[str], None] = ignore_text,
) -> View;

def BoundTree(
    state: StateId,
    nodes: list[TreeNode],
    value: Binding[str],
    height: float = 0.0,
    on_open: Callable[[str], None] = ignore_text,
    on_toggle: Callable[[str, bool], None] = ignore_toggle,
) -> View;

def with_cell(
    columns: list[GridColumn], rows: list[TableRow], row: str, column: str, text: str
) -> list[TableRow];

def BoundGrid(
    state: StateId,
    columns: list[GridColumn],
    value: Binding[list[TableRow]],
    height: float = 0.0,
    on_sort: Callable[[str, int], None] = ignore_grid_sort,
    on_select: Callable[[str, str], None] = ignore_cell,
) -> View;
