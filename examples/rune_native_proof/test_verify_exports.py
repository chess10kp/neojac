"""Lightweight staging checks. No compiler, Cargo, or Rune checkout required."""
import hashlib
from pathlib import Path
import tempfile
import unittest

from verify_exports import LOCK, SMOKE, check_prepared, sources, split_imports


class PreparedExportTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.stage = Path(temp.name)
        self.host = self.stage / "desktop/src/lib.rs"
        self.host.parent.mkdir(parents=True)
        self.host.write_bytes(b"pub use rune::El;\npub use rune::Env as RuneEnv;\n")
        (self.stage / LOCK).write_bytes(b"git lock")
        (self.stage / SMOKE).write_bytes(b"import from desktop { RuneEnv }\n")
        self.locks = [hashlib.sha256(data).hexdigest() for data in (b"git lock", b"resolved lock")]
        self.expected = sources(self.stage)

    def test_resolved_lock_and_build_output_allowed(self):
        (self.stage / LOCK).write_bytes(b"resolved lock")
        output = self.stage / "desktop/target/cached"
        output.parent.mkdir()
        output.write_bytes(b"artifact")
        check_prepared(self.expected, self.stage, self.locks)
        (self.stage / LOCK).write_bytes(b"unexpected dependency")
        with self.assertRaisesRegex(ValueError, "Cargo.lock"):
            check_prepared(self.expected, self.stage, self.locks)
        (self.stage / LOCK).unlink()
        with self.assertRaisesRegex(ValueError, "Cargo.lock"):
            check_prepared(self.expected, self.stage, self.locks)

    def test_reject_duplicate_declarations_or_extra_source(self):
        self.host.write_bytes(self.host.read_bytes() + b"pub use rune::Env as RuneEnv;\n")
        with self.assertRaisesRegex(ValueError, "lib.rs"):
            check_prepared(self.expected, self.stage, self.locks)
        self.host.with_name("another.rs").write_text("pub struct Other;")
        with self.assertRaisesRegex(ValueError, "another.rs"):
            check_prepared(self.expected, self.stage, self.locks)

    def test_striped_imports(self):
        source = "import from desktop {\n    A,\n    B,\n    C,\n}\nwith entry {}"
        a, b = split_imports(source, 3, 2)
        self.assertEqual(a, source.replace("    B,\n", ""))
        self.assertEqual(b, source.replace("    A,\n", "").replace("    C,\n", ""))
        self.assertEqual(split_imports(source, 3, 1), [source])
        for bad in (0, 4):
            with self.assertRaises(ValueError):
                split_imports(source, 3, bad)
        with self.assertRaises(ValueError):
            split_imports(source.replace("C,", "B,"), 3, 2)

    def test_reject_stale_jac(self):
        (self.stage / SMOKE).write_text('with entry { print("Rune imports loaded"); }')
        with self.assertRaisesRegex(ValueError, "import_smoke.jac"):
            check_prepared(self.expected, self.stage, self.locks)


if __name__ == "__main__":
    unittest.main()
