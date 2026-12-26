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


class BuilderRoutesTests(unittest.TestCase):
    def test_same_name_does_not_imply_a_control(self):
        kit = "rune_kit_core::containers::table::view::Table"
        headless = "rune_headless::table::builder::Table"
        other = "rune_kit_core::other::Table"
        routes = gen._builder_routes([kit, headless, other])
        self.assertEqual(routes["handwritten"], {kit: "rune_api.inputs.Table"})
        self.assertEqual(routes["headless"], [headless])
        self.assertEqual(routes["unmapped"], [other])


class ReachableTests(unittest.TestCase):
    def test_finds_items_in_public_modules_once_each_by_the_shortest_path(self):
        data = doc({1: ("struct", "Wide", {}), 2: ("module", "deep", {})}, [1, 2])
        data["index"]["2"]["inner"] = {"module": {"items": [3]}}
        data["index"]["3"] = {"name": "Wide", "visibility": "public", "inner": {"use": {"id": 1, "name": "Wide", "is_glob": False}}}
        found = gen.reachable(data, nowhere)
        self.assertEqual([path for path, *_ in found], [["Wide"]])

    def test_skips_hidden_items_modules_and_traits_of_no_kind(self):
        data = doc({1: ("struct", "Shown", {}), 2: ("struct", "Quiet", {"attrs": ["#[doc(hidden)]"]})}, [1, 2])
        names = [path[-1] for path, *_ in gen.reachable(data, nowhere)]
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
        self.assertEqual(sorted((path, kind) for path, kind, *_ in found), [(["Thing"], "struct"), (["make"], "function")])
        self.assertEqual(asked, ["other"])

    def test_a_glob_under_a_module_keeps_the_module_in_the_path(self):
        other = doc({1: ("struct", "Thing", {})}, [1])
        other["index"]["0"]["inner"] = {"module": {"items": [1]}}
        data = doc({1: ("module", "inner", {}), 2: ("use", "other", {"id": 9, "name": "other", "is_glob": True})}, [1])
        data["index"]["1"]["inner"] = {"module": {"items": [2]}}
        data["paths"]["9"] = {"kind": "module", "path": ["other"]}
        found = gen.reachable(data, lambda name: other)
        self.assertEqual([path for path, *_ in found], [["inner", "Thing"]])

    def test_debug_only_modules_are_no_api(self):
        data = doc({1: ("struct", "Shown", {}), 2: ("module", "rewind", {}), 3: ("struct", "Bundle", {})}, [1, 2])
        data["index"]["2"]["inner"] = {"module": {"items": [3]}}
        data["paths"]["3"]["path"] = ["x", "rewind", "Bundle"]
        names = [path[-1] for path, *_ in gen.reachable(data, nowhere)]
        self.assertEqual(names, ["Shown"])

    def test_a_glob_cycle_ends(self):
        data = doc({1: ("module", "a", {}), 2: ("use", "x", {"id": 0, "name": "x", "is_glob": True})}, [1])
        data["index"]["1"]["inner"] = {"module": {"items": [2]}}
        self.assertEqual(gen.reachable(data, nowhere), [])

    def test_a_module_re_exported_by_name_is_walked_and_takes_no_name_from_what_needs_none(self):
        other = doc({1: ("struct", "Thing", {}), 2: ("struct", "Extra", {})}, [1, 2])
        other["paths"]["1"]["path"] = ["other", "Thing"]
        other["paths"]["2"]["path"] = ["other", "Extra"]
        data = doc({1: ("module", "deep", {}), 2: ("module", "inner", {}), 3: ("struct", "Thing", {}),
                    4: ("use", "m", {"id": 9, "name": "m", "is_glob": False})}, [1, 4])
        data["index"]["1"]["inner"] = {"module": {"items": [2]}}
        data["index"]["2"]["inner"] = {"module": {"items": [3]}}
        data["paths"]["9"] = {"kind": "module", "path": ["other"]}
        lines = gen.build({"rune": data, "rune_kit_core": doc({}, [])}, lambda name: other)
        self.assertEqual(lines, ["pub use rune::deep::inner::Thing;", "pub use rune::m::Extra;", "pub use rune::m::Thing as RuneThing;"])

    def test_a_hidden_module_re_exported_by_name_names_nothing(self):
        data = doc({1: ("module", "quiet", {"attrs": ["#[doc(hidden)]"]}), 2: ("struct", "Inside", {}),
                    3: ("use", "loud", {"id": 1, "name": "loud", "is_glob": False})}, [3])
        data["index"]["1"]["inner"] = {"module": {"items": [2]}}
        self.assertEqual(gen.reachable(data, nowhere), [])


