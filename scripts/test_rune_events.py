"""Tests of the adapters that dispatch Rune events to App, on small rustdoc JSONs."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import gen_rune_exports as gen

SELF = {"generic": "Self"}
STATE = {"generic": "S"}
UNIT_STATE = {"borrowed_ref": {"is_mutable": True, "type": STATE}}
READ_STATE = {"borrowed_ref": {"is_mutable": False, "type": STATE}}
STATIC = {"outlives": "'static"}


def generic(name, bounds=()):
    return {"name": name, "kind": {"type": {"bounds": list(bounds), "is_synthetic": False}}}


def fn_bounds(inputs=(UNIT_STATE,), output=None, trait="Fn", extra=(STATIC,)):
    args = {"parenthesized": {"inputs": list(inputs), "output": output}}
    return [{"trait_bound": {"trait": {"path": trait, "args": args}}}, *extra]


def callback(**kwargs):
    return ["f", {"impl_trait": fn_bounds(**kwargs)}]


def function(inputs, output=None, params=()):
    return {"sig": {"inputs": inputs, "output": output}, "generics": {"params": list(params), "where_predicates": []}}


def adapt(kind, items, owner_params=(), owner="Owner"):
    """What gen.callbacks writes and decides for x::Owner's methods, or for free functions of x."""
    index = {"0": {"name": "x", "visibility": "public", "inner": {"module": {"items": []}}}}
    paths, resolved = {}, []
    ids = []
    for n, (name, body) in enumerate(items):
        ident = str(10 + n)
        ids.append(int(ident))
        index[ident] = {"name": name, "visibility": "public", "attrs": [], "inner": {"function": body}}
        if kind == "function":
            paths[ident] = {"kind": "function", "path": ["x", name]}
            resolved.append(("rune", [name], "function", f"x::{name}", name))
    if kind == "struct":
        applied = [{"type": {"generic": p["name"]}} for p in owner_params]
        impl_for = {"resolved_path": {"path": owner, "id": 1, "args": {"angle_bracketed": {"args": applied}}}}
        generics = {"params": list(owner_params), "where_predicates": []}
        index["1"] = {"name": owner, "visibility": "public", "inner": {"struct": {"generics": generics, "impls": [2]}}}
        index["2"] = {"name": None, "visibility": "default",
                      "inner": {"impl": {"trait": None, "for": impl_for, "generics": generics, "items": ids}}}
        paths["1"] = {"kind": "struct", "path": ["x", owner]}
        resolved.append(("rune", [owner], "struct", f"x::{owner}", owner))
    data = {"root": 0, "index": index, "paths": paths}
    decisions = {}
    out = dict(gen.callbacks(lambda name, required=True: data, resolved, decisions=decisions))
    return out, {name or key.split("::")[-1]: why for (key, name), why in decisions.items()}


