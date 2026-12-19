"""Audit prelaunch app matrix receivers without building the native host."""
import json
import unittest

from app_cases import FACTORIES, FLUENT, MATRIX
from model_cases import INVENTORY, analyze
from verify_app import TRACE


class AppCases(unittest.TestCase):
    def setUp(self):
        names = {r["name"]: r["path"] for r in json.loads(INVENTORY.read_text())["types"]
                 if "name" in r}
        self.source = MATRIX.read_text()
        self.methods, self.layouts, self.checks = analyze(self.source, names, FACTORIES, FLUENT)

    def test_builders_and_handles(self):
        self.assertEqual({name: len(m) for name, m in self.methods.items()}, {
            "rune::App": 47, "rune::AppHandle": 21, "rune::ConfiguredOverlay": 18,
            "rune::Env": 1, "rune::MenuItem": 9, "rune::OverlayHandle": 28, "rune::PointerInput": 3,
            "rune::Titlebar": 1, "rune::WindowOptions": 1,
            "rune::WindowSpec": 28,
        })
        self.assertIn("boxed", self.methods["rune::WindowSpec"])
        self.assertIn("request_keys", self.methods["rune::OverlayHandle"])
        self.assertFalse({"overlay", "run", "try_run"} & set(self.methods["rune::App"]))

    def test_trace_and_retirement(self):
        self.assertEqual((self.layouts, self.checks), (0, 19))
        self.assertLess(self.source.index("settings_retire(app)"), self.source.index("Availability.Unavailable"))
        self.assertEqual([line.split('"')[1] for line in self.source.splitlines()
                          if line.startswith("    print(")], TRACE)


if __name__ == "__main__":
    unittest.main()
