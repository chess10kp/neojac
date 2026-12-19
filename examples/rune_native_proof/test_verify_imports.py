import hashlib
import json
import unittest
from verify_window_config import STAGED_LOCK
from verify_imports import filtered_source
from verify_exports import GENERATED, REPO, ROOT, SMOKE, REV, digest


class ImportTests(unittest.TestCase):
    def test_exact_name(self):
        src = (GENERATED / SMOKE).read_text()
        self.assertEqual(filtered_source(src, [], 355), src)
        part = filtered_source(src, ["Chord"], 355)
        self.assertIn("    ChordMod,", part)
        self.assertNotIn("    Chord,", part)
        self.assertEqual(len(part.splitlines()), len(src.splitlines()) - 1)

    def test_reject_invalid_subsets(self):
        for names in (["bad"], ["A", "A"], ["A", "B"]):
            with self.assertRaises(ValueError):
                filtered_source("    A,\n    B,\n", names, 2)

    def test_recorded_imports(self):
        record = json.loads((ROOT / "imports-evidence.json").read_text())
        inventory = json.loads((GENERATED / "inventory.json").read_text())
        self.assertEqual(record["revision"], REV)
        for key in ("counts", "rustdoc_sha256"):
            self.assertEqual(record[key], inventory[key])
        self.assertEqual(record["excluded"], ["Chord"])
        self.assertEqual(record["imports"], inventory["counts"]["probe"] - 1)
        source = filtered_source((GENERATED / SMOKE).read_text(),
                                 record["excluded"], inventory["counts"]["probe"])
        self.assertEqual(record["entry_sha256"], hashlib.sha256(source.encode()).hexdigest())
        self.assertEqual(record["profile"], "debug")
        self.assertEqual(record["stdout"], ["Rune imports loaded"])
        self.assertEqual(record["allowed_locks"], [digest(ROOT / "desktop/Cargo.lock"), STAGED_LOCK])
        for fingerprint in [record["binary"], *record["neojac_shared_libraries"].values()]:
            self.assertRegex(fingerprint, r"^[0-9a-f]{64}$")
        self.assertIn(record["lock_before_sha256"], record["allowed_locks"])
        self.assertIn(record["lock_after_sha256"], record["allowed_locks"])
        self.assertTrue(record["neojac_shared_libraries"])
        self.assertIn(str((ROOT / "verify_imports.py").relative_to(REPO)), record["sha256"])
        for path, expected in record["sha256"].items():
            self.assertEqual(digest(REPO / path), expected, path)
