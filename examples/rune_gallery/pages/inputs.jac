"""The gallery's inputs page: every field, picker and data view, and what Jac reads."""

import from rune_api.ui {
    View,
    Style,
    Column,
    Row,
    Text,
    Button,
    TextBox,
    CodeEditor,
    use,
    text_of,
    set_text,
}

import from rune_api.inputs {
    ComboOption,
    TableColumn,
    GridColumn,
    TableRow,
    TreeNode,
    PasswordField,
    TextField,
    TextArea,
    NumberField,
    DateField,
    TimeField,
    DateTimeField,
    DatePicker,
    FindBar,
    NumberPad,
    Combobox,
    ShortcutRecorder,
    Table,
    Tree,
    EditableGrid,
    password_state,
    password_text,
    set_password,
    number_state,
    number_value,
    set_number,
    date_state,
    date_text,
    set_date,
    time_state,
    time_text,
    set_time,
    date_time_state,
    date_time_text,
    set_date_time,
    picker_state,
    picker_text,
    pad_state,
    pad_value,
    set_pad,
    combobox_state,
    combobox_query,
    shortcut_state,
    shortcut_text,
    set_shortcut,
    table_state,
    table_selected,
    table_cursor,
    table_select,
    table_clear_selection,
    table_sort_column,
    tree_state,
    tree_selected,
    tree_is_expanded,
    tree_set_expanded,
    grid_state,
    grid_editing,
}

glob split = Style(gap=12.0, grow=1.0),
     half = Style(width=470.0, gap=6.0),
     strip = Style(gap=6.0),
     code_box = Style(height=90.0),
     fruit: list[ComboOption] = [
         ComboOption(id="apple", label="Apple", detail="pome"),
         ComboOption(id="banana", label="Banana", detail="berry"),
         ComboOption(id="cherry", label="Cherry", detail="drupe"),
     ],
     people_columns: list[TableColumn] = [
         TableColumn(id="name", title="Name", sortable=True),
         TableColumn(id="age", title="Age", width=80.0, sortable=True, numeric=True),
     ],
     people: dict[str, int] = {"ann": 41, "bo": 23, "cy": 35},
     stock_columns: list[GridColumn] = [
         GridColumn(id="item", title="Item", editable=False),
         GridColumn(id="count", title="Count", width=90.0, numeric=True),
     ],
     files: list[TreeNode] = [
         TreeNode(id="src", label="src", branch=True),
         TreeNode(id="main", label="main.jac", parent="src"),
         TreeNode(id="util", label="util.jac", parent="src"),
         TreeNode(id="readme", label="README.md"),
     ];

def echo(id: str, content: str) -> View;

def TextFields -> View;

def Pickers -> View;

def DataViews -> View;

def inputs_page -> View;
