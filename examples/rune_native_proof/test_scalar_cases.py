"""Audit scalar calls independently of the release build."""
import ast
import os
from pathlib import Path
import textwrap
import unittest

from scalar_cases import MATRIX, TRACE, coverage, generate

RUSTDOC = os.environ.get("RUSTDOC")


def statements():
    body = MATRIX.read_text().split("\nwith entry {\n")[1].rstrip()
    return ast.parse(textwrap.dedent(body.removesuffix("}"))).body


class ScalarCases(unittest.TestCase):
    def test_only_plain_call_statements(self):
        body = statements()
        for stmt in body:
            self.assertIsInstance(stmt, (ast.Expr, ast.Assign))
            self.assertIsInstance(stmt.value, ast.Call)
        self.assertEqual(ast.literal_eval(body[-1].value.args[0]), TRACE[0])

    def test_arguments_are_literals(self):
        for stmt in statements()[:-1]:
            for node in ast.walk(stmt):
                if isinstance(node, ast.Call):
                    for arg in node.args:
                        self.assertIsInstance(arg, ast.Constant)

    @unittest.skipUnless(RUSTDOC, "set RUSTDOC to the public rustdoc JSON directory")
    def test_matrix_matches_generator(self):
        directory = Path(RUSTDOC)
        self.assertEqual(MATRIX.read_text(), generate(directory)[0])
        families = coverage(directory)["families"]
        self.assertTrue(all(f["direct"] for f in families.values()))


if __name__ == "__main__":
    unittest.main()