class EventAdapterTests(unittest.TestCase):
    def test_an_owner_generic_over_the_state_is_specialized_to_app(self):
        out, _ = adapt("struct", [
            ("on_open", function([["self", SELF], callback()], SELF)),
            ("bind", function([callback()], SELF)),
        ], [generic("S", [STATIC])])
        self.assertIn("(b: Owner<App>, f: impl Fn() -> i64 + 'static) -> Owner<App> {", out["owner_on_open"])
        self.assertIn("-> Owner<App> {\n    Owner::<App>::bind(move |app: &mut App|", out["owner_bind"])

    def test_an_owner_generic_over_a_value_stays_unadapted(self):
        out, why = adapt("struct", [("on_open", function([["self", SELF], callback()], SELF))], [generic("T")])
        self.assertEqual((out, why["on_open"]), ({}, ("generic_type", None)))

    def test_a_borrowing_receiver_is_returned_to_jac_and_must_keep_the_handler(self):
        mutable = {"borrowed_ref": {"is_mutable": True, "type": SELF}}
        out, why = adapt("struct", [
            ("watch", function([["self", mutable], callback()], params=[generic("S")])),
            ("visit", function([["self", mutable], callback(extra=())], params=[generic("S")])),
            ("count", function([["self", mutable], callback()], {"primitive": "u32"}, [generic("S")])),
        ])
        self.assertIn("(mut b: Owner, f: impl Fn() -> i64 + 'static) -> Owner {", out["owner_watch"])
        self.assertTrue(out["owner_watch"].endswith("; });\n    b\n}\n"))
        self.assertEqual(why["visit"][0], "callback_not_stored")
        self.assertEqual(why["count"][0], "non_consuming_receiver_returns_value")

    def test_a_free_function_takes_values_and_several_named_closures(self):
        name = ["name", {"borrowed_ref": {"is_mutable": False, "type": {"primitive": "str"}}}]
        second = ["g", {"generic": "F"}]
        out, _ = adapt("function", [("listen", function(
            [name, callback(), second], params=[generic("S"), generic("F", fn_bounds())]))])
        source = out["app_listen"]
        self.assertIn("(v0: String, f0: impl Fn() -> i64 + 'static, f1: impl Fn() -> i64 + 'static) {", source)
        self.assertIn("listen(&v0, move |app: &mut App|", source)
        self.assertIn("|| f1()", source)

    def test_closures_that_are_not_event_handlers_say_what_they_are(self):
        u32_type = {"primitive": "u32"}
        lens = {"borrowed_ref": {"is_mutable": True, "type": u32_type}}
        cases = {
            "predicate": (callback(inputs=[READ_STATE], output={"primitive": "bool"}), "callback_state_predicate"),
            "provider": (callback(inputs=[READ_STATE], output=u32_type), "callback_state_value_provider"),
            "label": (callback(inputs=[u32_type], output=u32_type), "callback_value_provider"),
            "lens": (callback(output=lens), "callback_is_lens"),
            "once": (callback(trait="FnOnce"), "callback_is_fn_mut_or_fn_once"),
            "pointer": (["f", {"function_pointer": {}}], "callback_is_fn_pointer"),
            "plain": (["f", u32_type], "no_callback_parameter"),
        }
        out, why = adapt("function", [(name, function([arg], params=[generic("S")])) for name, (arg, _) in cases.items()])
        self.assertEqual(out, {})
        self.assertEqual({name: why[name][0] for name in cases}, {name: reason for name, (_, reason) in cases.items()})

    def test_an_owned_optional_answer_comes_from_jac_and_a_borrowed_one_does_not(self):
        def option(inner):
            args = {"angle_bracketed": {"args": [{"type": inner}]}}
            return {"resolved_path": {"path": "Option", "id": 50, "args": args}}

        borrowed = {"borrowed_ref": {"is_mutable": False, "type": {"primitive": "str"}}}
        out, why = adapt("function", [
            ("copy", function([callback(output=option({"primitive": "u32"}))], params=[generic("S")])),
            ("title", function([callback(output=option(borrowed))], params=[generic("S")])),
        ])
        self.assertIn("f: impl Fn() -> Option<u32> + 'static", out["app_copy"])
        self.assertIn("|app: &mut App| provide(app, None, || f()))", out["app_copy"])
        self.assertEqual(why["title"][0], "unsupported_callback_return")

    def test_a_state_that_must_implement_a_trait_app_may_lack_is_refused(self):
        bound = {"trait_bound": {"trait": {"path": "Model", "args": None}}}
        out, why = adapt("function", [("run", function([callback()], params=[generic("S", [bound])]))])
        self.assertEqual((out, why["run"]), ({}, ("state_has_bounds", "Model")))

    def test_rows_are_asked_for_by_index_and_answered_in_owned_text(self):
        def cow(inner):
            args = {"angle_bracketed": {"args": [{"lifetime": "'a"}, {"type": inner}]}}
            return {"resolved_path": {"path": "Cow", "id": 60, "args": args}}

        label = callback(inputs=[READ_STATE, {"primitive": "usize"}], output=cow({"primitive": "str"}))
        method = function([["self", SELF], label], SELF, [generic("S")])
        out, _ = adapt("struct", [("virtual_row_labels", method)], owner="El")
        self.assertIn("(b: El, f: impl Fn(usize) -> String + 'static) -> El {", out["el_virtual_row_labels"])
        self.assertIn("b.virtual_row_labels(move |_: &App, row| f(row).into())", out["el_virtual_row_labels"])
        other, why = adapt("struct", [("title", method)], owner="El")
        self.assertEqual((other, why["title"][0]), ({}, "callback_state_value_provider"))

    def test_a_borrowed_list_of_text_is_taken_owned(self):
        text = {"borrowed_ref": {"is_mutable": False, "type": {"primitive": "str"}}}
        extensions = ["extensions", {"borrowed_ref": {"is_mutable": False, "type": {"slice": text}}}]
        out, _ = adapt("struct", [("accepts_extensions", function([["self", SELF], extensions], SELF))], owner="El")
        self.assertIn("(b: El, v0: Vec<String>) -> El {", out["el_accepts_extensions"])
        self.assertIn("b.accepts_extensions(&v0.iter().map(String::as_str)", out["el_accepts_extensions"])


if __name__ == "__main__":
    unittest.main()
