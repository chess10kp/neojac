"""Event gate tests without a Rune checkout or compiler."""
from pathlib import Path
from subprocess import CompletedProcess
import tempfile
import unittest
from unittest.mock import patch

from verify_events import EXPECTED, check_stage, execute, sources


class EventGate(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.stage = Path(temp.name) / "stage"
        self.host = self.stage / "desktop/src/lib.rs"
        self.host.parent.mkdir(parents=True)
        self.host.write_text("test host")
        self.module = self.stage / "event_handlers.jac"
        self.module.write_text("test adapter")
        self.expected = sources(self.stage)
        self.report = {"staged_sha256": self.expected}
        self.binary = self.stage.parent / "events"
        self.binary.write_text("dummy")

    def test_prepared_stage(self):
        cache = self.stage / ".jac"
        cache.mkdir()
        (cache / "cached").touch()
        check_stage(self.stage, self.expected)
        self.host.write_text("stale")
        with self.assertRaisesRegex(ValueError, "lib.rs"):
            check_stage(self.stage, self.expected)

    def test_redirected_module(self):
        redirected = self.stage.parent / "other"
        self.module.rename(redirected)
        self.module.symlink_to(redirected)
        with self.assertRaisesRegex(ValueError, "redirected"):
            check_stage(self.stage, self.expected)

    def test_extra_module_after_compile(self):
        def build(*args, **kwargs):
            (self.stage / "extra.jac").touch()
        with patch("verify_events.subprocess.run", side_effect=build) as run:
            with self.assertRaisesRegex(ValueError, "extra.jac"):
                execute(self.report, self.stage, self.binary, 1)
            run.assert_called_once()

    def test_incomplete_or_failed_trace(self):
        valid = "\n".join(EXPECTED) + "\n"
        for code, out, err in [(0, EXPECTED[0], ""), (1, valid, ""), (0, valid, "warning")]:
            result = CompletedProcess([], code, out, err)
            with self.subTest(result=result), patch("verify_events.subprocess.run", side_effect=[None, result]):
                with self.assertRaisesRegex(RuntimeError, "event test returned"):
                    execute(self.report, self.stage, self.binary, 1)
                self.assertNotIn("binary", self.report)


if __name__ == "__main__":
    unittest.main()
