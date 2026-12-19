"""Public enum resolution and generated variant gate checks."""
import re
import unittest

from variant_cases import ASSERTIONS, BUILDERS, EXTRA, MATRIX, variants


def mock_doc():
    return {"root": 0, "index": {
        "0": {"name": "kit", "inner": {"module": {"items": [1, 2]}}},
        "1": {"name": "State", "visibility": "crate", "inner": {"enum": {"variants": []}}},
        "2": {"name": None, "visibility": "public", "inner": {"use": {"name": "State", "id": 3}}},
        "3": {"name": "State", "inner": {"enum": {"variants": [4, 5]}}},
        "4": {"name": "Rest", "inner": {"variant": {"kind": "plain"}}},
        "5": {"name": "Hover", "inner": {"variant": {"kind": "plain"}}},
    }}


class VariantCases(unittest.TestCase):
    def test_follow_public_alias(self):
        self.assertEqual(variants(mock_doc(), "kit::State"), ["Rest", "Hover"])

    def test_reject_ambiguous_or_missing_alias(self):
        doc = mock_doc()
        doc["index"]["1"]["visibility"] = "public"
        for path in ("kit::State", "kit::Missing", "other::State"):
            with self.assertRaises(ValueError):
                variants(doc, path)

    def test_reject_non_unit_or_duplicate_variants(self):
        doc = mock_doc()
        doc["index"]["4"]["name"] = "Hover"
        with self.assertRaisesRegex(ValueError, "invalid variants"):
            variants(doc, "kit::State")
        doc = mock_doc()
        doc["index"]["4"]["inner"]["variant"]["kind"] = {"tuple": [1]}
        with self.assertRaisesRegex(ValueError, "non-unit"):
            variants(doc, "kit::State")

    def test_every_layout_supplies_named_variant(self):
        source = re.sub(r"\s+", "", MATRIX.read_text().split("with entry {")[1])
        source = source.replace(",)", ")")
        cases = re.findall(r'check_layout\("(\w+\.\w+)",([^;]+)\);', source)
        self.assertEqual({name.split(".")[0] for name, expr in cases}, set(BUILDERS))
        self.assertEqual(len(set(name for name, expr in cases)), len(cases))
        for name, expr in cases:
            self.assertEqual(expr, BUILDERS[name.split(".")[0]].replace("{}", name).replace(" ", ""))
        self.assertEqual(source.count('check_layout("'), len(cases) + len(EXTRA))
        self.assertEqual(source.count("ifnot("), len(ASSERTIONS))


if __name__ == "__main__":
    unittest.main()