class AliasTests(unittest.TestCase):
    def test_a_taken_name_takes_the_crate_prefix_then_the_module(self):
        self.assertEqual(gen.alias_for("State", "struct", "RuneKit", ["image_zoom"]), ["RuneKitState", "RuneKitImageZoomState"])
        self.assertEqual(gen.alias_for("col", "function", "Rune", []), ["rune_col", "rune_col"])
        self.assertEqual(gen.alias_for("LIMIT", "constant", "RuneKit", ["shell"]), ["RUNE_KIT_LIMIT", "RUNE_KIT_SHELL_LIMIT"])

    def test_camel_joins_words(self):
        self.assertEqual(gen.camel(["image_zoom", "math"]), "ImageZoomMath")


class OwnNameTests(unittest.TestCase):
    def test_a_function_re_exported_from_inside_a_rune_module_is_the_crates_own(self):
        with tempfile.TemporaryDirectory() as root:
            (Path(root) / "src").mkdir()
            (Path(root) / "src" / "lib.rs").write_text("pub use rune::el::{el, text};\npub use rune_kit::menu::item;\n")
            self.addCleanup(setattr, gen, "CRATE", gen.CRATE)
            gen.CRATE = Path(root)
            self.assertEqual(gen.own_names(), {"el", "text", "item"})

    def test_a_private_item_of_lib_rs_is_taken_as_it_would_hide_an_export(self):
        with tempfile.TemporaryDirectory() as root:
            (Path(root) / "src").mkdir()
            (Path(root) / "src" / "lib.rs").write_text("struct Draft;\npub(crate) fn deliver() {}\n")
            (Path(root) / "src" / "text_box.rs").write_text("struct Buffer;\npub struct EditorId;\n")
            self.addCleanup(setattr, gen, "CRATE", gen.CRATE)
            gen.CRATE = Path(root)
            self.assertEqual(gen.own_names(), {"Draft", "deliver", "EditorId"})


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

    def test_an_item_a_target_lacks_is_kept_to_the_targets_that_have_it(self):
        rune = doc({1: ("struct", "Everywhere", {}), 2: ("struct", "Linux", {}), 3: ("struct", "Unix", {})}, [1, 2, 3])
        elsewhere = {
            "macos": {("rune", ("Everywhere",)), ("rune", ("Unix",))},
            "windows": {("rune", ("Everywhere",))},
        }
        adapters = [("slider_on_change", '#[cfg(target_os = "linux")] ')]
        lines = gen.build({"rune": rune, "rune_kit_core": doc({}, [])}, nowhere, adapters, elsewhere)
        self.assertEqual(lines, [
            '#[cfg(target_os = "linux")] pub use crate::callbacks::slider_on_change;',
            "pub use rune::Everywhere;",
            '#[cfg(target_os = "linux")] pub use rune::Linux;',
            '#[cfg(any(target_os = "linux", target_os = "macos"))] pub use rune::Unix;',
        ])


def handler_doc(methods):
    """A crate "x" with one plain struct, Slider, whose inherent impl holds the given methods.

    Each method is (name, handler bounds, handler inputs after &mut S, handler output)."""
    S = {"generic": "S"}
    tx = {"borrowed_ref": {"is_mutable": True, "type": {"resolved_path": {"path": "Tx", "id": 90, "args": None}}}}
    index = {
        "0": {"name": "x", "visibility": "public", "inner": {"module": {"items": [1]}}},
        "1": {"name": "Slider", "visibility": "public", "inner": {"struct": {"generics": {"params": []}, "impls": [2]}}},
    }
    items = []
    for n, (name, extra, inputs, output) in enumerate(methods):
        ident = str(10 + n)
        items.append(int(ident))
        fn_trait = {"trait_bound": {"trait": {"path": "Fn", "args": {"parenthesized": {
            "inputs": [{"borrowed_ref": {"is_mutable": True, "type": S}}] + [tx if i == "tx" else i for i in inputs],
            "output": output}}}}}
        bounds = [fn_trait] + [{"trait_bound": {"trait": {"path": e, "args": None}}} for e in extra]
        index[ident] = {"name": name, "visibility": "public", "attrs": [], "inner": {"function": {
            "generics": {"params": [{"name": "S", "kind": {"type": {"is_synthetic": False}}},
                                    {"name": "impl Fn", "kind": {"type": {"is_synthetic": True}}}]},
            "sig": {"inputs": [["self", {"generic": "Self"}], ["f", {"impl_trait": bounds}]], "output": {"generic": "Self"}}}}}
    index["2"] = {"name": None, "visibility": "default", "inner": {"impl": {"trait": None, "generics": {"params": []}, "items": items}}}
    paths = {"1": {"kind": "struct", "path": ["x", "Slider"]}}
    return {"root": 0, "index": index, "paths": paths}


