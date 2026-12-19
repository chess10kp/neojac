"""Audit additional direct calls on typed window, handle and playground values."""
from model_cases import ROOT, coverage as matrix_coverage

MATRIX = ROOT / "window_api_matrix.jac"
FACTORIES = {"window_api_window": "WindowSpec", "window_api_playground": "Playground",
             "window_api_handle": "WindowHandle"}
FLUENT = {
    "WindowSpec": {"new", "from_app", "font_smoothing", "prewarm_effects", "playground",
                   "on_display_close", "boxed"},
    "Playground": {"new", "bar", "enabled", "shortcut"},
    "Taskbar": {"new", "progress"},
}


def coverage(directory):
    return matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
