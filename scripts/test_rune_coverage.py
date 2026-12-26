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
    plain = {"params": []}
    callback = {"impl_trait": [{"trait_bound": {"trait": {"path": "Fn", "args": None}}}]}
    this = ["self", {"generic": "Self"}]
    return doc("rune", {
        1: ("struct", "Slider", {"kind": {"plain": {"fields": [2, 3], "has_stripped_fields": False}}, "impls": [4], "generics": plain}),
        2: ("struct_field", "value", {"primitive": "f32"}),
        3: ("struct_field", "secret", {"primitive": "f32"}),
        4: ("impl", None, {"trait": None, "items": [5, 6, 7], "generics": plain}),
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

    def test_each_unadapted_callback_says_why_on_each_platform(self):
        this = ["self", {"generic": "Self"}]
        state = {"borrowed_ref": {"is_mutable": True, "type": {"generic": "S"}}}
        returns_self = {"generic": "Self"}

        def handler(*arguments):
            args = {"parenthesized": {"inputs": [state, *arguments], "output": None}}
            return ["f", {"impl_trait": [{"trait_bound": {"trait": {"path": "Fn", "args": args}}}]}]

        def on(*arguments):
            return method([this, handler(*arguments)], returns_self, [{"name": "S", "kind": {"type": {}}}])

        def button(extra):
            plain, generic = {"params": []}, {"params": [{"name": "T", "kind": {"type": {}}}]}
            unit = {"kind": "unit", "impls": [3], "generics": plain}
            data = doc("rune", {
                1: ("struct", "Button", unit),
                2: ("struct", "List", {**unit, "impls": [4], "generics": generic}),
                3: ("impl", None, {"trait": None, "items": [5, 6], "generics": plain}),
                4: ("impl", None, {"trait": None, "items": [7], "generics": generic}),
                5: ("function", "on_press", on()),
                6: ("function", "on_drag", on(extra)),
                7: ("function", "on_pick", on()),
                8: ("function", "watch", method([handler()])),
            }, [1, 2, 8])
            return scan(data)

        unsupported = {"slice": {"primitive": "u8"}}
        scans = {"linux": button(unsupported), "macos": button({"primitive": "f32"})}
        resolved = gen.resolve(*scans["linux"][:2])
        adapters, decisions = {}, {"linux": {}, "macos": {}}
        written = {
            target: gen.callbacks(scans[target][2], resolved, adapters if target == "linux" else None, decisions[target])
            for target in scans
        }
        out = rune_coverage.inventory(
            gen, scans, resolved, adapters, {}, {"button_on_press": ["linux"]}, decisions)
        items = {item["key"]: item for item in out["items"]}
        gaps = {m["name"]: m.get("callback_gaps") for key in ("rune::Button", "rune::List") for m in items[key]["members"]}

        self.assertEqual([name for name, _ in written["linux"]], ["button_on_press"])
        self.assertEqual(gaps["on_press"], {"macos": {"reason": "adapter_differs_from_linux"}})
        self.assertEqual(gaps["on_drag"], {
            "linux": {"reason": "unsupported_callback_argument", "detail": "[u8]"},
            "macos": {"reason": "no_linux_adapter"},
        })
        self.assertEqual(gaps["on_pick"]["linux"], {"reason": "generic_type"})
        self.assertEqual(items["rune::watch"]["platforms"]["linux"]["callback_gap"], {"reason": "free_function"})
        for target, counts in out["counts"].items():
            total = counts["total"]
            self.assertEqual(sum(total["callback_gaps"].values()), total["callback_candidates_without_adapter"], target)


if __name__ == "__main__":
    unittest.main()
