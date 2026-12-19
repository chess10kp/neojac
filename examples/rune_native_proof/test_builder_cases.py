"""Regression cases for public Rune builder selection and generated layout checks."""

import unittest
from builder_cases import generate, scalar_builders


def document():
    index = {
        "10": {"inner": {"struct": {"impls": [11, 12]}}},
        "11": {"inner": {"impl": {"trait": None, "items": [13, 14, 15, 16, 17]}}},
        "12": {"inner": {"impl": {"trait": {"name": "Other"}, "items": [18]}}},
    }
    for i, name, args in [
        (13, "virtualize", ["f32"]), (14, "absolute", ["f32", "f32"]),
        (15, "disabled", ["bool"]), (16, "private", []), (17, "callback", []),
        (18, "from_trait", []),
    ]:
        inputs = [["self", {"generic": "Self"}]]
        inputs.extend(["a", {"primitive": kind}] for kind in args)
        if i == 17:
            inputs.append(["f", {"impl_trait": []}])
        index[str(i)] = {"name": name, "visibility": "crate" if i == 16 else "public",
                         "inner": {"function": {"sig": {"inputs": inputs,
                                                        "output": {"generic": "Self"}}}}}
    return {"index": index, "paths": {"10": {"kind": "struct", "path": ["rune", "el", "El"]}}}


class BuilderCases(unittest.TestCase):
    def test_selects_public_inherent_builders(self):
        self.assertEqual(dict(scalar_builders(document())), {
            "virtualize": "1.0", "absolute": "1.0, 1.0", "disabled": "True",
        })

    def test_generated_cases_match_counts_and_preconditions(self):
        code, matrix = generate(document())
        self.assertIn("scroll_viewport(growth_stack().virtualize(20.0))", code)
        self.assertIn("el().absolute(1.0, 1.0)", code)
        self.assertIn("el().disabled(True)", code)
        self.assertEqual(code.count("    check_layout("), len(matrix["rune::El"]) + len(matrix) - 1)
        for family, methods in matrix.items():
            self.assertEqual(len(set(methods)), len(methods), family)

    def test_new_primitive_requires_explicit_choice(self):
        data = document()
        data["index"]["15"]["inner"]["function"]["sig"]["inputs"][1][1]["primitive"] = "char"
        with self.assertRaisesRegex(ValueError, "char"):
            generate(data)


if __name__ == "__main__":
    unittest.main()
