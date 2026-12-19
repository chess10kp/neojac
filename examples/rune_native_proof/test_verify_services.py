"""Tests for adapter accounting and the service execution gate."""
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from verify_services import APP, MANIFEST, REPO, TRACE, calls, execute, source_hashes


class ServiceTests(unittest.TestCase):
    def test_service_receivers(self):
        methods, checks = calls((REPO / APP / "main.jac").read_text())
        self.assertIn("add_overlay", methods["NativeWindow"])
        self.assertIn("replace_text", methods["NativeAppHandle"])
        self.assertIn("replace_text", methods["NativeOverlayHandle"])
        self.assertIn("has_placement", methods["NativeOverlay"])
        self.assertNotIn("takes_keys", methods["NativeOverlay"])
        self.assertNotIn("is_none", methods["NativeAppHandle"])
        self.assertNotIn("summary", methods["NativeOverlayHandle"])
        self.assertEqual(checks, 28)

    def test_reject_conditional(self):
        for expr in ("True or NativeOverlay.new(1,2).follows_pointer()",
                     "2 < 0 < NativeOverlay.new(1,2).follows_pointer()", "(obj := True)"):
            with self.assertRaisesRegex(ValueError, "conditional"):
                calls(f"with entry {{ check({expr}); }}")

    def test_verify_manifest_and_trace(self):
        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "stage"
            (stage / APP).mkdir(parents=True)
            manifest = stage / MANIFEST
            manifest.parent.mkdir(parents=True)
            manifest.write_text("test")
            binary = Path(tmp) / "app"
            binary.write_text("stub")
            for code, lines, err in [(0, TRACE, ""), (0, TRACE[:-1], ""), (1, TRACE, ""), (0, TRACE, "error")]:
                report = {"staged_sha256": source_hashes(stage)}
                result = subprocess.CompletedProcess([], code, "\n".join(lines), err)
                with patch("verify_services.subprocess.run", side_effect=[None, result]):
                    if code or lines != TRACE or err:
                        with self.assertRaises(RuntimeError):
                            execute(stage, report, binary)
                    else:
                        execute(stage, report, binary)
                        self.assertEqual(report["stdout"], TRACE)
                        self.assertNotIn(str(MANIFEST), report["staged_sha256"])
            report = {"staged_sha256": source_hashes(stage)}
            with patch("verify_services.subprocess.run", side_effect=lambda *a, **k: manifest.write_text("stale")) as run:
                with self.assertRaisesRegex(ValueError, "Cargo.toml"):
                    execute(stage, report, binary)
                run.assert_called_once()


if __name__ == "__main__":
    unittest.main()
