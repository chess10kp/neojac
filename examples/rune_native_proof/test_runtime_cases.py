"""Direct runtime counts and source checks independent of a native build."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from model_cases import analyze
from runtime_cases import FACTORIES, FLUENT, MATRIX
from verify_models import LOCK, RUNTIME_TRACE, check_stage, digest, sources


class RuntimeCalls(unittest.TestCase):
    def test_factory_and_pick_receivers(self):
        names = {"RuneRuntime": "rune::Runtime", "Pick": "rune::Pick"}
        source = MATRIX.read_text()
        calls, layouts, checks = analyze(source, names, FACTORIES, FLUENT)
        self.assertEqual((layouts, checks), (0, 93))
        self.assertEqual(len(calls["rune::Runtime"]), 138)
        self.assertEqual(calls["rune::Pick"], ["drop_targets", "interactive", "new", "transparent"])
        self.assertTrue({"wheel_event", "magnify_event", "rotate_event", "drop_files",
                         "set_chrome_insets", "set_viewport", "paste_content", "accessibility_json",
                         "accessibility_action", "hidden_wake", "resolve_file_dialog_files"}
                        <= set(calls["rune::Runtime"]))
        for excluded in ("direct_runtime", "runtime_gesture_target", "runtime_presses",
                         "runtime_inspection_target", "runtime_material_matches", "set_languages",
                         "system_materials", "is_some", "is_none"):
            self.assertNotIn(excluded, calls["rune::Runtime"])
        self.assertEqual([line.split('"')[1] for line in source.splitlines()
                          if line.startswith("    print(")], RUNTIME_TRACE)

    def test_runtime_gate_rechecks_its_own_matrix(self):
        with TemporaryDirectory() as tmp:
            stage = Path(tmp)
            (stage / LOCK).parent.mkdir()
            (stage / LOCK).touch()
            (stage / "import_smoke.jac").touch()
            matrix = stage / MATRIX.name
            matrix.write_bytes(MATRIX.read_bytes())
            record = dict(staged_sha256=sources(stage), allowed_locks=[digest(stage / LOCK)],
                          matrix_sha256=digest(MATRIX))
            check_stage(stage, record, MATRIX)
            matrix.write_text("changed")
            with self.assertRaisesRegex(ValueError, "stale runtime_matrix.jac"):
                check_stage(stage, record, MATRIX)


if __name__ == "__main__":
    unittest.main()
