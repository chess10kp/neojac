"""Test package staging and Cargo closure validation without invoking a compiler."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from verify_package import (
    COUNTER, LOCK, PACKAGE, PATCH, PIN, REV, check_closure, check_prepared,
    digest, source_hashes,
)


class PreparedPackageTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.stage = Path(temp.name).resolve()
        self.main = self.stage / COUNTER / "main.jac"
        self.main.parent.mkdir(parents=True)
        self.main.write_text("with entry {}")
        self.lock = self.stage / LOCK
        self.lock.parent.mkdir(parents=True)
        self.lock.write_bytes(b"original")
        self.expected = source_hashes(self.stage)
        self.refreshed = hashlib.sha256(b"refreshed").hexdigest()

    def check(self):
        check_prepared(self.stage, self.expected, self.refreshed)

    def test_only_known_locks(self):
        self.check()
        self.lock.write_bytes(b"refreshed")
        self.check()
        self.lock.write_bytes(b"unknown")
        with self.assertRaisesRegex(ValueError, "Cargo.lock"):
            self.check()
        self.lock.unlink()
        with self.assertRaisesRegex(ValueError, "Cargo.lock"):
            self.check()

    def test_build_cache_and_docs_can_differ(self):
        cache = self.main.parent / ".jac"
        cache.mkdir()
        (cache / "cached.jac").touch()
        (self.main.parent / "README.md").touch()
        self.check()

    def test_extra_and_stale_sources(self):
        extra = self.lock.with_name("build.rs")
        extra.touch()
        with self.assertRaisesRegex(ValueError, "build.rs"):
            self.check()
        extra.unlink()
        self.main.write_text("changed")
        with self.assertRaisesRegex(ValueError, "main.jac"):
            self.check()

    def test_redirected_file(self):
        copy = self.stage / "copy"
        self.main.rename(copy)
        self.main.symlink_to(copy)
        with self.assertRaisesRegex(ValueError, "redirected"):
            self.check()


class PackageClosureTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.stage = Path(temp.name).resolve()
        native = self.stage / PACKAGE / "native"
        native.mkdir(parents=True)
        (self.stage / LOCK).touch()
        engine = self.stage / f"{REV}-{digest(PATCH)[:16]}" / "crates"
        self.paths = {"root": native}
        for name in ("rune", "rune-kit", "rune-core", "rune-edit", "winit"):
            self.paths[name] = engine / name
        self.features = {
            "root": ["default", "proof-counters", "view-outcomes"],
            "rune": ["embedded-fonts"],
        }
        self.sources = {"winit": f'git+{PIN["repository"]}?rev={REV}#{REV}'}

    def check(self):
        packages = []
        nodes = []
        for key, path in self.paths.items():
            packages.append({"id": key, "name": key.split("@")[0], "version": "1",
                             "manifest_path": str(path / "Cargo.toml"),
                             "source": self.sources.get(key)})
            nodes.append({"id": key, "features": self.features.get(key, []),
                          "dependencies": list(self.paths)[1:] if key == "root" else []})
        graph = {"packages": packages, "resolve": {"nodes": nodes, "root": "root"}}
        with patch("verify_package.subprocess.check_output", return_value=json.dumps(graph)):
            return check_closure(self.stage, self.stage)

    def test_reachable_packages(self):
        report = self.check()
        self.assertEqual(report["reachable_packages"], 6)
        self.assertEqual(report["vendor_crates"], {"winit": "1"})
        self.assertEqual(report["rune_crates"]["rune"]["features"], ["embedded-fonts"])

    def test_foreign_engine(self):
        self.paths["rune-core"] = self.stage / "other"
        with self.assertRaisesRegex(ValueError, "patched checkout"):
            self.check()

    def test_duplicate_crate(self):
        self.paths["rune@2"] = self.paths["rune"]
        with self.assertRaisesRegex(ValueError, "more than one"):
            self.check()

    def test_unpinned_vendor(self):
        self.sources["winit"] = "registry+other"
        with self.assertRaisesRegex(ValueError, "vendor source"):
            self.check()

    def test_unexpected_features(self):
        for name in ("rune", "rune-kit", "root"):
            with self.subTest(name=name), patch.dict(self.features, {name: ["extra"]}):
                with self.assertRaisesRegex(ValueError, "features"):
                    self.check()


if __name__ == "__main__":
    unittest.main()
