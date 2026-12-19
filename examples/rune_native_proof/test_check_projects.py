"""Mutation tests for the offline staged release checks."""
import copy
import json
from pathlib import Path
import tempfile
import unittest

from check_projects import PACKAGE, ROOT, stage_project, validate


class ProjectTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory() as tmp:
            cls.hashes = stage_project(Path(tmp).resolve(), "windows")
        cls.record = json.loads((ROOT / "window-config-evidence.json").read_text())

    def test_release(self):
        validate("windows", self.hashes, self.record)

    def test_added_or_changed_input(self):
        for name in ("examples/rune_windows/main.jac", "examples/rune_windows/extra.jac",
                     f"{PACKAGE}/native/src/lib.rs", f"{PACKAGE}/archwire.jac"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "inputs changed"):
                validate("windows", self.hashes | {name: "0" * 64}, self.record)

    def test_reject_stale_lock_and_release(self):
        record = copy.deepcopy(self.record)
        record["closure"]["staged_lock_sha256"] = "0" * 64
        with self.assertRaises(ValueError):
            validate("windows", self.hashes, record)
        for key in ("binary_sha256", "revision", "stdout", "normalized_manifest_sha256"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                validate("windows", self.hashes, self.record | {key: ""})
