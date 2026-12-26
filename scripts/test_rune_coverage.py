"""Tests of the Rune API inventory, on small rustdoc JSONs."""
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import gen_rune_exports as gen
import rune_coverage


def doc(crate, items, root_items):
    """A rustdoc JSON of `crate`; items maps id -> (kind, name, body), root_items are the root module's."""
    index = {"0": {"name": crate, "visibility": "public", "inner": {"module": {"items": root_items}}}}
    paths = {}
    for ident, (kind, name, body) in items.items():
        index[str(ident)] = {"name": name, "visibility": "public", "attrs": [], "inner": {kind: body}}
        if kind in gen.KINDS:
            paths[str(ident)] = {"kind": kind, "path": [crate, name]}
    return {"root": 0, "index": index, "paths": paths}


def method(inputs, output=None, params=()):
    return {"sig": {"inputs": inputs, "output": output}, "generics": {"params": list(params)}}


def scan(rune, kit=None):
    kit = kit or doc("rune_kit_core", {}, [])
    crates = {"rune": rune, "rune_kit_core": kit}
    reader = lambda name, required=True: crates.get(name)
    return dict(crates), reader, reader


def slider():
    callback = {"impl_trait": [{"trait_bound": {"trait": {"path": "Fn", "args": None}}}]}
    this = ["self", {"generic": "Self"}]
    return doc("rune", {
        1: ("struct", "Slider", {"kind": {"plain": {"fields": [2, 3], "has_stripped_fields": False}}, "impls": [4]}),
        2: ("struct_field", "value", {"primitive": "f32"}),
        3: ("struct_field", "secret", {"primitive": "f32"}),
        4: ("impl", None, {"trait": None, "items": [5, 6, 7]}),
        5: ("function", "new", method([], {"generic": "Self"})),
        6: ("function", "on_change", method([this, ["f", callback]], {"generic": "Self"})),
        7: ("function", "on_close", method([this, ["f", callback]], {"generic": "Self"})),
    }, [1])


class InventoryTests(unittest.TestCase):
    def inventory(self, scans, adapters=(), kit=(), targets=None):
        docs, crate_doc, _ = scans["linux"]
        out = rune_coverage.inventory(gen, scans, gen.resolve(docs, crate_doc), dict(adapters), dict(kit), targets)
        return json.loads(json.dumps(out))

    def test_members_adapters_and_unadapted_callbacks_are_told_apart(self):
        data = slider()
        data["index"]["3"]["visibility"] = "default"
        out = self.inventory({"linux": scan(data)}, {("rune::Slider", "on_change"): "slider_on_change"})
        total = out["counts"]["linux"]["total"]
        self.assertEqual(
            [total[name] for name in ("constructors", "methods", "fields", "callback_candidates", "callback_candidates_without_adapter", "methods_with_adapter")],
            [1, 2, 1, 2, 1, 1],
        )
        self.assertEqual(out["unmatched"], {"adapters": [], "components": []})

    def test_an_item_of_two_crates_and_two_paths_is_counted_once(self):
        rune = doc("rune", {1: ("struct", "Cell", {"kind": "unit", "impls": []}), 2: ("use", "Alias", {"id": 1, "name": "Alias", "is_glob": False})}, [1, 2])
        kit = doc("rune_kit_core", {3: ("use", "Cell", {"id": 9, "name": "Cell", "is_glob": False})}, [3])
        kit["paths"]["9"] = {"kind": "struct", "path": ["rune", "Cell"]}
        out = self.inventory({"linux": scan(rune, kit)}, kit={"rune::Cell": "CellView"})
        self.assertEqual(out["counts"]["linux"]["total"]["items"], 1)
        self.assertEqual(out["counts"]["linux"]["total"]["components"], 1)
        self.assertEqual(out["items"][0]["aliases"], ["rune::Alias", "rune::Cell", "rune_kit::Cell"])

    def test_what_only_another_platform_names_is_missing_there(self):
        unit = {"kind": "unit", "impls": []}
        linux = doc("rune", {1: ("struct", "Both", unit)}, [1])
        macos = doc("rune", {1: ("struct", "Both", unit), 2: ("struct", "Mac", unit)}, [1, 2])
        counts = self.inventory({"macos": scan(macos), "linux": scan(linux)})["counts"]
        self.assertEqual((counts["linux"]["total"]["items"], counts["linux"]["total"]["missing"]), (1, 0))
        self.assertEqual((counts["macos"]["total"]["exported"], counts["macos"]["total"]["missing"]), (1, 1))

    def test_adapters_and_callbacks_are_counted_on_the_platforms_that_have_them(self):
        plain = slider()
        plain["index"]["7"]["inner"] = {"function": method([["self", {"generic": "Self"}]], {"generic": "Self"})}
        adapters = {("rune::Slider", "on_change"): "slider_on_change"}
        out = self.inventory({"linux": scan(slider()), "macos": scan(plain)}, adapters, targets={"slider_on_change": ["macos"]})
        self.assertEqual(
            {
                target: [c["total"][n] for n in ("methods_with_adapter", "callback_candidates", "callback_candidates_without_adapter")]
                for target, c in out["counts"].items()
            },
            {"linux": [0, 2, 2], "macos": [1, 1, 0]},
        )

    def test_a_crate_counts_an_item_only_where_that_platform_reaches_it_through_it(self):
        rune = doc("rune", {1: ("struct", "Cell", {"kind": "unit", "impls": []})}, [1])
        kit = doc("rune_kit_core", {3: ("use", "Cell", {"id": 9, "name": "Cell", "is_glob": False})}, [3])
        kit["paths"]["9"] = {"kind": "struct", "path": ["rune", "Cell"]}
        counts = self.inventory({"linux": scan(rune), "macos": scan(rune, kit)})["counts"]
        self.assertEqual([counts[target]["crates"]["rune_kit"]["items"] for target in ("linux", "macos")], [0, 1])

    def test_a_signature_fingerprint_survives_renumbering_and_shows_drift(self):
        def signature(ident, path, argument="a"):
            tx = {"resolved_path": {"path": "Tx", "id": ident, "args": None}}
            data = doc("rune", {1: ("function", "f", method([[argument, tx]]))}, [1])
            data["paths"][str(ident)] = {"kind": "struct", "path": path}
            return self.inventory({"linux": scan(data)})["items"][0]["platforms"]["linux"]["signature"]

        self.assertEqual(signature(90, ["rune", "Tx"]), signature(91, ["rune", "Tx"], "renamed"))
        self.assertNotEqual(signature(90, ["rune", "Tx"]), signature(90, ["rune", "Other"]))

    def test_an_absent_or_partial_definition_is_unresolved(self):
        data = doc("rune", {1: ("struct", "Bare", {}), 2: ("enum", "Gap", {"variants": [99], "impls": []}),
                            3: ("use", "Gone", {"id": 9, "name": "Gone", "is_glob": False})}, [1, 2, 3])
        data["paths"]["9"] = {"kind": "struct", "path": ["absent", "Gone"]}
        out = self.inventory({"linux": scan(data)}, {("rune::Bare", "on_x"): "bare_on_x"})
        self.assertEqual(out["counts"]["linux"]["total"]["unresolved"], 3)
        self.assertEqual(
            {item["key"]: item["platforms"]["linux"]["reason"] for item in out["items"]},
            {"absent::Gone": "definition_not_found", "rune::Bare": "definition_incomplete", "rune::Gap": "definition_incomplete"},
        )
        self.assertEqual(out["unmatched"]["adapters"], [["rune::Bare", "on_x", "bare_on_x"]])


if __name__ == "__main__":
    unittest.main()
