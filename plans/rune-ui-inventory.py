#!/usr/bin/env python3
"""List public paths reported by rustdoc JSON for one Rune build profile."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path


def inventory(documents):
    entries = set()
    for document in documents:
        crate_id = document["index"][str(document["root"])]["crate_id"]
        for item in document["paths"].values():
            if item["crate_id"] == crate_id:
                entries.add((tuple(item["path"]), item["kind"]))
    return [
        {"path": "::".join(path), "family": "::".join(path[:2]),
         "kind": kind, "disposition": "unresolved"}
        for path, kind in sorted(entries)
    ]


def public_api(document):
    """Follow reachable public names, grouping aliases by rustdoc item ID."""
    index = document["index"]
    root = index[str(document["root"])]
    local = root["crate_id"]
    names = {}
    exports = []

    def record(item, path, kind, owner):
        entry = names.setdefault(item["id"], (kind, set()))
        entry[1].add(("::".join(path), "::".join(owner)))

    def visit(item, path, ancestors):
        if item["id"] in ancestors or item["crate_id"] != local:
            return
        ancestors = ancestors | {item["id"]}
        inner = item["inner"]
        if "module" in inner:
            for child_id in inner["module"]["items"]:
                child = index[str(child_id)]
                if child["visibility"] != "public":
                    continue
                alias = child["inner"].get("use")
                if alias:
                    target = index.get(str(alias["id"]))
                    suffix = () if alias["is_glob"] else (alias["name"],)
                    exports.append({"path": "::".join(path + (alias["name"],)),
                                    "source": alias["source"], "glob": alias["is_glob"],
                                    "local": bool(target and target["crate_id"] == local)})
                    if target:
                        visit(target, path + suffix, ancestors)
                elif child["name"]:
                    visit(child, path + (child["name"],), ancestors)
        elif "function" in inner:
            record(item, path, "function", path[:-1])
        elif "trait" in inner:
            for child_id in inner["trait"]["items"]:
                method = index[str(child_id)]
                if "function" in method["inner"]:
                    record(method, path + (method["name"],), "trait_method", path)
        else:
            definition = next(iter(inner.values()))
            if not isinstance(definition, dict):
                return
            for impl_id in definition.get("impls", []):
                block = index[str(impl_id)]["inner"]["impl"]
                if block["trait"] is not None:
                    continue
                for child_id in block["items"]:
                    method = index[str(child_id)]
                    if method["visibility"] == "public" and "function" in method["inner"]:
                        record(method, path + (method["name"],), "inherent", path)

    if "inner" in root:
        visit(root, (root["name"],), set())
    calls = []
    for kind, choices in names.values():
        ordered = sorted(choices, key=lambda pair: (pair[0].count("::"), pair))
        primary, family = ordered[0]
        calls.append({"path": primary, "family": family, "kind": kind,
                      "aliases": [name for name, _ in ordered[1:]], "disposition": "unresolved"})
    return calls, exports


def apply_evidence(calls, args):
    evidence = json.loads(args.evidence.read_text())
    coverage = evidence["coverage"]
    metadata = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in args.rustdoc_json}
    if (args.revision != evidence["revision"] or args.profile != coverage["profile"]
            or args.target != coverage["target"] or coverage["metadata"] != metadata
            or len(calls) != coverage["local_callables"]):
        raise ValueError("coverage evidence does not match the selected metadata")
    direct = {f"{family}::{method}" for family, data in coverage["families"].items()
              for method in data["direct"]}
    counts = Counter(call["path"] for call in calls)
    if any(counts[name] != 1 for name in direct):
        raise ValueError("unknown or ambiguous method in coverage evidence")
    for call in calls:
        if call["path"] in direct:
            call["disposition"] = "direct"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--target", required=True)
    parser.add_argument("--profile", required=True, help="Exact crate feature settings")
    parser.add_argument("--evidence", type=Path, help="matching verify_components.py report")
    parser.add_argument("rustdoc_json", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        documents = [json.loads(path.read_text(encoding="utf-8")) for path in args.rustdoc_json]
        if any(doc["includes_private"] for doc in documents):
            parser.error("regenerate rustdoc JSON without --document-private-items")
        items = inventory(documents)
        calls, exports = [], []
        for doc in documents:
            functions, aliases = public_api(doc)
            calls.extend(functions)
            exports.extend(aliases)
        if args.evidence:
            apply_evidence(calls, args)
        formats = sorted({doc["format_version"] for doc in documents})
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.error(f"invalid rustdoc JSON input: {error}")
    print(json.dumps({
        "revision": args.revision, "target": args.target, "profile": args.profile,
        "rustdoc_formats": formats,
        "family_counts": dict(Counter(item["family"] for item in items)),
        "items": items,
        "public_uses": sorted(exports, key=lambda entry: entry["path"]),
        "callable_counts": dict(Counter(call["family"] for call in calls)),
        "direct_counts": dict(Counter(call["family"] for call in calls
                                      if call["disposition"] == "direct")),
        "callables": sorted(calls, key=lambda call: call["path"]),
    }, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
