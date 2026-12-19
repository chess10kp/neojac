"""Reject tampering with staged and checked-in inputs to direct call records."""
import json
import unittest
from unittest.mock import patch

from parity_report import ROOT, merge_matrix


class DirectEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.base = json.loads((ROOT / "component-evidence.json").read_text())
        self.record = json.loads((ROOT / "el-evidence.json").read_text())

    def merge(self):
        with patch("el_cases.coverage", return_value=self.record["coverage"]):
            merge_matrix(self.base, {"callables": []}, self.record, None, "el")

    def test_release_record(self):
        self.merge()
        self.assertIn("rune::InlineIcon", self.base["coverage"]["families"])

    def test_reject_changed_stage(self):
        for name in ("desktop/build.rs", "desktop/src/lib.rs", "desktop/src/main.rs",
                     "import_smoke.jac", "desktop/extra.c"):
            with self.subTest(name=name), patch.dict(self.record["staged_sha256"], {name: "f"*64}):
                with self.assertRaisesRegex(ValueError, "unexpected staged bindings"):
                    self.merge()

    def test_reject_missing_adapter_sources(self):
        for name in ("el_adapter.rs", "model_cases.py", "verify_models.py", "verify_el.py",
                     "generated_exports/inventory.json", "desktop/src/main.rs"):
            with self.subTest(name=name), patch.dict(self.record["sha256"]):
                del self.record["sha256"]["examples/rune_native_proof/" + name]
                with self.assertRaisesRegex(ValueError, "missing source fingerprints"):
                    self.merge()

    def test_reject_metadata_drift(self):
        for key in ("inventory_target", "counts", "rustdoc_sha256"):
            with self.subTest(key=key), patch.dict(self.record, {key: None}):
                with self.assertRaisesRegex(ValueError, "unexpected export inventory"):
                    self.merge()


if __name__ == "__main__":
    unittest.main()
