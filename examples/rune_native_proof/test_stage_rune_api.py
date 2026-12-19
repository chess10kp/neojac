"""Check the expanded package stager without Cargo, rustdoc or neojac."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import stage_rune_api as api


class StageTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        repo = self.root / "source"
        self.lib = repo / api.PACKAGE
        self.app = repo / "examples/consumer"
        self.cache = self.root / "cache"
        self.output = self.root / "stage"
        self.app.mkdir(parents=True)
        self.lib.mkdir(parents=True)
        self.manifest = self.app / "jac.toml"
        self.manifest.write_text('[packages]\nrune_api = { path = "../../libraries/rune_api" }\n')
        (self.app / "main.jac").write_text("import from rune_api.native { Divider }")
        (self.lib / "__init__.jac").write_text("import from native { El }")
        (self.lib / "native/src").mkdir(parents=True)
        (self.lib / "native/src/lib.rs").write_text("pub use rune::El;")
        self.enterContext(patch.object(api, "REPO", repo))
        self.enterContext(patch.object(api, "check_closure", return_value={"target": api.TARGET}))
        self.enterContext(patch.object(api, "stage_exports", side_effect=self.exports))

    @staticmethod
    def exports(source, cache, stage, rustdoc):
        (stage / "desktop/src").mkdir(parents=True)
        (stage / "desktop/src/lib.rs").write_text("pub use rune::El;\npub use rune_kit::Divider;")
        (stage / "import_smoke.jac").touch()
        return dict(inventory_target=api.TARGET, revision="test", rustdoc_sha256={}, counts={"probe": 1})

    def create(self):
        return api.create(self.root, self.root, self.app, self.cache, self.output)

    def test_expanded_package_is_relocated_once(self):
        (self.app / ".jac").mkdir()
        (self.app / ".jac/build").touch()
        (self.app / "native").mkdir()
        (self.app / "native/other.rs").touch()
        result = self.create()
        library = Path(result["package"])
        consumer = Path(result["consumer"])
        self.assertEqual(library, (consumer / "../../libraries/rune_api").resolve())
        self.assertEqual((consumer / "jac.toml").read_bytes(), self.manifest.read_bytes())
        self.assertFalse((consumer / ".jac").exists())
        self.assertTrue((consumer / "native/other.rs").is_file())
        self.assertFalse((self.output / "import_smoke.jac").exists())
        self.assertFalse((self.output / "desktop").exists())
        host = library / "native/src/lib.rs"
        self.assertEqual(host.read_text().count("pub use rune_kit::Divider;"), 1)
        self.assertEqual((self.lib / "native/src/lib.rs").read_text(), "pub use rune::El;")
        self.assertEqual(result["staged_sha256"]["libraries/rune_api/native/src/lib.rs"],
                         api.digest(host))

    def test_existing_destination_preserved(self):
        self.output.mkdir()
        (self.output / "file").touch()
        with self.assertRaises(FileExistsError):
            self.create()
        self.assertTrue((self.output / "file").is_file())

    def test_invalid_path_and_cleanup(self):
        self.manifest.write_text('[packages]\nrune_api = { path = "../other" }')
        with self.assertRaisesRegex(ValueError, "relative package"):
            self.create()
        self.assertFalse(self.output.exists())

    def test_invalid_package_shape(self):
        for value in ('"1.0"', '{ path = 5 }'):
            with self.subTest(value=value):
                self.manifest.write_text("[packages]\nrune_api = " + value)
                with self.assertRaisesRegex(ValueError, "relative package"):
                    self.create()

    def test_unstaged_dependency(self):
        with self.manifest.open("a") as out:
            out.write('other = { path = "../other" }\n')
        with self.assertRaisesRegex(ValueError, "additional path"):
            self.create()

    def test_avoid_recursive_copy(self):
        self.output = self.app / "dest"
        with self.assertRaisesRegex(ValueError, "outside"):
            self.create()
        self.assertFalse(self.output.exists())

    def test_reject_redirected_sources(self):
        (self.app / "alias.jac").symlink_to(self.app / "main.jac")
        with self.assertRaisesRegex(ValueError, "symlink"):
            self.create()
        self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
