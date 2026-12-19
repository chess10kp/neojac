"""Cached compiler unit plans must contain a single matching Linux Rune graph."""
from copy import deepcopy
from pathlib import Path
import unittest

from verify_package import PACKAGE, TARGET
from verify_package_plan import audit


class PlanTests(unittest.TestCase):
    def setUp(self):
        self.stage = Path("/stage")
        self.engine = Path("/engine")
        self.closure = {"native_features": [], "vendor_crates": {},
                        "rune_crates": {"rune-spell": {"version": "1", "features": ["hunspell"]}}}
        units = []
        packages = []
        for name, folder, kind in [
            ("rune_native_proof", self.stage / PACKAGE / "native", "rlib"),
            ("rune-spell", self.engine / "crates/rune-spell", "lib"),
        ]:
            packages.append({"id": name, "name": name, "source": None, "version": "1",
                             "manifest_path": str(folder / "Cargo.toml")})
            units.append({"pkg_id": name, "profile": {"name": "release"}, "mode": "build",
                          "platform": TARGET, "features": [], "dependencies": [],
                          "target": {"kind": [kind]}})
        self.units = units
        units[0]["dependencies"].append({"index": 1})
        self.plan = {"units": {"units": units, "version": 1, "roots": [0]},
                     "meta": {"packages": packages}}

    def check(self):
        return audit(self.plan, self.stage, self.engine, self.closure)

    def test_linux_features_from_units(self):
        self.assertEqual(self.check()["library_features"], {"rune-spell": []})
        self.units[1]["features"] = ["hunspell"]
        with self.assertRaisesRegex(ValueError, "Linux unit features"):
            self.check()

    def test_unreachable_library(self):
        self.units[0]["dependencies"].clear()
        with self.assertRaisesRegex(ValueError, "missing library"):
            self.check()

    def test_duplicate_library_unit(self):
        self.units.append(deepcopy(self.units[1]))
        self.units[0]["dependencies"].append({"index": 2})
        with self.assertRaisesRegex(ValueError, "duplicate library"):
            self.check()

    def test_wrong_profile(self):
        self.units[1]["profile"]["name"] = "dev"
        with self.assertRaisesRegex(ValueError, "unexpected library"):
            self.check()

    def test_negative_unit_index(self):
        self.units[0]["dependencies"][0]["index"] = -1
        with self.assertRaisesRegex(ValueError, "invalid unit index"):
            self.check()


if __name__ == "__main__":
    unittest.main()
