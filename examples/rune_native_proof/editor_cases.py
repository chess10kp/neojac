"""Report direct methods in the Rune Kit editor layout test."""
from model_cases import API, ROOT, coverage as matrix_coverage

MATRIX = ROOT / "editor_matrix.jac"
COMMON = set("new placeholder description trailing disabled".split())
EDIT = COMMON | set("label width read_only invalid state plain secure revealed spellcheck "
                    "reveal_caret_on_focus animate_edit_layout".split())
FLUENT = {
    "TextField": COMMON | set("hide_label ghost multiline copyable error".split()),
    "TextInput": EDIT | set("large height leading_icon_size auto_complete copy_button clear_button".split()),
    "TextArea": EDIT | set("rows scroll_bar wrap_anywhere auto_grow max_height line_home_end".split()),
}


def coverage(directory):
    report = matrix_coverage(directory, MATRIX, {}, FLUENT)
    if report["layouts"] != 11 or report["state_assertions"]:
        raise ValueError("unexpected editor layout count")
    return report