class CallbackTests(unittest.TestCase):
    F32 = {"primitive": "f32"}
    STR = {"borrowed_ref": {"is_mutable": False, "type": {"primitive": "str"}}}

    def adapters(self, methods):
        data = handler_doc(methods)
        resolved = [("rune", ["Slider"], "struct", "x::Slider", "Slider")]
        return dict(gen.callbacks(lambda name, required=True: data if name == "x" else None, resolved))

    def test_the_state_is_fixed_to_app_and_the_arguments_are_passed(self):
        out = self.adapters([("on_change_tx", [], [self.F32, {"primitive": "bool"}, "tx"], None)])
        self.assertEqual(
            out["slider_on_change_tx"],
            "pub fn slider_on_change_tx(b: Slider, f: impl Fn(f32, bool) -> i64 + 'static) -> Slider {\n"
            "    b.on_change_tx(move |app: &mut App, a0, a1, tx: &mut Tx| { deliver(app, Some(tx), || f(a0, a1)); })\n"
            "}\n",
        )

    def test_a_borrowed_string_becomes_an_owned_one_and_a_bool_answer_is_returned(self):
        out = self.adapters([("on_key", [], [self.STR], {"primitive": "bool"})])
        self.assertIn("f: impl Fn(String) -> i64", out["slider_on_key"])
        self.assertIn("|app: &mut App, a0| deliver(app, None, || f(a0.to_string())))", out["slider_on_key"])

    def test_a_handler_that_must_be_clone_shares_the_jac_function(self):
        out = self.adapters([("on_close", ["Clone"], [], None)])
        self.assertIn("    let f = std::rc::Rc::new(f);\n", out["slider_on_close"])

    def test_a_handler_jac_cannot_take_gets_no_adapter(self):
        generic = {"generic": "P"}
        out = self.adapters([
            ("on_drop", [], [generic], None),
            ("on_send", ["Send"], [], None),
            ("on_measure", [], [], self.F32),
        ])
        self.assertEqual(out, {})


class HiddenDefinitionTests(unittest.TestCase):
    """A type defined in a #[doc(hidden)] module: rustdoc names it only with --document-hidden-items."""

    HIDDEN = [{"other": "#[doc(hidden)]"}]

    def adapters(self, definitions):
        with tempfile.TemporaryDirectory() as built:
            root = doc({1: ("use", "Slider", {"id": 9, "name": "Slider", "is_glob": False})}, [1])
            root["paths"]["9"] = {"kind": "struct", "path": ["x", "Slider"]}
            stripped = {"root": 0, "index": {"0": doc({}, [])["index"]["0"]}, "paths": {}}
            for folder, name, data in [("doc", "rune", root), ("doc", "rune_kit_core", doc({}, [])),
                                       ("doc", "x", stripped), ("hidden", "x", definitions)]:
                (Path(built) / folder).mkdir(exist_ok=True)
                (Path(built) / folder / f"{name}.json").write_text(json.dumps(data))
            docs, crate_doc, hidden = gen.load(Path(built))
            resolved = gen.resolve(docs, crate_doc)
            return [path for _, path, *_ in resolved], [name for name, _ in gen.callbacks(hidden, resolved)]

    def definitions(self):
        return handler_doc([("on_open", [], [], None), ("on_close", [], [], None)])

    def test_its_methods_are_adapted_from_the_hidden_json(self):
        self.assertEqual(self.adapters(self.definitions()), ([["Slider"]], ["slider_on_close", "slider_on_open"]))

    def test_a_hidden_method_of_it_gets_no_adapter(self):
        data = self.definitions()
        data["index"]["11"]["attrs"] = self.HIDDEN
        self.assertEqual(self.adapters(data)[1], ["slider_on_open"])

    def test_a_hidden_impl_of_it_gets_no_adapter(self):
        data = self.definitions()
        data["index"]["2"]["attrs"] = self.HIDDEN
        self.assertEqual(self.adapters(data)[1], [])


if __name__ == "__main__":
    unittest.main()
