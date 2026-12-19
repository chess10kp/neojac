"""Reject partial or mismatched records before generating direct coverage."""
import json
import unittest

from parity_report import ROOT, read_run, verify_sources, verify_run
from window_record import rust_tests


class EvidenceTests(unittest.TestCase):
    def setUp(self):
        self.component, self.window, self.tasks = [
            json.loads((ROOT / f"{stem}-evidence.json").read_text())
            for stem in ("component", "component-window", "task")
        ]

    def reject(self):
        with self.assertRaises(ValueError):
            verify_run(self.component, self.window, self.tasks)

    def test_recorded_run(self):
        self.assertEqual(read_run(ROOT), self.component)

    def test_no_hashes(self):
        with self.assertRaises(ValueError):
            verify_sources({"sha256": {}})
        with self.assertRaises(ValueError):
            verify_sources(self.tasks, ["missing"])

    def test_no_tasks(self):
        self.tasks.update(debug=[], release=[])
        self.reject()

    def test_wrong_tests(self):
        self.window["rust_tests"] = [str(n) for n in range(11)]
        self.reject()
        with self.assertRaises(ValueError):
            rust_tests("test result: ok. 11 passed; 0 failed;")

    def test_fake_captions(self):
        self.window["caption_sha256"] = list("abcd")
        self.reject()
        self.window["caption_sha256"] = ["0"*64] * 4
        self.reject()

    def test_no_layout_checks(self):
        self.component["rune"][6] = "0"
        self.reject()

    def test_other_executable(self):
        self.component["binary"] = "0"*64
        self.reject()


if __name__ == "__main__":
    unittest.main()
