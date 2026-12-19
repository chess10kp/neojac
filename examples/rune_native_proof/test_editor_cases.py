"""Check the editor matrix against the recorded release without rustdoc."""
import json
import unittest

from editor_cases import FLUENT, MATRIX, ROOT
from model_cases import INVENTORY, analyze
from verify_models import EDITOR_TRACE


class EditorCases(unittest.TestCase):
    def test_editor_receivers(self):
        names = {r["name"]: r["path"] for r in json.loads(INVENTORY.read_text())["types"]
                 if "name" in r}
        methods, layouts, checks = analyze(MATRIX.read_text(), names, {}, FLUENT)
        self.assertEqual((layouts, checks), (11, 0))
        self.assertEqual({name: len(m) for name, m in methods.items()}, {
            "rune_kit::TextArea": 23, "rune_kit::TextInput": 23,
            "rune_kit::TextField": 11, "rune_kit::Kit": 1,
        })
        evidence = json.loads((ROOT / "editor-evidence.json").read_text())
        self.assertEqual(evidence["stdout"], EDITOR_TRACE)
        self.assertEqual(methods, {name: data["direct"]
                                   for name, data in evidence["coverage"]["families"].items()})

    def test_read_only_and_secure_builders(self):
        self.assertIn(".read_only(", MATRIX.read_text())
        self.assertIn(".secure()", MATRIX.read_text())
        self.assertIn(".auto_grow(", MATRIX.read_text())


if __name__ == "__main__":
    unittest.main()
