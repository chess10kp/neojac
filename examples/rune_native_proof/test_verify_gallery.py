"""Verify staged gallery inputs and execution gates without invoking neojac."""
from pathlib import Path
from subprocess import CompletedProcess
import tempfile
import unittest
from unittest.mock import patch

from verify_gallery import GALLERY, check_stage, execute, source_hashes


class GalleryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.stage = Path(temp.name).resolve() / "stage"
        self.main = self.stage / GALLERY / "main.jac"
        self.main.parent.mkdir(parents=True)
        self.main.write_text("test")
        self.host = self.stage / "libraries/rune_api/native/src/lib.rs"
        self.host.parent.mkdir(parents=True)
        self.host.write_text("pub use rune_kit::Divider;")
        (self.host.parent.parent / "Cargo.lock").write_text("lock")
        self.expected = source_hashes(self.stage)
        self.binary = self.stage.parent / "gallery"
        self.binary.write_text("fixture")

    def test_skip_compiler_output(self):
        cache = self.main.parent / ".jac"
        cache.mkdir()
        (cache / "state").touch()
        check_stage(self.stage, self.expected)

    def test_reject_stale_exports(self):
        self.host.write_text("")
        with self.assertRaisesRegex(ValueError, "lib.rs"), patch("verify_gallery.subprocess.run") as run:
            execute(self.stage, self.expected, self.binary, 1)
        run.assert_not_called()

    def test_reject_changed_lock(self):
        (self.host.parent.parent / "Cargo.lock").write_text("changed")
        with self.assertRaisesRegex(ValueError, "Cargo.lock"):
            check_stage(self.stage, self.expected)

    def test_reject_redirected_sources(self):
        original = self.stage.parent / "source.jac"
        self.main.rename(original)
        self.main.symlink_to(original)
        with self.assertRaisesRegex(ValueError, "redirected"):
            check_stage(self.stage, self.expected)

    def test_detect_new_sources_during_build(self):
        def build(*args, **kwargs):
            (self.main.parent / "extra.jac").touch()
        with patch("verify_gallery.subprocess.run", side_effect=build) as run:
            with self.assertRaisesRegex(ValueError, "extra.jac"):
                execute(self.stage, self.expected, self.binary, 1)
            run.assert_called_once()

    def test_only_exact_trace_passes(self):
        expected = "AccordionItem\nDivider\nListItem\n"
        for stdout, stderr in [(expected, ""), ("Divider\n", ""), (expected, "warning")]:
            result = CompletedProcess([], 0, stdout, stderr)
            with self.subTest(stdout=stdout, stderr=stderr), patch(
                    "verify_gallery.subprocess.run", side_effect=[None, result]):
                if stdout == expected and not stderr:
                    report = execute(self.stage, self.expected, self.binary, 1)
                    self.assertEqual(report["stdout"], expected.splitlines())
                else:
                    with self.assertRaisesRegex(RuntimeError, "unexpected gallery"):
                        execute(self.stage, self.expected, self.binary, 1)


if __name__ == "__main__":
    unittest.main()
