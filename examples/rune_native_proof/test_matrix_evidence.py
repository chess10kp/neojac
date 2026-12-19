"""Coverage record checks, independent of the external Rustdoc checkout."""
import copy
import json
import unittest
from unittest.mock import patch

from parity_report import ROOT, merge_matrix


class MatrixEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.base = json.loads((ROOT / "component-evidence.json").read_text())
        self.kit = json.loads((ROOT / "kit-evidence.json").read_text())
        self.coverage = copy.deepcopy(self.kit["coverage"])

    def merge(self):
        with patch("kit_cases.coverage", return_value=self.coverage):
            merge_matrix(self.base, {"callables": []}, self.kit, None, "kit")

    def test_duplicate_methods_count_once(self):
        self.merge()
        first = copy.deepcopy(self.base["coverage"]["families"])
        self.merge()
        self.assertEqual(first, self.base["coverage"]["families"])
        self.assertEqual(len(first["rune_kit::PaneState"]["direct"]), 19)
        for family in first.values():
            self.assertEqual(len(family["direct"]), len(set(family["direct"])))

    def test_reject_replaced_host_and_self_reported_lock(self):
        with patch.dict(self.kit["staged_sha256"], {"desktop/src/lib.rs": "a" * 64}):
            with self.assertRaises(ValueError):
                self.merge()
        self.kit["allowed_locks"].append("a" * 64)
        self.kit["lock_after_sha256"] = "a" * 64
        with self.assertRaises(ValueError):
            self.merge()

    def test_reject_missing_layout_generator(self):
        for name in ("builder_cases.py", "kit_cases.py", "verify_components.py"):
            with self.subTest(name=name), patch.dict(self.kit["sha256"]):
                self.kit["sha256"].pop("examples/rune_native_proof/" + name, None)
                with self.assertRaisesRegex(ValueError, "missing source fingerprints"):
                    self.merge()

    def test_reject_missing_run_or_changed_inputs(self):
        for field in ("stdout", "binary", "matrix_sha256", "compiler", "lock_after_sha256",
                      "lock_before_sha256", "revision"):
            with self.subTest(field=field), patch.dict(self.kit, {field: ""}):
                with self.assertRaises(ValueError):
                    self.merge()
        self.kit["coverage"]["state_assertions"] = 0
        with self.assertRaises(ValueError):
            self.merge()


if __name__ == "__main__":
    unittest.main()
