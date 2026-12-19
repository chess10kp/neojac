"""Direct calls on navigation, data views and zoom controls."""
import ast
import textwrap

from model_cases import ROOT, coverage as matrix_coverage

MATRIX = ROOT / "workspace_matrix.jac"
FACTORIES = {
    "work_tab": "WorkspaceTab", "work_editor": "WorkspaceTab", "work_strip": "El", "work_layers": "Vec<El>",
    "work_overflow": "TabOverflow", "work_icon": "IconButton", "work_segments": "SegmentedControl",
    "work_keys": "RuneKitKeybind", "work_recorder": "ShortcutRecorder", "work_choice": "Combobox",
    "work_table": "Table", "work_data": "WorkspaceData", "work_tree": "Tree",
    "work_review": "DiffView", "work_tx": "RuneTx",
    "work_zoom": "StageZoom", "work_canvas": "Canvas", "work_stage": "RuneKitStage",
}
FLUENT = {
    "TabDragState": {"new"},
    "WindowTitlebar": set("from_insets key height top_padding leading_padding trailing_padding "
                          "gap fill leading tabs trailing".split()),
    "SegmentedControl": set("label width fit segment_state trailing help shortcut description controls as_tabs".split()),
    "IconButton": set("variant control_size state disabled expanded label help shortcut".split()),
    "RuneKitKeybind": {"variant", "keep_case"},
    "Progress": {"new", "label", "show_value"},
    "ShortcutRecorder": {"label", "allow_unmodified", "width", "disabled"},
    "Combobox": set("label placeholder search_placeholder search_label empty_message width max_height "
                    "placement trigger disabled animate_filtering".split()),
    "Table": set("column zebra stick_bottom cursor_outline scroll_wide virtual_columns frozen_columns "
                 "virtual_overscan style name".split()),
    "TableColumn": {"new", "width", "flex", "sortable", "resizable"},
    "Tree": set("name right_to_left scroll_bar scroll_bar_styled style".split()),
    "DiffView": {"key", "fold_row", "scroll_bar", "scroll_bar_styled"},
    "Canvas": {"key", "label", "padding", "min_scale", "max_scale", "grows"},
    "RuneKitStage": {"grows", "labels"},
    "ZoomPan": {"new"},
}


def typed_layouts():
    """Find checks that use a state-aware frame in place of finite(tree)."""
    source = MATRIX.read_text().split("with entry {\n")[1][:-2]
    return sum(isinstance(stmt, ast.Expr) and isinstance(stmt.value, ast.Call)
               and isinstance(stmt.value.func, ast.Name) and stmt.value.func.id == "check"
               and isinstance(stmt.value.args[0], ast.Call)
               and isinstance(stmt.value.args[0].func, ast.Name)
               and stmt.value.args[0].func.id == "work_layout"
               for stmt in ast.parse(textwrap.dedent(source)).body)


def coverage(directory):
    report = matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
    count = typed_layouts()
    report["layouts"] += count
    report["state_assertions"] -= count
    return report
