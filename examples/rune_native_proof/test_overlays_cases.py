"""Check receiver accounting and layer assertions without building Rune."""
import ast
import json
import textwrap
import unittest

from model_cases import INVENTORY, analyze
from overlays_cases import FACTORIES, FLUENT, MATRIX, ROOT
from verify_overlays import TRACE


class OverlayCases(unittest.TestCase):
    def setUp(self):
        names = {r["name"]: r["path"] for r in json.loads(INVENTORY.read_text())["types"] if "name" in r}
        source = MATRIX.read_text()
        self.methods, self.layouts, self.assertions = analyze(source, names, FACTORIES, FLUENT)
        self.body = ast.parse(textwrap.dedent(source.split("with entry {\n")[1][:-2])).body

    def test_direct_receivers(self):
        self.assertEqual({name: len(m) for name, m in self.methods.items()}, {
            "rune::El": 1, "rune_kit::Kit": 1, "rune_kit::Dialog": 10, "rune_kit::Menu": 17,
            "rune_kit::MenuItem": 11, "rune_kit::Popover": 11, "rune_kit::HoverCard": 11,
            "rune_kit::Tooltip": 12, "rune_kit::TooltipStyle": 5, "rune_kit::Select": 14,
            "rune_kit::PopupList": 18, "rune_kit::PopupItem": 8})
        self.assertNotIn("new", self.methods["rune_kit::Select"])
        self.assertNotIn("new", self.methods["rune_kit::PopupList"])
        self.assertNotIn("item", self.methods["rune_kit::PopupList"])
        self.assertIn("build_list", self.methods["rune_kit::PopupList"])

    def test_release_coverage(self):
        release = json.loads((ROOT / "overlays-evidence.json").read_text())
        self.assertEqual(release["stdout"], TRACE)
        data = release["coverage"]
        self.assertEqual((data["layouts"], data["state_assertions"]),
                         (self.layouts, self.assertions))
        self.assertEqual(self.methods, {name: info["direct"]
                                        for name, info in data["families"].items()})

    def test_observed_layer_counts(self):
        self.assertEqual((self.layouts, self.assertions), (12, 13))
        expected = []
        trace = []
        for stmt in self.body:
            call = stmt.value
            if isinstance(call.func, ast.Name) and call.func.id == "print":
                trace.append(call.args[0].value)
            if isinstance(call.func, ast.Name) and call.func.id == "check":
                test = call.args[0]
                if isinstance(test, ast.Compare) and isinstance(test.left.func, ast.Name):
                    self.assertIsInstance(test.ops[0], ast.Eq)
                    self.assertEqual(test.left.func.id, "kit_layer_count")
                    expected.append((test.left.args[0].id, test.comparators[0].value))
        self.assertEqual(expected, [
            ("menu_layers", 1), ("context_layers", 2), ("dialogs", 0), ("dialogs", 2),
            ("details", 1), ("panels", 1), ("tips", 1), ("plain", 0), ("choices", 1),
            ("blocked", 0), ("popups", 1)])
        self.assertEqual(trace, TRACE)
