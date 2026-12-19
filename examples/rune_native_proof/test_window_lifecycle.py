"""Verify the checked-in X11 close lifecycle evidence offline."""
import json
import unittest

from verify_window_lifecycle import ROOT, validate_record


class WindowLifecycleEvidence(unittest.TestCase):
    def setUp(self):
        self.compiler = json.loads((ROOT / "component-evidence.json").read_text())["compiler"]
        self.record = json.loads((ROOT / "window-lifecycle-evidence.json").read_text())

    def test_release(self):
        validate_record(self.record, self.compiler)

    def test_deferred_close_requires_confirmation(self):
        self.record["live"]["cases"]["defer"]["stdout"].remove("confirmed")
        with self.assertRaisesRegex(ValueError, "lifecycle execution"):
            validate_record(self.record, self.compiler)


if __name__ == "__main__":
    unittest.main()
