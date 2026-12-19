"""Verify component staging without building the native library."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import stage_runtime as stage


class RuntimeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.stage = self.root / "app"
        self.lib = self.stage / stage.PACKAGE
        self.host = self.lib / "native/src/lib.rs"
        (self.lib / "impl").mkdir(parents=True)
        self.host.parent.mkdir(parents=True)
        self.host.write_bytes(b"// base\n")
        (self.lib / "__init__.jac").write_text("def Col -> El;\n")
        (self.lib / "archwire.jac").write_text(
            "graph import {\n    native ++> __init__ { El, col, el, text, on_press }\n}\n")
        self.enterContext(patch.object(stage, "module_imports", return_value={
            "native_driver.jac": b"import from native_tasks { TaskLease }\n"}))
        self.fmt = self.enterContext(patch.object(stage.subprocess, "run"))

    def test_exact_extensions_and_modules(self):
        inputs = stage.attach(self.stage)
        self.fmt.assert_called_once()
        expected = b"// base\n" + b"".join(
            b"\n" + (stage.ROOT / name).read_bytes() for name in stage.EXTENSIONS)
        self.assertEqual(self.host.read_bytes(), expected)
        self.assertIn(b"pub struct NativeLifecycleWindow", expected)
        self.assertEqual(len(inputs), len(set(inputs)))
        for module in stage.MODULES:
            self.assertTrue((self.lib / (module + ".jac")).is_file())
            self.assertTrue((self.lib / "impl" / (module + ".impl.jac")).is_file())
        handlers = (self.lib / "event_handlers.jac").read_text()
        self.assertNotIn("import from native {", handlers)
        self.assertNotIn("import from desktop {", handlers)

        wires = (self.lib / "archwire.jac").read_text()
        self.assertIn("native ++> event_handlers { EventScope,", wires)
        self.assertIn("WheelSnapshot", wires)
        self.assertIn("FileDropSnapshot", wires)
        self.assertIn("MagnifySnapshot", wires)
        self.assertIn("RotateSnapshot", wires)
        self.assertIn("def on_wheel", handlers)
        self.assertIn("def on_drop_files", handlers)
        self.assertIn("native_tasks ++> native_driver { TaskLease }", wires)
        self.assertIn("desktop_asyncio ++> desktop_driver { desktop_asyncio, asyncio_turn }", wires)
        self.assertNotIn("desktop ++>", wires)
        for module in ("markup", "markup_tree"):
            self.assertTrue((self.lib / (module + ".jac")).is_file())
            self.assertTrue((self.lib / "impl" / (module + ".impl.jac")).is_file())
        self.assertIn("native_ui ++> markup { NativeRoot, dispatch }", wires)
        self.assertIn("markup_tree ++> markup { Node, parse_markup }", wires)
        self.assertIn("layer markup { markup_tree | markup; }", wires)
        self.assertNotIn("import from native {", (self.lib / "__init__.jac").read_text())

    def test_import_syntax(self):
        wires = []
        source = b"import from native {\n El,\n text,\n}\nimport from typing { Iterable }\n"
        self.assertEqual(stage.package_wires("view", source, wires), b"import from typing { Iterable }\n")
        self.assertEqual(wires, ["    native ++> view { El, text }"])
        with self.assertRaises(ValueError):
            stage.package_wires("view", b"import from native { El as Element }\n", wires)

    def test_reject_duplicate_attachment(self):
        stage.attach(self.stage)
        before = stage.source_hashes(self.stage)
        with self.assertRaises(FileExistsError):
            stage.attach(self.stage)
        stage.check_stage(self.stage, before)

    def test_failed_stage_cleanup_and_existing_output(self):
        out = self.root / "output"
        args = ["stage_runtime", "--rune-source", ".", "--rustdoc", ".", "--output", str(out)]
        with patch.object(stage.sys, "argv", args), patch.object(stage, "populate", side_effect=ValueError):
            with self.assertRaises(ValueError):
                stage.main()
            self.assertFalse(out.exists())
            out.mkdir()
            saved = out / "keep"
            saved.touch()
            with self.assertRaises(FileExistsError):
                stage.main()
            self.assertTrue(saved.exists())
