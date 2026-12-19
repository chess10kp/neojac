"""Count only Jac calls on the concrete headless runtime and pick policies."""
from model_cases import ROOT, coverage as matrix_coverage

MATRIX = ROOT / "runtime_matrix.jac"
FACTORIES = {
    "direct_runtime": "RuneRuntime",
    "runtime_gesture_target": "RuneRuntime",
    "runtime_inspection_target": "RuneRuntime",
    "runtime_motion_buffer": "MotionElementBuffer",
}
FLUENT = {"Pick": {"new"}}


def coverage(directory):
    report = matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
    if set(report["families"]) != {"rune::Runtime", "rune::Pick"}:
        raise ValueError("unexpected runtime receivers")
    return report
