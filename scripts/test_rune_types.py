"""Tests of how callback arguments become owned values, on rustdoc JSON types."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import rune_types


def prim(name):
    return {"primitive": name}


def ref(t, mutable=False):
    return {"borrowed_ref": {"is_mutable": mutable, "type": t}}


def path(name, *args, ident=1):
    angle = {"angle_bracketed": {"args": [{"type": a} for a in args], "constraints": []}}
    return {"resolved_path": {"path": name, "id": ident, "args": angle if args else None}}


STR = prim("str")
PLAIN = path("Plain", ident=10)
OPAQUE = path("Opaque", ident=11)


class Defs:
    def is_clone(self, key):
        return key == "x::Plain"


def named(doc, t):
    name = t.get("resolved_path", {}).get("path")
    return (name, f"x::{name}") if name in ("Plain", "Opaque") else (None, None)


def convert(t, paths=None):
    return rune_types.convert({"paths": paths or {}}, t, named, Defs())


def applied(t):
    ty, expr = convert(t)
    return ty, expr.format("a")


class ConvertTests(unittest.TestCase):
    def test_values_that_already_own_themselves_pass_through(self):
        for t, ty in [(prim("f32"), "f32"), (PLAIN, "Plain"), (path("String"), "String"),
                      (path("Option", prim("u8")), "Option<u8>"), (path("Option", OPAQUE), "Option<Opaque>")]:
            self.assertEqual(applied(t), (ty, "a"))

    def test_borrows_are_copied_out(self):
        self.assertEqual(applied(ref(STR)), ("String", "a.to_string()"))
        self.assertEqual(applied(ref(PLAIN)), ("Plain", "a.clone()"))
        self.assertEqual(applied(ref(prim("u8"))), ("u8", "*a"))
        self.assertEqual(applied(ref(ref(PLAIN))), ("Plain", "(*a).clone()"))
        self.assertEqual(applied(path("Option", ref(STR))), ("Option<String>", "a.map(str::to_string)"))
        self.assertEqual(applied(path("Option", ref(PLAIN))), ("Option<Plain>", "a.map(|v| v.clone())"))

    def test_sequences_become_vecs_of_owned_elements(self):
        self.assertEqual(applied(ref({"slice": PLAIN})), ("Vec<Plain>", "a.to_vec()"))
        self.assertEqual(applied({"array": {"type": prim("f32"), "len": "4"}}), ("Vec<f32>", "Vec::from(a)"))
        self.assertEqual(applied(path("Vec", ref(STR))),
                         ("Vec<String>", "a.into_iter().map(|v| v.to_string()).collect::<Vec<_>>()"))
        self.assertEqual(applied(ref({"slice": ref(STR)})),
                         ("Vec<String>", "a.iter().map(|v| (*v).to_string()).collect::<Vec<_>>()"))

    def test_a_slice_of_column_widths_becomes_owned_column_widths(self):
        pair = {"tuple": [ref(STR), prim("f32")]}
        self.assertEqual(applied(ref({"slice": pair}))[0], "Vec<ColumnWidth>")
        for other in [{"tuple": [ref(STR), prim("f64")]}, {"tuple": [ref(PLAIN), prim("f32")]}]:
            self.assertIsNone(convert(ref({"slice": other})))

    def test_options_and_sequences_nest(self):
        self.assertEqual(
            applied(path("Option", {"array": {"type": path("Option", ref(PLAIN)), "len": "2"}})),
            ("Option<Vec<Option<Plain>>>",
             "a.map(|v| v.into_iter().map(|v| v.map(|v| v.clone())).collect::<Vec<_>>())"))

    def test_a_range_becomes_its_bounds_and_names_its_input_once(self):
        self.assertEqual(applied(path("std::ops::Range", prim("usize"))),
                         ("Vec<usize>", "(|r: std::ops::Range<usize>| vec![r.start, r.end])(a)"))
        self.assertEqual(applied(ref(path("RangeInclusive", prim("i32")))),
                         ("Vec<i32>", "(|r: std::ops::RangeInclusive<i32>| vec![*r.start(), *r.end()])(a.clone())"))

    def test_what_cannot_be_owned_is_refused_at_any_depth(self):
        for t in [ref(PLAIN, mutable=True), ref(OPAQUE), STR, {"slice": prim("u8")},
                  ref({"slice": OPAQUE}), ref({"slice": path("std::path::PathBuf")}),
                  path("Vec", ref(prim("u8"), mutable=True)), path("Option", ref(ref(PLAIN, mutable=True))),
                  path("Range", prim("f32")), path("RangeFrom", prim("usize")), {"tuple": [prim("u8")]}]:
            with self.subTest(t=t):
                self.assertIsNone(convert(t))

    def test_a_crates_own_vec_or_range_is_not_the_standard_one(self):
        paths = {"1": {"path": ["other", "Vec"]}}
        self.assertIsNone(convert(path("Vec", prim("u8")), paths))


if __name__ == "__main__":
    unittest.main()
