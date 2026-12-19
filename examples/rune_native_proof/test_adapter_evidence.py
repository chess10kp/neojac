"""Audit the recorded Linux adapter examples without building the engine."""
import hashlib
import json
import unittest

from verify_events import REPO, ROOT, REV, digest, sources
from verify_services import APP, TRACE, calls
from verify_window_config import STAGED_LOCK


class AdapterEvidence(unittest.TestCase):
    def record(self, name):
        record = json.loads((ROOT / f"{name}-evidence.json").read_text())
        self.assertEqual(record["revision"], REV)
        self.assertIn("linux-x86_64", record["compiler"])
        for path, saved in record["sha256"].items():
            src = REPO / path
            self.assertTrue(src.resolve().is_relative_to(REPO))
            self.assertEqual(saved, digest(src), path)
        self.assertIn(str((ROOT / f"verify_{name}.py").relative_to(REPO)), record["sha256"])
        return record

    def test_shortcuts(self):
        record = self.record("shortcuts")
        expected = {"desktop/" + path: value for path, value in sources(ROOT / "desktop").items()}
        expected["shortcuts.jac"] = digest(ROOT / "shortcuts.jac")
        inputs = [*expected, "chord_adapter.rs", "verify_shortcuts.py", "verify_events.py",
                  "prepare_view_engine.py", "rune-view-outcomes.patch"]
        self.assertEqual(set(record["sha256"]), {str((ROOT / f).relative_to(REPO)) for f in inputs})
        body = (ROOT / "desktop/src/lib.rs").read_bytes() + b"\n" + (ROOT / "chord_adapter.rs").read_bytes()
        expected["desktop/src/lib.rs"] = hashlib.sha256(body).hexdigest()
        expected["desktop/Cargo.lock"] = STAGED_LOCK
        staged = record["staged_sha256"]
        self.assertRegex(staged["desktop/Cargo.toml"], r"^[a-f0-9]{64}$")
        self.assertNotEqual(staged["desktop/Cargo.toml"], expected["desktop/Cargo.toml"])
        expected["desktop/Cargo.toml"] = staged["desktop/Cargo.toml"]
        self.assertEqual(staged, expected)
        self.assertRegex(record["binary"], r"^[a-f0-9]{64}$")
        self.assertEqual(record["stdout"], ["chord queries passed", "platform bindings passed"])

    def test_services(self):
        record = self.record("services")
        methods, checks = calls((REPO / APP / "main.jac").read_text())
        self.assertEqual(record["coverage"]["adapter_calls"], methods)
        self.assertEqual(record["coverage"]["state_assertions"], checks)
        self.assertEqual(sum(map(len, methods.values())), 71)
        self.assertEqual(sum(map(len, record["coverage"]["adapter_targets"].values())), 53)
        self.assertRegex(record["binary_sha256"], r"^[a-f0-9]{64}$")
        self.assertEqual(record["stdout"], TRACE)
