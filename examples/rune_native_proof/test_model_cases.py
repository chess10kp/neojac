"""Check receiver accounting and release stage validation without compiling."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from model_cases import INVENTORY, MATRIX, analyze
from verify_models import LOCK, TRACE, check_stage, digest, sources


def snippet(*lines):
    source = "\nwith entry {\n" + "".join(f"    {line};\n" for line in lines) + "}\n"
    return analyze(source, {"TreeModel": "tree", "TableState": "table"})


class ModelCases(unittest.TestCase):
    def test_only_direct_methods(self):
        actual = snippet("root = model_tree().multi_select(True)", "model_filter(root)",
                         'check(root.visible_row("foo").is_some(), "visible")',
                         'check(root.visible_row("bar").is_none(), "hidden")')
        self.assertEqual(actual, ({"tree": ["multi_select", "visible_row"]}, 0, 2))

    def test_reject_unknown_owner_or_changing_return(self):
        for line in ("other.clear()", "model_files().clear()", "TableState.new().sort().clear()"):
            with self.assertRaises(ValueError):
                snippet(line)

    def test_reject_short_circuits_shadowing_and_conditions(self):
        for line in ("check(True or model_tree().is_empty())",
                     "check(1 < 0 < model_tree().len())",
                     "check(model_tree().len() if False else 1)",
                     "root = TableState.new()"):
            with self.assertRaises(ValueError):
                snippet("root = model_tree()", line)

    def test_formatted_calls_and_embedded_semicolons(self):
        actual = snippet("root = model_tree().multi_select(\n        True,\n    )",
                         'check(\n        root.contains("x;y"),\n        "valid; label",\n    )')
        self.assertEqual(actual, ({"tree": ["contains", "multi_select"]}, 0, 1))
        with self.assertRaisesRegex(ValueError, "missing statement"):
            analyze("\nwith entry {\n    model_tree().clear()\n}\n", {"TreeModel": "tree"})

    def test_external_factories_and_fluent_methods(self):
        names = {"Editor": "rune::Editor", "TreeModel": "tree"}
        source = "\nwith entry {\n    editor = make_editor().configured();\n    editor.clear();\n}\n"
        actual = analyze(source, names, {"make_editor": "Editor"}, {"Editor": {"configured"}})
        self.assertEqual(actual, ({"rune::Editor": ["clear", "configured"]}, 0, 0))
        with self.assertRaisesRegex(ValueError, "unapproved factory"):
            analyze(source, names)
        with self.assertRaisesRegex(ValueError, "unapproved factory"):
            analyze(source.replace("make_editor", "model_tree"), names, {}, {})
        with self.assertRaisesRegex(ValueError, "unexpected receiver"):
            analyze(source.replace("make_editor().configured", "model_tree().multi_select"),
                    names, fluent={})

    def test_matrix_calls_and_trace(self):
        source = MATRIX.read_text()
        names = {r["name"]: r["path"] for r in json.loads(INVENTORY.read_text())["types"]
                 if "name" in r}
        methods, layouts, checks = analyze(source, names)
        self.assertEqual((layouts, checks), (2, 57))
        self.assertEqual(sum(len(v) for v in methods.values()), 101)
        self.assertIn("key", methods["rune_kit::FileTree"])
        self.assertIn("fold", methods["rune_kit::diff::FileDiff"])
        self.assertNotIn("rune_kit::diff::DiffState", methods)
        self.assertNotIn("build", methods["rune_kit::TreeItem"])
        self.assertNotIn("filter", methods["rune_kit::TreeModel"])
        self.assertEqual([line.split('"')[1] for line in source.splitlines()
                          if line.startswith("    print(")], TRACE)

    def test_stage_rejects_replaced_matrix(self):
        with TemporaryDirectory() as tmp:
            stage = Path(tmp)
            (stage / LOCK).parent.mkdir()
            (stage / LOCK).touch()
            (stage / "import_smoke.jac").touch()
            matrix = stage / MATRIX.name
            matrix.write_bytes(MATRIX.read_bytes())
            record = dict(staged_sha256=sources(stage), allowed_locks=[digest(stage / LOCK)],
                          matrix_sha256=digest(MATRIX))
            check_stage(stage, record)
            matrix.write_text("changed")
            with self.assertRaisesRegex(ValueError, "stale"):
                check_stage(stage, record)


if __name__ == "__main__":
    unittest.main()
