"""Tests of the Rune API inventory, on small rustdoc JSONs."""
import json
from pathlib import Path
import sys
import unittest
from unittest import mock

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

    def test_a_callback_constructor_is_not_an_unmatched_method(self):
        data = slider()
        callback = data["index"]["6"]["inner"]["function"]["sig"]["inputs"][1]
        data["index"]["5"]["inner"]["function"]["sig"]["inputs"].append(callback)
        out = self.inventory({"linux": scan(data)}, {("rune::Slider", "new"): "slider_new"})
        total = out["counts"]["linux"]["total"]
        self.assertEqual(total["constructors_with_adapter"], 1)
        self.assertEqual(total["methods_with_adapter"], 0)
        self.assertEqual(total["callback_candidates_without_adapter"], 2)
        self.assertEqual(out["unmatched"]["adapters"], [])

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
        self.assertEqual(gaps["on_pick"]["linux"], {"reason": "unsupported_type_generics", "detail": "T"})
        self.assertEqual(
            items["rune::watch"]["platforms"]["linux"]["callback_gap"],
            {"reason": "callback_state_not_mut_s", "detail": "&mut S"})
        for target, counts in out["counts"].items():
            total = counts["total"]
            self.assertEqual(sum(total["callback_gaps"].values()), total["callback_candidates_without_adapter"], target)

    def test_callbacks_are_classified_by_what_they_return_and_how_long_they_live(self):
        this = ["self", {"generic": "Self"}]
        state = {"borrowed_ref": {"is_mutable": True, "lifetime": None, "type": {"generic": "S"}}}

        def bounds(output=None, static=True, inputs=(state,)):
            args = {"parenthesized": {"inputs": list(inputs), "output": output}}
            out = [{"trait_bound": {"trait": {"path": "Fn", "args": args}}}]
            return out + [{"outlives": "'static"}] if static else out

        def taking(*callbacks):
            return method([this, *(["f", {"impl_trait": b}] for b in callbacks)], {"generic": "Self"})

        functions = {
            "on_press": taking(bounds()),
            "on_edit": taking(bounds(state)),
            "render": taking(bounds({"primitive": "u32"})),
            "visit": taking(bounds(static=False)),
            "menu": taking(bounds({"primitive": "u32"}), bounds()),
            # The bound is the impl's alone.
            "with_stored": method([this, ["f", {"generic": "F"}]], {"generic": "Self"}),
        }
        impl_generics = {"params": [{"name": "F", "kind": {"type": {"bounds": bounds()}}}]}
        items = {
            1: ("struct", "Widget", {"kind": "unit", "impls": [2], "generics": {"params": []}}),
            2: ("impl", None, {"trait": None, "items": list(range(3, 3 + len(functions))), "generics": impl_generics}),
        }
        items.update({3 + n: ("function", name, body) for n, (name, body) in enumerate(functions.items())})
        scans = {"linux": scan(doc("rune", items, [1]))}
        resolved = gen.resolve(*scans["linux"][:2])
        decisions = {"linux": {("rune::Widget", name): ("generic_impl", None) for name in functions}}
        out = rune_coverage.inventory(gen, scans, resolved, {}, {}, decisions=decisions)
        members = {m["name"]: m for m in out["items"][0]["members"]}

        self.assertEqual(
            {name: m["callback_roles"]["linux"] for name, m in members.items()},
            {"on_press": "event", "on_edit": "lens", "render": "provider", "visit": "non_event", "menu": "event",
             "with_stored": "event"},
        )
        gap = members["with_stored"]["callback_gaps"]["linux"]
        self.assertEqual(gap, {"reason": "unsupported_impl_generics", "detail": "F: Fn + 'static"})
        total = out["counts"]["linux"]["total"]
        self.assertEqual(sum(total["callback_roles"].values()), total["callback_candidates_without_adapter"])

    def test_a_free_function_takes_the_generators_decision_or_adapter(self):
        pointer = {"function_pointer": {"sig": {"inputs": [], "output": None}}}
        function = method([["f", pointer]])
        data = doc("rune", {1: ("function", "adapted", function), 2: ("function", "refused", function)}, [1, 2])
        scans = {"linux": scan(data)}
        decisions = {"linux": {("rune::adapted", None): None, ("rune::refused", None): ("no_app", "fn()")}}
        out = rune_coverage.inventory(
            gen, scans, gen.resolve(*scans["linux"][:2]),
            {("rune::adapted", None): "adapted_fn", ("rune::gone", None): "gone_fn"}, {}, decisions=decisions)
        items = {item["key"]: item for item in out["items"]}

        self.assertEqual(items["rune::adapted"]["adapter_platforms"], ["linux"])
        self.assertNotIn("callback_gap", items["rune::adapted"]["platforms"]["linux"])
        self.assertEqual(items["rune::refused"]["platforms"]["linux"]["callback_gap"], {"reason": "no_app", "detail": "fn()"})
        total = out["counts"]["linux"]["total"]
        self.assertEqual(
            [total[n] for n in ("callback_candidates", "callback_candidates_without_adapter", "functions_with_adapter")],
            [2, 1, 1])
        self.assertEqual(out["unmatched"]["adapters"], [["rune::gone", None, "gone_fn"]])

    def test_two_items_exported_from_one_path_both_keep_their_names(self):
        data = doc("rune", {1: ("struct", "Desc", {"kind": "unit", "impls": []})}, [1])
        scans = {"linux": scan(data)}
        data["paths"]["9"] = {"kind": "type_alias", "path": ["rune", "other", "Desc"]}
        resolved = gen.resolve(*scans["linux"][:2])
        via, path, _, _, _ = resolved[0]
        resolved.append((via, path, "type_alias", "rune::other::Desc", "RuneDesc"))
        out = rune_coverage.inventory(gen, scans, resolved, {}, {})
        self.assertEqual(out["items"][0]["platforms"]["linux"]["exported_names"], ["Desc", "RuneDesc"])


