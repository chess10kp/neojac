"""Generator and runtime protocol checks. Uses neojac fmt but no Rune checkout."""
import json
import subprocess
import unittest

from kit_cases import Calls, INVENTORY, MATRIX, generate
from verify_kit import TRACE, check_trace


class KitCases(unittest.TestCase):
    def test_matrix_matches(self):
        code, methods, layouts, checks = generate(json.loads(INVENTORY.read_text()))
        self.assertEqual(MATRIX.read_text(), code)
        self.assertEqual(code.count("    check_layout("), layouts)
        self.assertEqual(code.count("    if not ("), checks)
        self.assertEqual(len(methods["rune_kit::PaneState"]), 19)
        self.assertIn("new", methods["rune_kit::AccordionItem"])
        self.assertIn("item", methods["rune_kit::Accordion"])
        self.assertNotIn("item", methods["rune_kit::AccordionItem"])

    def test_nested_local_and_duplicate_calls(self):
        calls = Calls({"Parent": "kit::Parent", "Child": "kit::Child"})
        calls.record("box = Parent.new().child(Child.new().title(1))")
        calls.record("box.add(Child.new())")
        self.assertEqual(calls.methods, {"kit::Parent": {"new", "child", "add"},
                                         "kit::Child": {"new", "title"}})

    def test_unknown_and_conditional_receivers(self):
        for expr in ("Unknown.method()", "True or Kit.new()", "Kit.new() if True else 0"):
            with self.subTest(expr=expr), self.assertRaises(ValueError):
                Calls({"Kit": "kit::Kit"}).record(expr)

    def test_trace(self):
        output = "\n".join(TRACE) + "\n"
        check_trace(subprocess.CompletedProcess([], 0, output, ""))
        for stdout, stderr in ((TRACE[0], ""), (output, "panic"), (output + "extra", "")):
            with self.assertRaises(RuntimeError):
                check_trace(subprocess.CompletedProcess([], 0, stdout, stderr))


if __name__ == "__main__":
    unittest.main()
