"""Public-path and collision checks without invoking the compiler or Cargo."""
import json
import re
import unittest

from generate_exports import ROOT, assign, collect, generate, host_names, rust


def item(number, name, kind="struct", *, private=False, params=(), deprecated=False, **body):
    if kind in {"struct", "enum", "trait", "type_alias"}:
        body["generics"] = {"params": [{"name": p} for p in params]}
    return {"id": number, "name": name, "crate_id": 0,
            "visibility": "default" if private else "public",
            "deprecation": {} if deprecated else None, "inner": {kind: body}}


def use(number, name, target, glob=False):
    return item(number, None, "use") | {
        "inner": {"use": {"name": name, "source": name, "id": target, "is_glob": glob}}}


def document(name, members, *items):
    root = item(0, name, "module", items=members)
    return {"index": {str(i["id"]): i for i in [root, *items]},
            "paths": {}, "root": 0, "includes_private": False,
            "target": {"triple": "linux"}}


class ExportTests(unittest.TestCase):
    def test_follow_public_aliases_and_ignore_private_paths(self):
        doc = document("rune", [1, 2, 3, 4], item(1, "hidden", "module", private=True, items=[5, 6]),
                       item(2, "visible", "module", items=[7]), use(3, "Row", 5),
                       use(4, "Root", 0), item(5, "Panel"), item(6, "Secret"), use(7, "Pane", 5))
        rows, gaps = collect(doc)
        self.assertEqual(gaps, [])
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["path"], "rune::Row")
        self.assertEqual(rows[0]["aliases"], ["rune::visible::Pane"])
        assign(rows, "pub use rune::visible::Pane as PublicPane;")
        self.assertEqual(rows[0]["status"], "existing")
        self.assertEqual(rows[0]["name"], "PublicPane")

    def test_globs_and_unknown_dependencies(self):
        doc = document("rune", [1, 2, 3, 4], use(1, "hidden", 5, True),
                       use(2, "Ext", 7), use(3, "ext", 8, True), use(4, "Missing", 9),
                       item(5, "hidden", "module", private=True, items=[6]), item(6, "Local"))
        doc["paths"] = {"7": {"kind": "struct"}, "8": {"kind": "module"}}
        rows, gaps = collect(doc)
        groups = assign(rows, "")
        self.assertEqual(groups["probe"][0]["path"], "rune::Local")
        self.assertIsNone(groups["rust_only"][0]["params"])
        self.assertEqual(gaps, [("rune::Missing", "missing target metadata"),
                                ("rune::ext::*", "unexpanded glob")])

    def test_collisions_generics_traits_and_deprecations(self):
        doc = document("rune", [1, 2, 3, 4, 5, 6, 7],
                       item(1, "Window"), item(2, "Result", "enum"),
                       item(3, "Runtime", params=["S", "'a", "N"]),
                       item(4, "Hook", "type_alias"), item(5, "Old", deprecated=True),
                       item(6, "Service", "trait"), item(7, "El"))
        rows, _ = collect(doc)
        groups = assign(rows, "struct Window;\nuse host::{RuneWindow, Runtime};\npub use rune::El;")
        self.assertEqual([x["name"] for x in groups["probe"]], ["RuneResult", "RuneWindow2"])
        self.assertEqual([x["path"] for x in groups["rust_only"]], ["rune::Hook", "rune::Runtime"])
        self.assertIn("pub use rune::Runtime as RuneRuntime;", rust(groups["rust_only"]))
        self.assertEqual([x["path"] for x in rows if x["status"] == "excluded"],
                         ["rune::Old", "rune::Service"])
        with self.assertRaises(ValueError):
            host_names("pub use third_party::*;")

    def test_clipboard_binding_failure_is_scoped_to_one_path(self):
        doc = document("rune", [1, 2], item(1, "clipboard", "module", items=[3, 4]),
                       item(2, "other", "module", items=[5]), item(3, "MemoryClipboard"),
                       item(4, "ClipboardContent"), item(5, "MemoryClipboard"))
        rows, _ = collect(doc)
        groups = assign(rows, "")
        blocked, = groups["rust_only"]
        self.assertEqual(blocked["path"], "rune::clipboard::MemoryClipboard")
        for reason in ("E5190", "E0507", "Option<Zeroizing<String>>", "Deref"):
            self.assertIn(reason, blocked["reason"])
        self.assertEqual([x["path"] for x in groups["probe"]],
                         ["rune::clipboard::ClipboardContent", "rune::other::MemoryClipboard"])

    def test_per_crate_item_ids_and_profile_validation(self):
        docs = {name: document(name, [1], item(1, "Control")) for name in ("rune", "rune_kit")}

        def emit():
            return generate({name: json.dumps(d).encode() for name, d in docs.items()}, "")

        files = emit()
        self.assertIn("pub use rune_kit::Control as RuneKitControl;", files["exports.rs"])
        self.assertIn("    RuneKitControl,", files["import_smoke.jac"])
        docs["rune_kit"]["target"]["triple"] = "other"
        with self.assertRaisesRegex(ValueError, "targets differ"):
            emit()
        docs["rune"]["includes_private"] = True
        with self.assertRaisesRegex(ValueError, "public rune"):
            emit()

    def test_checked_in_artifacts_are_consistent(self):
        root = ROOT / "generated_exports"
        report = json.loads((root / "inventory.json").read_text())
        rows = report["types"]
        used, _ = host_names((ROOT / "desktop/src/lib.rs").read_text())
        for status, filename in [("probe", "exports.rs"), ("rust_only", "rust_only.rs")]:
            selected = [r for r in rows if r["status"] == status]
            self.assertEqual(len(selected), report["counts"][status])
            self.assertEqual((root / filename).read_text(), rust(selected))
            for row in selected:
                self.assertNotIn(row["name"], used)
                used.add(row["name"])
        imports = re.findall(r"^    (\w+),$", (root / "import_smoke.jac").read_text(), re.M)
        self.assertEqual(imports, [r["name"] for r in rows if r["status"] == "probe"])
        self.assertTrue(all(r["kind"] in {"enum", "struct", "union"} and r["params"] == []
                            for r in rows if r["status"] == "probe"))


if __name__ == "__main__":
    unittest.main()
