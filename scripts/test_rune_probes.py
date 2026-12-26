"""Tests of the direct-call probes, with a stand-in for `neojac check`."""
from pathlib import Path
import sys
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent))
import gen_rune_exports as gen
import rune_probes


def fn(*inputs, output=None, params=()):
    return {"sig": {"inputs": [list(i) for i in inputs], "output": output},
            "generics": {"params": list(params), "where_predicates": []}}


def closure(*inputs, output=None):
    args = {"parenthesized": {"inputs": list(inputs), "output": output}}
    return {"impl_trait": [{"trait_bound": {"trait": {"path": "FnOnce", "args": args}}}]}


def ref(t, mutable=False):
    return {"borrowed_ref": {"type": t, "is_mutable": mutable, "lifetime": None}}


def written(method):
    doc = {"index": {}, "paths": {"1": {"path": ["rune", "Tx"]}}}
    impl = {"for": {"resolved_path": {"path": "Tx", "id": 1, "args": None}}, "generics": {"params": []}}
    return rune_probes._variants(doc, {"rune::Tx": "Tx"}, method, impl, method="then")


def fake_check(bad, on_line=True):
    """A run_check that rejects the lines holding `bad`, naming their lines only if `on_line`."""
    def run_check(project):
        lines = (project / "main.jac").read_text().splitlines()
        errors = [
            {"severity": "ERROR", "code": "E5138", "msg": "cannot be bound",
             "span": {"file": "main.jac", "line": n if on_line else 1}}
            for n, line in enumerate(lines, 1) if bad in line
        ]
        return int(bool(errors)), errors, ""
    return run_check


class ProbeTests(unittest.TestCase):
    def test_a_stored_callback_is_written_with_borrows_and_the_state_named(self):
        state = {"name": "S", "kind": {"type": {"bounds": []}}}
        method = fn(("self", ref({"generic": "Self"}, True)),
                    ("f", closure(ref({"generic": "S"}, True), ref({"primitive": "str"}),
                                  output={"primitive": "bool"})), params=[state])
        source, imports = written(method)[0]
        self.assertEqual(
            source, "lambda (r: &mut Tx) { r.then[App](lambda (a0: &mut App, a1: str) -> bool { return True; }); }")
        self.assertIn(("rune_api.native", "Tx"), imports)

    def test_a_type_jac_cannot_name_leaves_the_method_out(self):
        unknown = {"resolved_path": {"path": "Private", "id": 9, "args": None}}
        self.assertEqual(written(fn(("self", {"generic": "Self"}), ("f", closure(unknown)))), [])

    def probes(self, *names):
        return {name: [(f"lambda {{ {name}(); }}", set())] for name in names}

    def check(self, run_check, probes):
        import tempfile
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(rune_probes, "run_check", run_check):
            return rune_probes.run(Path(folder), probes)

    def test_one_failing_probe_does_not_fail_its_batch(self):
        for on_line in (True, False):
            with self.subTest(on_line=on_line):
                out = self.check(fake_check("broken", on_line), self.probes("a", "broken", "c"))
                self.assertEqual({k: v["status"] for k, v in out.items()},
                                 {"a": "direct", "broken": "failed", "c": "direct"})

    def test_a_later_way_of_writing_the_call_can_pass(self):
        probes = {"a": [("lambda { broken(); }", set()), ("lambda { fine(); }", set())]}
        self.assertEqual(self.check(fake_check("broken"), probes)["a"],
                         {"status": "direct", "source": "lambda { fine(); }"})

    def test_a_failure_that_is_not_the_probes_raises(self):
        span = {"file": "main.jac", "line": 1}
        for status, errors, output in (
            (-9, [], ""),
            (1, [], "cargo failed"),
            (1, [{"code": "E1", "msg": "x", "span": span}], "OSError: No space left on device"),
            (1, [{"code": "E1", "msg": "x", "span": {"file": "ui.jac", "line": 1}}], ""),
        ):
            with self.subTest(status=status, output=output), self.assertRaises(rune_probes.ProbeError):
                self.check(lambda project: (status, errors, output), self.probes("a"))


if __name__ == "__main__":
    unittest.main()
