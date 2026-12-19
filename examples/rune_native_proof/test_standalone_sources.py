"""Fingerprint and architecture checks for the standalone Jac builds."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from standalone_sources import digest, module_imports, stage_sources


class StagedTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        repo = Path(temp.name)
        root = repo / "fixture"
        stage = repo / "stage"
        root.mkdir()
        stage.mkdir()
        (repo / "stdjac/impl").mkdir(parents=True)
        self.original = root / "example.jac"
        self.original.write_text("with entry {}")
        self.staged = stage / "example.jac"
        (repo / "stdjac/test.jac").write_text("def example;")
        (repo / "stdjac/impl/test.impl.jac").write_text("impl example {}")
        (root / "verify.py").touch()
        (root / "standalone_sources.py").touch()
        with patch("standalone_sources.ROOT", root), patch("standalone_sources.REPO", repo), \
                patch("standalone_sources.__file__", str(root / "standalone_sources.py")):
            self.check = stage_sources(stage, "example.jac", ["test"], root / "verify.py")

    def test_hash_set(self):
        self.assertEqual(set(self.check()), {"fixture/example.jac", "stdjac/test.jac",
                                             "stdjac/impl/test.impl.jac", "fixture/verify.py",
                                             "fixture/standalone_sources.py"})

    def test_staged_copy_changed(self):
        self.staged.write_text("different")
        with self.assertRaisesRegex(ValueError, "example.jac"):
            self.check()

    def test_original_changed(self):
        self.original.write_text("different")
        with self.assertRaisesRegex(ValueError, "example.jac"):
            self.check()


class WireTests(unittest.TestCase):
    def graph(self, **overrides):
        wire = {"from": "module:native_ui", "to": "module:native_tasks",
                "how": "wire", "target": "", "names": ["Frame", "Cell"]}
        wire.update(overrides)
        return json.dumps({"errors": [], "arrows": [{"flows": [wire]}]})

    def test_incomplete_or_invalid_graph(self):
        modules = ["native_ui", "native_tasks"]
        for graph in (self.graph(names=[]), self.graph(target="alias"),
                      self.graph(**{"from": "module:missing"}), json.dumps({"errors": ["bad"]})):
            with self.subTest(graph=graph), patch("standalone_sources.subprocess.check_output",
                                                  return_value=graph), self.assertRaises(ValueError):
                module_imports(modules)

    def test_staged_import_and_archwire_drift(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            root = repo / "fixture"
            stage = repo / "stage"
            root.mkdir()
            stage.mkdir()
            (root / "main.jac").write_text("with entry {}")
            (root / "verify.py").touch()
            helper = root / "standalone_sources.py"
            helper.touch()
            library = repo / "stdjac"
            (library / "impl").mkdir(parents=True)
            graph = library / "archwire.jac"
            graph.write_text("native_ui ++> native_tasks { Frame, Cell }")
            modules = ["native_ui", "native_tasks"]
            for name in modules:
                (library / f"{name}.jac").write_text("def example;")
                (library / f"impl/{name}.impl.jac").write_text("impl example {}")
            with patch("standalone_sources.ROOT", root), patch("standalone_sources.REPO", repo), \
                    patch("standalone_sources.__file__", str(helper)), \
                    patch("standalone_sources.subprocess.check_output", return_value=self.graph()):
                check = stage_sources(stage, "main.jac", modules, root / "verify.py")
            target = stage / "native_tasks.jac"
            expected = "import from native_ui { Frame, Cell }\ndef example;"
            self.assertEqual(target.read_text(), expected)
            self.assertEqual(check()["stdjac/archwire.jac"], digest(graph))
            self.assertEqual(check()["stdjac/native_tasks.jac"], digest(library / target.name))
            target.write_text("def example;")
            with self.assertRaisesRegex(ValueError, "native_tasks.jac"):
                check()
            target.write_text(expected)
            graph.write_text("different")
            with self.assertRaisesRegex(ValueError, "archwire.jac"):
                check()


if __name__ == "__main__":
    unittest.main()