class AccessTests(unittest.TestCase):
    def report(self):
        def member(name, adapter=None, reason=None):
            out = {"name": name, "callback_platforms": ["linux"]}
            if adapter:
                out.update({"adapter": adapter, "adapter_platforms": ["linux"]})
            else:
                out["callback_gaps"] = {"linux": {"reason": reason}}
            return out

        members = [
            member("on_drag", reason="unsupported_callback_argument"),
            member("on_key", adapter="el_on_key"),
            member("on_press", adapter="el_on_press"),
            member("on_hook", reason="callback_is_fn_pointer"),
            member("on_odd", reason="unsupported_callback_argument"),
        ]
        free = {"key": "rune::free", "members": [], "platforms": {"linux": {
            "callback_candidate": True, "callback_gap": {"reason": "free_function"}}}}
        return {"items": [{"key": "rune_el::el::El", "members": members, "platforms": {"linux": {}}}, free]}

    def test_only_jac_evidence_is_direct_and_a_failure_alone_is_not_unsupported(self):
        failed = {"status": "failed", "diagnostic": "E5138"}
        report = self.report()
        rune_coverage.classify_access(report, "linux", {
            "rune_el::el::El::on_press": {"status": "direct"},
            "rune_el::el::El::on_key": failed,
            "rune_el::el::El::on_hook": {"status": "failed", "diagnostic": "E5138: Rust type other(fn(i64) -> i64)"},
            "rune_el::el::El::on_odd": failed,
            "rune::gone": failed,
        })
        access = report["access"]["linux"]
        self.assertEqual(
            {key.split("::")[-1]: entry["status"] for key, entry in access["candidates"].items()},
            {"on_drag": "handwritten_adapter", "on_key": "generated_adapter", "on_press": "direct",
             "on_hook": "unsupported", "on_odd": "unverified", "free": "unverified"},
        )
        self.assertEqual(access["candidates"]["rune_el::el::El::on_odd"]["evidence"], failed)
        self.assertEqual(access["totals"], {
            "direct": 1, "generated_adapter": 1, "handwritten_adapter": 1, "unsupported": 1, "unverified": 2})
        self.assertEqual(access["unmatched_evidence"], ["rune::gone"])

    def test_every_handwritten_route_is_in_the_sources(self):
        for key in rune_coverage.HANDWRITTEN:
            with self.subTest(key):
                self.assertIsNotNone(rune_coverage.handwritten_route(key))

    def test_a_route_that_no_longer_calls_the_candidate_is_refused(self):
        stale = {"rune_el::el::El::on_drag": ("events", "region_on_drop_files", "region_on_drop_files")}
        with mock.patch.object(rune_coverage, "HANDWRITTEN", stale), self.assertRaises(ValueError):
            rune_coverage.classify_access(self.report(), "linux", {})


if __name__ == "__main__":
    unittest.main()
