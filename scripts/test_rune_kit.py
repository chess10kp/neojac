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


def build(*extra, output=EL):
    return function([["self", SELF], *extra, ["k", KIT]], output)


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

    def test_builders_that_cannot_be_built_from_a_kit_are_listed_with_why(self):
        layer = ["layer", {"primitive": "u32"}]
        _, kit_map, imports, skipped = generate({
            "Layered": ({"build": build(layer)}, []),
            "Generic": ({"build": build()}, [{"name": "S"}]),
            "Value": ({"build": build(output=SELF)}, []),
            "NotABuilder": ({"new": function([], SELF)}, []),
        })
        self.assertEqual((kit_map, imports), ({}, []))
        self.assertEqual(skipped, {
            "rune_kit_core::Layered": "build takes more than &Kit: layer, k",
            "rune_kit_core::Generic": "has generic or lifetime parameters",
            "rune_kit_core::Value": "build does not return El",
        })

    def test_a_builder_a_target_lacks_gets_no_component(self):
        _, kit_map, _, skipped = generate({"Only": ({"build": build()}, [])}, macos={})
        self.assertEqual(kit_map, {})
        self.assertEqual(skipped["rune_kit_core::Only"], "not exported on macos")

    def test_a_component_does_not_take_a_handwritten_name(self):
        _, kit_map, _, _ = generate({"List": ({"build": build()}, [])})
        self.assertNotEqual(kit_map["rune_kit_core::List"], "KitList")


if __name__ == "__main__":
    unittest.main()
