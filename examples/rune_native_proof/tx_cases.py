"""Count direct calls on a captured view context and an uncommitted input transaction."""
from model_cases import ROOT, coverage as matrix_coverage

MATRIX = ROOT / "tx_matrix.jac"
FACTORIES = {"tx_view": "RuneCx", "tx_empty": "RuneTx"}
FLUENT = {
    "HelpLook": set("system sit_on_line row_gap keycaps keycap_shape fill ink ring radius padding "
                    "font max_width gap margin delay skip_delay on_focus fade side arrow".split()),
    "ClipboardContent": {"new", "with_html", "with_rtf"},
}


def coverage(directory):
    return matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
