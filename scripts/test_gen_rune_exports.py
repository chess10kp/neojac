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


def nowhere(name):
    raise AssertionError(f"no other crate should be read, but {name} was")


class ReachableTests(unittest.TestCase):
    def test_finds_items_in_public_modules_once_each_by_the_shortest_path(self):
        data = doc({1: ("struct", "Wide", {}), 2: ("module", "deep", {})}, [1, 2])
        data["index"]["2"]["inner"] = {"module": {"items": [3]}}
        data["index"]["3"] = {"name": "Wide", "visibility": "public", "inner": {"use": {"id": 1, "name": "Wide", "is_glob": False}}}
        found = gen.reachable(data, nowhere)
        self.assertEqual([path for (path, kind), key in found], [["Wide"]])

    def test_skips_hidden_items_modules_and_traits_of_no_kind(self):
        data = doc({1: ("struct", "Shown", {}), 2: ("struct", "Quiet", {"attrs": ["#[doc(hidden)]"]})}, [1, 2])
        names = [path[-1] for (path, kind), key in gen.reachable(data, nowhere)]
        self.assertEqual(names, ["Shown"])

    def test_a_glob_use_of_something_that_is_not_a_module_names_nothing(self):
        data = doc({1: ("use", "x", {"id": 9, "name": "x", "is_glob": True})}, [1])
        self.assertEqual(gen.reachable(data, nowhere), [])

    def test_a_glob_use_is_followed_into_the_other_crate_by_the_path_it_has_here(self):
        other = doc({1: ("struct", "Thing", {}), 2: ("module", "m", {}), 4: ("function", "make", {})}, [2])
        other["index"]["2"]["inner"] = {"module": {"items": [1, 4]}}
        other["paths"]["2"] = {"kind": "module", "path": ["other", "m"]}
        other["paths"]["1"]["path"] = ["other", "m", "Thing"]
        other["paths"]["4"]["path"] = ["other", "m", "make"]
        data = doc({1: ("use", "m", {"id": 9, "name": "m", "is_glob": True})}, [1])
        data["paths"]["9"] = {"kind": "module", "path": ["other", "m"]}
        asked = []

        def crate(name):
            asked.append(name)
            return other

        found = gen.reachable(data, crate)
        self.assertEqual(sorted((path, kind) for (path, kind), key in found), [(["Thing"], "struct"), (["make"], "function")])
        self.assertEqual(asked, ["other"])

    def test_a_glob_under_a_module_keeps_the_module_in_the_path(self):
        other = doc({1: ("struct", "Thing", {})}, [1])
        other["index"]["0"]["inner"] = {"module": {"items": [1]}}
        data = doc({1: ("module", "inner", {}), 2: ("use", "other", {"id": 9, "name": "other", "is_glob": True})}, [1])
        data["index"]["1"]["inner"] = {"module": {"items": [2]}}
        data["paths"]["9"] = {"kind": "module", "path": ["other"]}
        found = gen.reachable(data, lambda name: other)
        self.assertEqual([path for (path, kind), key in found], [["inner", "Thing"]])

    def test_debug_only_modules_are_no_api(self):
        data = doc({1: ("struct", "Shown", {}), 2: ("module", "rewind", {}), 3: ("struct", "Bundle", {})}, [1, 2])
        data["index"]["2"]["inner"] = {"module": {"items": [3]}}
        data["paths"]["3"]["path"] = ["x", "rewind", "Bundle"]
        names = [path[-1] for (path, kind), key in gen.reachable(data, nowhere)]
        self.assertEqual(names, ["Shown"])

    def test_a_glob_cycle_ends(self):
        data = doc({1: ("module", "a", {}), 2: ("use", "x", {"id": 0, "name": "x", "is_glob": True})}, [1])
        data["index"]["1"]["inner"] = {"module": {"items": [2]}}
        self.assertEqual(gen.reachable(data, nowhere), [])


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
        lines = gen.build({"rune": rune, "rune_kit_core": kit}, nowhere)
        self.assertIn("pub use rune::Cell;", lines)
        self.assertIn("pub use rune_kit::Cell as RuneKitCell;", lines)
        self.assertIn("pub use rune::oklch;", lines)
        self.assertEqual(lines, sorted(lines))


if __name__ == "__main__":
    unittest.main()
