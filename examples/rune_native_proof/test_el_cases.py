"""Audit typed element calls independently of the release build."""
import json
import unittest

from el_cases import FACTORIES, FLUENT, MATRIX
from model_cases import INVENTORY, analyze
from verify_el import TRACE


class ElementCases(unittest.TestCase):
    def setUp(self):
        names = {r["name"]: r["path"] for r in json.loads(INVENTORY.read_text())["types"]
                 if r["status"] in {"existing", "probe"}}
        self.source = MATRIX.read_text()
        self.methods, self.layouts, self.checks = analyze(self.source, names, FACTORIES, FLUENT)

    def test_only_direct_element_receivers(self):
        self.assertEqual(len(self.methods["rune::El"]), 80)
        self.assertTrue({"pin", "inline", "advance_in", "sequence", "live_text", "anchored",
                         "children", "hover_motion_within", "live_scale", "linear_gradient"}
                        <= set(self.methods["rune::El"]))
        for name in ("el_center", "el_cycle", "text", "is_none", "new", "image"):
            self.assertNotIn(name, self.methods["rune::El"])

    def test_nested_styling_receivers(self):
        self.assertEqual(self.methods["rune::InlineImage"], ["bleed", "new"])
        self.assertEqual(self.methods["rune::PillStyle"], ["bg", "fg", "new", "radius", "ring"])
        self.assertEqual(sum(len(v) for v in self.methods.values()), 100)

    def test_layout_and_completion_trace(self):
        self.assertEqual((self.layouts, self.checks), (46, 6))
        self.assertEqual([line.split('"')[1] for line in self.source.splitlines()
                          if line.startswith("    print(")], TRACE)


if __name__ == "__main__":
    unittest.main()
