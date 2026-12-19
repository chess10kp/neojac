"""Audit typed navigation, virtual view and zoom probes."""
import json
import unittest

from model_cases import INVENTORY, analyze
from verify_workspace import TRACE
from workspace_cases import FACTORIES, FLUENT, MATRIX, typed_layouts


class WorkspaceCases(unittest.TestCase):
    def setUp(self):
        names = {r["name"]: r["path"] for r in json.loads(INVENTORY.read_text())["types"] if "name" in r}
        self.source = MATRIX.read_text()
        self.methods, self.layouts, self.states = analyze(self.source, names, FACTORIES, FLUENT)

    def test_generic_control_receivers(self):
        self.assertEqual(len(self.methods), 21)
        self.assertEqual(sum(map(len, self.methods.values())), 114)
        self.assertNotIn("rune_kit::TabStrip", self.methods)
        self.assertNotIn("rune_kit::shell::TabItem", self.methods)
        self.assertEqual(self.methods["rune_kit::Stage"], ["grows", "labels"])
        self.assertNotIn("rune::Stage", self.methods)
        self.assertNotIn("build", self.methods["rune_kit::Canvas"])
        self.assertIn("header", self.methods["rune_kit::Table"])
        for name in ("Tree", "Table", "diff::DiffView"):
            self.assertIn("build", self.methods["rune_kit::" + name])
            self.assertNotIn("new", self.methods["rune_kit::" + name])

    def test_virtual_views_and_transitions(self):
        self.assertEqual((self.layouts, self.states), (10, 21))
        self.assertEqual(typed_layouts(), 4)
        self.assertEqual(self.source.count("work_data()"), 4)
        self.assertLess(self.source.index("zoom.zoom_by("), self.source.index("zoom.fit("))
        self.assertLess(self.source.index("image.zoom_by("), self.source.index("image.reset("))
        self.assertEqual([line.split('"')[1] for line in self.source.splitlines()
                          if line.startswith("    print(")], TRACE)
