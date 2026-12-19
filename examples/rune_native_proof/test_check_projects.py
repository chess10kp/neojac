"""Staging tests for the offline Rune project check."""
from pathlib import Path
import tempfile
import unittest

from check_projects import APPS, PACKAGE, stage_project


class ProjectTests(unittest.TestCase):
    def test_every_app_stages(self):
        for app in APPS:
            with self.subTest(app=app), tempfile.TemporaryDirectory() as tmp:
                hashes = stage_project(Path(tmp).resolve(), app)
                self.assertIn(f"examples/rune_{app}/main.jac", hashes)
                self.assertIn(f"{PACKAGE}/archwire.jac", hashes)

    def test_unknown_app_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp, self.assertRaises(Exception):
            stage_project(Path(tmp).resolve(), "missing")


if __name__ == "__main__":
    unittest.main()
