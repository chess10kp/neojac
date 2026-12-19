"""Exercise method accounting and the isolated window configuration checks."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from verify_window_config import (
    ADAPTER, INVENTORY, MANIFEST, PACKAGE, REPO, REV, ROOT, STAGED_LOCK, TOOLS, TRACE,
    WINDOWS, calls, digest, execute, expected_closure, forwarded, manifest_digest,
    source_hashes, validate_record,
)


class WindowConfigTests(unittest.TestCase):
    def test_typed_receiver_changes(self):
        families, checks = calls("""with entry {
            panel = NativeWindow.new("a", 120.0, 60.0, Text("x"));
            handle = panel.add_child(NativeWindow.new("b", 50.0, 50.0, Text("y")));
            check("totals" in str(handle.surface_stats().summary()), "summary");
            check(panel.boxed().key() == "a", "erased key");
        }""")
        self.assertEqual(checks, 2)
        self.assertEqual(families["NativeWindow"], {"new", "add_child", "boxed"})
        self.assertEqual(families["WindowHandle"], {"surface_stats"})
        self.assertEqual(families["SurfaceStats"], {"summary"})
        self.assertEqual(families["AnyWindowSpec"], {"key"})

    def test_no_conditional_counting(self):
        with self.assertRaisesRegex(ValueError, "conditional"):
            calls('with entry { check(True or Titlebar.new(36.0).has_controls(), "x"); }')

    def test_adapter_separate_from_rune(self):
        methods, checks = calls((REPO / WINDOWS / "main.jac").read_text())
        self.assertGreaterEqual(checks, 40)
        self.assertIn("add_child", methods["NativeWindow"])
        self.assertNotIn("WindowSpec", methods)
        self.assertIn("launcher_panel", methods["WindowOptions"])

    def test_window_spec_forwarders_are_not_field_updates(self):
        actual = forwarded(ADAPTER.read_text(), {"position", "new", "titlebar", "add_child", "boxed"})
        self.assertEqual(actual, ["boxed", "new", "state", "titlebar"])
        with self.assertRaisesRegex(ValueError, "missing NativeWindow"):
            forwarded(ADAPTER.read_text(), {"nonexistent"})

    def test_pinned_linux_closure(self):
        closure = expected_closure()
        self.assertEqual(len(closure["rune_crates"]), 13)
        self.assertEqual(len(closure["vendor_crates"]), 5)
        self.assertEqual(closure["rune_crates"]["rune"]["features"], ["embedded-fonts"])
        self.assertEqual(closure["native_features"], ["default", "proof-counters", "view-outcomes"])

    def test_normalized_manifest(self):
        cache = Path("/cache")
        engine = cache / f"{REV}-{digest(ROOT / 'rune-view-outcomes.patch')[:16]}"
        text = (REPO / MANIFEST).read_text()
        pin = f'git = "https://github.com/anomalyco/rune"\nrev = "{REV}"'
        for name in ("rune", "rune-kit"):
            text = text.replace(pin, f'path = "{engine}/crates/{name}"', 1)
        text = text.replace('["proof-counters"]', '["proof-counters", "view-outcomes"]')
        text = text.replace('[build-dependencies]', '[build-dependencies]\nblake3 = {version="1", features=["pure"]}')
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "Cargo.toml"
            path.write_text(text)
            self.assertEqual(manifest_digest(cache, path), manifest_digest())
            with self.assertRaisesRegex(ValueError, "path"):
                manifest_digest(Path("/other"), path)
            path.write_text(text.replace("embedded-fonts", "wrong"))
            self.assertNotEqual(manifest_digest(cache, path), manifest_digest())

    def test_saved_release_and_mutations(self):
        tools = {name: digest(ROOT / name) for name in TOOLS}
        staged = {str(folder / name): value for folder in (WINDOWS, PACKAGE)
                  for name, value in source_hashes(REPO / folder).items()}
        hashes = dict(staged)
        for file in [INVENTORY, *(ROOT / name for name in TOOLS)]:
            hashes[str(file.relative_to(REPO))] = digest(file)
        del staged[str(MANIFEST)]
        host = PACKAGE / "native/src/lib.rs"
        content = ((REPO / host).read_bytes() + (ROOT / "generated_exports/exports.rs").read_bytes()
                   + b"\n" + ADAPTER.read_bytes())
        staged[str(host)] = hashlib.sha256(content).hexdigest()
        staged[str(PACKAGE / "native/Cargo.lock")] = STAGED_LOCK
        metadata = json.loads((ROOT / "generated_exports/inventory.json").read_text())
        record = dict(compiler="test", revision=REV, stdout=TRACE, binary_sha256="b" * 64,
                      tools_sha256=tools, sha256=hashes, staged_sha256=staged,
                      normalized_manifest_sha256=manifest_digest(), closure=expected_closure(),
                      counts=metadata["counts"], rustdoc_sha256=metadata["rustdoc_sha256"], coverage={})
        original = digest
        def file_hash(path):
            if path.parent == Path("docs"):
                return metadata["rustdoc_sha256"][path.stem]
            return original(path)
        with patch("verify_window_config.digest", side_effect=file_hash), patch(
                "verify_window_config.coverage", return_value={}):
            self.assertEqual(validate_record(record, Path("docs"), "test"), {})
            for change in (dict(normalized_manifest_sha256="a" * 64),
                           dict(closure=dict(expected_closure(), vendor_crates={})),
                           dict(closure=dict(expected_closure(), staged_lock_sha256="a" * 64)),
                           dict(staged_sha256={**staged, str(host): "a" * 64}),
                           dict(coverage={"extra": True})):
                with self.subTest(change=list(change)), self.assertRaises(ValueError):
                    validate_record(dict(record, **change), Path("docs"), "test")

    def test_release_identity_and_inputs(self):
        record = {"compiler": "test", "revision": REV, "binary_sha256": "a" * 64, "stdout": TRACE}
        for change in (dict(compiler="other"), dict(revision="old"), dict(stdout=TRACE[1:]),
                       dict(binary_sha256="bad")):
            with self.subTest(change=change), self.assertRaisesRegex(ValueError, "unverified"):
                validate_record(dict(record, **change), Path("."), "test")
        with self.assertRaisesRegex(ValueError, "tools changed"):
            validate_record(record, Path("."), "test")

    def test_mismatch_and_trace(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            stage = path / "stage"
            stage.mkdir()
            main = stage / "main.jac"
            main.write_text("test")
            report = {"staged_sha256": source_hashes(stage)}
            binary = path / "program"
            binary.write_text("fixture")
            for lines in (TRACE[:-1], TRACE):
                run = subprocess.CompletedProcess([], 0, "\n".join(lines), "")
                with patch("verify_window_config.subprocess.run", side_effect=[None, run]):
                    if lines == TRACE:
                        execute(stage, report, binary)
                        self.assertEqual(report["stdout"], TRACE)
                    else:
                        with self.assertRaisesRegex(RuntimeError, "windows output"):
                            execute(stage, report, binary)
            main.write_text("changed")
            with patch("verify_window_config.subprocess.run") as run:
                with self.assertRaisesRegex(ValueError, "main.jac"):
                    execute(stage, report, binary)
                run.assert_not_called()


if __name__ == "__main__":
    unittest.main()
