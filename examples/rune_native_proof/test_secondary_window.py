"""Audit the recorded secondary-window release without native build tools."""

import hashlib
import json
import unittest

from verify_exports import GENERATED, LOCK, REPO, REV, digest
from verify_secondary_window import (
    ADAPTERS, DEFAULT_MINIMUM, ENTRY, HOST, INPUTS, PRIMARY_REQUESTED, ROOT,
    SECONDARY_REQUESTED, TRACE,
)
from verify_window_config import STAGED_LOCK


class SecondaryWindowEvidence(unittest.TestCase):
    def setUp(self):
        self.record = json.loads((ROOT / "secondary-window-evidence.json").read_text())

    def test_release_inputs(self):
        self.assertEqual(self.record["revision"], REV)
        inventory = json.loads((GENERATED / "inventory.json").read_text())
        self.assertEqual(self.record["counts"], inventory["counts"])
        self.assertEqual(self.record["rustdoc_sha256"], inventory["rustdoc_sha256"])
        self.assertEqual(self.record["inventory_target"], inventory["target"])
        sources = [ROOT / name for name in (
            "verify_exports.py", "generate_exports.py", "prepare_view_engine.py",
            "rune-view-outcomes.patch",
        )]
        generated = [GENERATED / name for name in (
            "exports.rs", "inventory.json", "import_smoke.jac", "rust_only.rs",
        )]
        desktop = [path for path in (ROOT / "desktop").rglob("*")
                   if path.is_file() and "target" not in path.relative_to(ROOT).parts]
        self.assertEqual(self.record["sha256"], {
            str(path.relative_to(REPO)): digest(path)
            for path in (*INPUTS, *sources, *generated, *desktop)
        })
        manifest = ROOT / "desktop/Cargo.toml"
        stage = {str(path.relative_to(ROOT)): digest(path) for path in desktop
                 if path not in {manifest, ROOT / LOCK}}
        host = ((ROOT / HOST).read_bytes() + (GENERATED / "exports.rs").read_bytes()
                + b"".join(b"\n" + path.read_bytes() for path in ADAPTERS))
        stage[str(HOST)] = hashlib.sha256(host).hexdigest()
        stage["import_smoke.jac"] = digest(GENERATED / "import_smoke.jac")
        stage[ENTRY.name] = digest(ENTRY)
        staged = self.record["staged_sha256"].copy()
        self.assertRegex(staged.pop(str(manifest.relative_to(ROOT))), r"^[a-f0-9]{64}$")
        self.assertEqual(staged, stage)
        locks = [digest(ROOT / LOCK), STAGED_LOCK]
        self.assertEqual(self.record["allowed_locks"], locks)
        if "compile_reuse" in self.record:
            replay = self.record["compile_reuse"]
            self.assertIn(replay["reconstructed_lock_sha256"], locks)
            self.assertRegex(replay["original_build_verifier_sha256"], r"^[a-f0-9]{64}$")
            self.assertRegex(replay["original_build_log_sha256"], r"^[a-f0-9]{64}$")
        else:
            for when in ("before", "after"):
                self.assertIn(self.record[f"lock_{when}_sha256"], locks)

    def test_live_trace(self):
        live = self.record["live"]
        self.assertRegex(live["binary_sha256"], r"^[a-f0-9]{64}$")
        self.assertEqual(live["stdout"], TRACE)
        self.assertEqual(live["close_protocol"], "_NET_CLOSE_WINDOW")
        self.assertEqual((live["clicks"], live["secondary_openings"]), (7, 2))
        captions = set()
        for name, position, request in (
            ("primary", [90, 90], PRIMARY_REQUESTED),
            ("secondary", [460, 110], SECONDARY_REQUESTED),
        ):
            window = live[name]
            self.assertEqual(window["position"], position)
            self.assertEqual(window["requested_size"], list(request))
            self.assertEqual(window["size"], list(DEFAULT_MINIMUM))
            self.assertRegex(window["caption_sha256"], r"^[a-f0-9]{64}$")
            captions.add(window["caption_sha256"])
        self.assertEqual(len(captions), 2)


if __name__ == "__main__":
    unittest.main()
