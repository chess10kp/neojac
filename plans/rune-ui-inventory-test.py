import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class InventoryTest(unittest.TestCase):
    def run_inventory(self, private, index=None, evidence=None):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "rune.json"
            path.write_text(json.dumps({
                "root": 0, "format_version": 57, "includes_private": private,
                "index": index or {"0": {"crate_id": 0}},
                "paths": {
                    "1": {"crate_id": 0, "path": ["rune", "El"], "kind": "struct"},
                    "2": {"crate_id": 1, "path": ["std", "String"], "kind": "struct"},
                },
            }))
            flags = []
            if evidence:
                record = Path(temp) / "evidence.json"
                record.write_text(json.dumps({"revision": "test", "coverage": {
                    "profile": "minimal", "target": "test", "local_callables": 2,
                    "metadata": {path.name: hashlib.sha256(path.read_bytes()).hexdigest()},
                    "families": {"rune::El": {"direct": [evidence]}},
                }}))
                flags = ["--evidence", str(record)]
            return subprocess.run([
                sys.executable, str(Path(__file__).with_name("rune-ui-inventory.py")),
                "--revision", "test", "--target", "test", "--profile", "minimal", *flags, str(path),
            ], capture_output=True, text=True)

    def test_only_local_public_paths_are_counted(self):
        result = self.run_inventory(False)
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["family_counts"], {"rune::El": 1})
        self.assertEqual(report["items"][0]["disposition"], "unresolved")

    def test_callable_aliases_and_trait_declarations(self):
        def item(name, inner, visibility="public"):
            return {"name": name, "inner": inner, "crate_id": 0, "visibility": visibility}

        entries = [
            item("rune", {"module": {"items": [1, 2, 6, 8]}}),
            item("el", {"module": {"items": [3]}}),
            item(None, {"use": {"name": "El", "id": 3, "source": "el::El", "is_glob": False}}),
            item("El", {"struct": {"impls": [4]}}),
            item(None, {"impl": {"trait": None, "items": [5, 9]}}),
            item("gap", {"function": {}}),
            item("Build", {"trait": {"items": [7]}}),
            item("build", {"function": {}}, "default"),
            item(None, {"use": {"name": "External", "id": 100, "source": "dep::External",
                                "is_glob": False}}),
            item("private", {"function": {}}, "crate"),
        ]
        index = {str(i): dict(entry, id=i) for i, entry in enumerate(entries)}
        result = self.run_inventory(False, index)
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["callable_counts"], {"rune::El": 1, "rune::Build": 1})
        self.assertEqual(report["callables"][1]["aliases"], ["rune::el::El::gap"])
        self.assertEqual(report["callables"][0]["kind"], "trait_method")
        self.assertFalse(report["public_uses"][1]["local"])

        verified = self.run_inventory(False, index, "gap")
        self.assertEqual(verified.returncode, 0, verified.stderr)
        self.assertEqual(json.loads(verified.stdout)["direct_counts"], {"rune::El": 1})
        stale = self.run_inventory(False, index, "missing")
        self.assertNotEqual(stale.returncode, 0)
        self.assertIn("unknown or ambiguous", stale.stderr)

    def test_private_metadata_is_rejected(self):
        result = self.run_inventory(True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("without --document-private-items", result.stderr)


if __name__ == "__main__":
    unittest.main()
