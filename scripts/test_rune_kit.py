"""Tests of the Rune Kit component generator, on a small rustdoc JSON."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import gen_rune_exports as gen
import rune_kit

KIT = {"borrowed_ref": {"is_mutable": False, "type": {"resolved_path": {"path": "Kit", "id": 900}}}}
EL = {"resolved_path": {"path": "El", "id": 901}}
SELF = {"generic": "Self"}
STRING = {"impl_trait": [{"trait_bound": {"trait": {
    "path": "Into",
    "args": {"angle_bracketed": {"args": [{"type": {"resolved_path": {"path": "String", "id": 902}}}]}},
}}}]}


def function(inputs, output, generics=()):
    return {"function": {"sig": {"inputs": inputs, "output": output}, "generics": {"params": list(generics)}}}


def ref(name, ident, *args, mutable=False):
    path = {"path": name, "id": ident}
    if args:
        path["args"] = {"angle_bracketed": {"args": [{"type": a} for a in args]}}
    return {"borrowed_ref": {"is_mutable": mutable, "type": {"resolved_path": path}}}


LAYER = ["layer", ref("Vec", 904, EL, mutable=True)]


def build(*extra, output=EL, kit=True):
    return function([["self", SELF], *([["k", KIT]] if kit else []), *extra], output)


def crate(structs):
    """A crate rune_kit_core; structs maps name -> (methods {name: function}, struct generics)."""
    index, paths, root, ident = {}, {}, [], 1

    def add(name, inner):
        nonlocal ident
        ident += 1
        index[str(ident)] = {"name": name, "visibility": "public", "attrs": [], "inner": inner}
        return ident

    for name, (methods, generics) in structs.items():
        items = [add(method, inner) for method, inner in methods.items()]
        impl = add(None, {"impl": {"trait": None, "items": items, "generics": {"params": []}}})
        struct = add(name, {"struct": {"impls": [impl], "generics": {"params": generics}}})
        paths[str(struct)] = {"path": ["rune_kit_core", name], "kind": "struct"}
        root.append(struct)
    index["0"] = {"name": "rune_kit_core", "visibility": "public", "attrs": [], "inner": {"module": {"items": root}}}
    return {"root": 0, "index": index, "paths": paths}


EMPTY = {"root": 0, "index": {"0": {"inner": {"module": {"items": []}}}}, "paths": {}}


def generate(structs, **targets):
    def scan(data):
        docs = {"rune": EMPTY, "rune_kit_core": data}
        return docs, lambda name: docs[name], lambda name, required=True: docs.get(name)

    scans = {"linux": scan(crate(structs))}
    scans.update({target: scan(crate(other)) for target, other in targets.items()})
    docs, crate_doc, _ = scans["linux"]
    return rune_kit.generate(gen, scans, gen.resolve(docs, crate_doc))


class KitTests(unittest.TestCase):
    def test_a_constructor_of_jac_values_becomes_converted_props_and_a_key_becomes_the_id(self):
        new = function([["key", STRING], ["value", {"primitive": "f32"}]], SELF)
        files, kit_map, imports, _ = generate({"Knob": ({"new": new, "build": build()}, [])})
        self.assertEqual(kit_map, {"rune_kit_core::Knob": "KitKnob"})
        self.assertEqual(imports, ["El", "Knob"])
        body = files["impl/kit.impl.jac"]
        self.assertIn("builder = Knob.new(id, f32(value));", body)
        self.assertNotIn("id=id", body)
        self.assertNotIn('id: str = ""', files["kit.jac"])

    def test_a_reserved_argument_name_is_renamed(self):
        new = function([["type", STRING]], SELF)
        files, _, _, _ = generate({"Tag": ({"new": new, "build": build()}, [])})
        self.assertIn("Tag.new(type_value)", files["impl/kit.impl.jac"])

    def test_a_missing_or_complex_constructor_takes_a_factory(self):
        state = {"borrowed_ref": {"is_mutable": False, "type": {"resolved_path": {"path": "State", "id": 903}}}}
        files, kit_map, _, _ = generate({
            "Plain": ({"build": build()}, []),
            "Picker": ({"new": function([["state", state]], SELF), "build": build()}, []),
        })
        self.assertEqual(len(kit_map), 2)
        for name in ("Plain", "Picker"):
            self.assertIn(f"factory: Callable[[], {name}]", files["kit.jac"])
        self.assertNotIn(".new(", files["impl/kit.impl.jac"])

    def test_a_builder_without_a_kit_is_built_with_nothing(self):
        files, _, _, _ = generate({"Bare": ({"build": build(kit=False)}, [])})
        self.assertIn("return factory().build();", files["impl/kit.impl.jac"])
        self.assertNotIn("pub fn", files["native/src/kit_layers.rs"])

    def test_a_layer_builder_is_built_in_the_view_pass_with_the_layer(self):
        files, _, imports, skipped = generate({
            "Popup": ({"build": build(LAYER)}, []),
            "Modal": ({"build": build(LAYER, output=None, kit=False)}, []),
        })
        self.assertEqual(skipped, {})
        rust = files["native/src/kit_layers.rs"]
        self.assertIn("finish(make().build(&paint.app.kit, &mut paint.layer))", rust)
        self.assertIn("styled(element, style, id, render.kit)", files["impl/kit.impl.jac"])
        self.assertIn("make().build(&mut paint.layer);\n        rune::el()", rust)
        self.assertIn("kit_layer_popup(", files["impl/kit.impl.jac"])
        for name in ("ComponentScene", "kit_layer_popup", "kit_layer_modal"):
            self.assertIn(name, imports)
        modal = files["kit.jac"].split("def KitModal")[1].split(";")[0]
        self.assertNotIn("style", modal)

    def test_an_exported_value_build_borrows_is_a_prop_renamed_off_the_style(self):
        files, _, imports, _ = generate({
            "Row": ({"build": build(["style", ref("RowStyle", 6)])}, []),
            "RowStyle": ({}, []),
        })
        self.assertIn("style_value: Callable[[], RowStyle]", files["kit.jac"])
        self.assertIn("factory().build(render.kit, style_value())", files["impl/kit.impl.jac"])
        self.assertIn("RowStyle", imports)

    def test_builders_that_cannot_make_a_view_are_listed_with_why(self):
        _, kit_map, imports, skipped = generate({
            "Window": ({"build": build(["size", {"array": {"type": {"primitive": "f32"}, "len": "2"}}])}, []),
            "Generic": ({"build": build()}, [{"name": "S", "kind": {"type": {}}}]),
            "Borrowing": ({"build": build()}, [{"name": "'a", "kind": {"lifetime": {}}}]),
            "Model": ({"build": build(output={"resolved_path": {"path": "TreeModel", "id": 905}}, kit=False)}, []),
            "NotABuilder": ({"new": function([], SELF)}, []),
        })
        self.assertEqual((kit_map, imports), ({}, []))
        reasons = {key.split("::")[-1]: reason for key, reason in skipped.items()}
        self.assertEqual(set(reasons), {"Window", "Generic", "Borrowing", "Model"})
        self.assertIn("size", reasons["Window"])
        self.assertIn("generic over S", reasons["Generic"])
        self.assertIn("lifetime", reasons["Borrowing"])
        self.assertEqual(reasons["Model"], "not a view: build returns TreeModel")

    def test_a_builder_a_target_lacks_gets_no_component(self):
        _, kit_map, _, skipped = generate({"Only": ({"build": build()}, [])}, macos={})
        self.assertEqual(kit_map, {})
        self.assertEqual(skipped["rune_kit_core::Only"], "not exported on macos")

    def test_a_component_does_not_take_a_handwritten_name(self):
        _, kit_map, _, _ = generate({"List": ({"build": build()}, [])})
        self.assertNotEqual(kit_map["rune_kit_core::List"], "KitList")


def specialization(name):
    return next(spec for spec in rune_kit._SPECIALIZED if spec["name"] == name)


def spelled_type(shape):
    """The rustdoc JSON of a type as rune_kit spells it."""
    if shape.startswith("impl "):
        return {"impl_trait": [{"trait_bound": {"trait": {"path": shape[5:]}}}, {"outlives": "'static"}]}
    if shape.startswith("&"):
        mutable = shape.startswith("&mut ")
        return {"borrowed_ref": {"is_mutable": mutable, "type": spelled_type(shape[5 if mutable else 1:])}}
    if shape == "[f32; 2]":
        return {"array": {"type": {"primitive": "f32"}, "len": "2"}}
    if shape.startswith("["):
        return {"slice": spelled_type(shape[1:-1])}
    if shape in ("bool", "f32"):
        return {"primitive": shape}
    if shape == "Self":
        return SELF
    return {"resolved_path": {"path": shape, "id": 999}}


class FakeDefinitions:
    """Definitions of just the methods a specialization calls."""

    def __init__(self, methods):
        self.types = {}
        for (key, name), (inputs, output) in methods.items():
            self.types.setdefault(key, {})[name] = function(
                [["self", SELF], *([f"a{i}", spelled_type(t)] for i, t in enumerate(inputs))], spelled_type(output))

    def find(self, key):
        if key not in self.types:
            return None
        data = crate({"T": (self.types[key], [])})
        return data, next(i for i, item in data["index"].items() if item["name"] == "T")


class SpecializationTests(unittest.TestCase):
    def check(self, spec, methods=None, exported=lambda key: key.split("::")[-1]):
        defs = FakeDefinitions(spec["methods"] if methods is None else methods)
        return rune_kit._specialize(gen, defs, exported, spec)

    def test_every_specialization_is_accepted_when_its_methods_are_there(self):
        for spec in rune_kit._SPECIALIZED:
            names, problem = self.check(spec)
            self.assertIsNone(problem, spec["name"])
            declaration, implementation, rust = rune_kit._specialized_component("Kit", spec, names, "El")
            self.assertIn("state: StateId", declaration)
            self.assertIn(f"return {spec['function']}(", implementation)
            self.assertIn("::<App>::new(", rust)

    def test_a_changed_viewport_or_a_missing_method_is_refused_by_name(self):
        spec = specialization("HeadlessErasedNodeGraph")
        key = (spec["erased"], "build")
        changed = {**spec["methods"], key: (["&NodeGraphState", "f32"], "El")}
        names, problem = self.check(spec, changed)
        self.assertIsNone(names)
        self.assertIn("ErasedNodeGraph::build", problem)
        missing = {k: v for k, v in spec["methods"].items() if k[1] != "into_erased"}
        self.assertIn("NodeGraph::into_erased", self.check(spec, missing)[1])

    def test_a_type_a_target_lacks_is_refused(self):
        spec = specialization("HeadlessCombobox")
        names, problem = self.check(spec, exported=lambda key: None if key.endswith("Option") else key)
        self.assertIsNone(names)
        self.assertEqual(problem, "ComboboxOption is not exported on every target")

    def test_a_viewport_is_two_f32_and_chip_removal_falls_back_to_choose(self):
        graph = specialization("HeadlessNodeGraph")
        _, implementation, rust = rune_kit._specialized_component("Kit", graph, self.check(graph)[0], "El")
        self.assertIn("f32(width),\n                f32(height),", implementation)
        self.assertIn("[width, height]", rust)
        combo = specialization("HeadlessCombobox")
        _, implementation, _ = rune_kit._specialized_component("Kit", combo, self.check(combo)[0], "El")
        self.assertIn("remove_handler = choose_handler;", implementation)
        self.assertIn("data.select(picked);", implementation)

    def test_renderer_discovery_uses_the_callback_signature_not_widget_or_method_names(self):
        def setter(output=EL, lifetime="'static", args=()):
            sig = {"inputs": list(args), "output": output}
            trait = {"path": "Fn", "args": {"parenthesized": sig}}
            callback = {"impl_trait": [{"trait_bound": {"trait": trait}}, {"outlives": lifetime}]}
            return function([["self", SELF], ["draw", callback]], SELF)

        state = {"resolved_path": {"path": "Tile", "id": 3}}
        doc = crate({"Tile": ({}, []), "Grid": ({
            "cell": setter(args=[state, {"primitive": "usize"}, spelled_type("Mode")]),
            "empty": setter(), "predicate": setter({"primitive": "bool"}),
            "temporary": setter(lifetime="'a"), "wrap": setter(args=[EL]),
        }, [])})
        doc["paths"]["901"] = {"path": ["rune", "El"]}
        doc["paths"]["999"] = {"path": ["rune", "Mode"], "kind": "enum"}
        defs = gen.Definitions(lambda name, required: doc)
        public = {"rune_kit_core::Tile": "GridTile", "rune::Mode": "Mode"}
        renderers = rune_kit._renderers(gen, defs, "rune_kit_core::Grid", public, "rune::El")
        self.assertEqual(set(renderers), {"cell", "empty"})
        imports = set()
        declaration, implementation = rune_kit._component(
            "KitGrid", "Grid", [], ([], False, True), "El", None, renderers, imports)
        self.assertIn("cell: Callable[[&GridTile, usize, Mode], View]", declaration)
        self.assertIn("empty: Callable[[], View]", declaration)
        self.assertEqual(imports, {"GridTile", "Mode"})
        self.assertLess(implementation.index("draw_cell(&a0, a1, a2).el(render)"), implementation.index("apply = configure;"))

    def test_shortcut_content_returns_a_view(self):
        recorder = specialization("HeadlessShortcutRecorder")
        declaration, implementation, _ = rune_kit._specialized_component("Kit", recorder, self.check(recorder)[0], "El")
        self.assertIn("content: Callable[[], View]", declaration)
        self.assertIn("return content().el(render);", implementation)


if __name__ == "__main__":
    unittest.main()
