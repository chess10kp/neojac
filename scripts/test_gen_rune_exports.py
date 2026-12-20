"""Tests of the generator that writes the Rune exports, on a small rustdoc JSON."""
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import gen_rune_exports as gen


def doc(items, root_items):
    """A rustdoc JSON with one root module; items maps id -> (kind, name, extra)."""
    index = {"0": {"name": "x", "visibility": "public", "inner": {"module": {"items": root_items}}}}
    paths = {}
    for ident, (kind, name, extra) in items.items():
        if kind == "use":
            index[str(ident)] = {"name": name, "visibility": "public", "inner": {"use": extra}}
        else:
            index[str(ident)] = {"name": name, "visibility": "public", "attrs": extra.get("attrs", []), "inner": {kind: {}}}
            paths[str(ident)] = {"kind": kind, "path": ["x", name]}
    return {"root": 0, "index": index, "paths": paths}


class ReachableTests(unittest.TestCase):
    def test_finds_items_in_public_modules_once_each_by_the_shortest_path(self):
        data = doc({1: ("struct", "Wide", {}), 2: ("module", "deep", {})}, [1, 2])
        data["index"]["2"]["inner"] = {"module": {"items": [3]}}
        data["index"]["3"] = {"name": "Wide", "visibility": "public", "inner": {"use": {"id": 1, "name": "Wide", "is_glob": False}}}
        found = gen.reachable(data)
        self.assertEqual([path for (path, kind), key in found], [["Wide"]])

    def test_skips_hidden_items_modules_and_traits_of_no_kind(self):
        data = doc({1: ("struct", "Shown", {}), 2: ("struct", "Quiet", {"attrs": ["#[doc(hidden)]"]})}, [1, 2])
        names = [path[-1] for (path, kind), key in gen.reachable(data)]
        self.assertEqual(names, ["Shown"])

    def test_a_glob_use_names_nothing_it_cannot_expand(self):
        data = doc({1: ("use", "x", {"id": 9, "name": "x", "is_glob": True})}, [1])
        self.assertEqual(gen.reachable(data), [])


class AliasTests(unittest.TestCase):
    def test_a_taken_name_takes_the_crate_prefix_then_the_module(self):
        self.assertEqual(gen.alias_for("State", "struct", "RuneKit", ["image_zoom"]), ["RuneKitState", "RuneKitImageZoomState"])
        self.assertEqual(gen.alias_for("col", "function", "Rune", []), ["rune_col", "rune_col"])
        self.assertEqual(gen.alias_for("LIMIT", "constant", "RuneKit", ["shell"]), ["RUNE_KIT_LIMIT", "RUNE_KIT_SHELL_LIMIT"])

    def test_camel_joins_words(self):
        self.assertEqual(gen.camel(["image_zoom", "math"]), "ImageZoomMath")


class BuildTests(unittest.TestCase):
    def test_a_clash_between_the_two_crates_is_aliased_and_the_output_is_sorted(self):
        rune = doc({1: ("struct", "Cell", {}), 2: ("function", "oklch", {})}, [1, 2])
        kit = doc({1: ("struct", "Cell", {})}, [1])
        for data, prefix in ((rune, "x"), (kit, "x")):
            for entry in data["paths"].values():
                entry["path"] = [prefix] + entry["path"][1:]
        lines = gen.build({"rune": rune, "rune_kit_core": kit})
        self.assertIn("pub use rune::Cell;", lines)
        self.assertIn("pub use rune_kit::Cell as RuneKitCell;", lines)
        self.assertIn("pub use rune::oklch;", lines)
        self.assertEqual(lines, sorted(lines))


if __name__ == "__main__":
    unittest.main()
