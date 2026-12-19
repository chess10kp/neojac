"""Generate additive Rust exports and a Jac import probe from public rustdoc JSON.

Only public paths reached from the crate root can be used in a pub use.
Rustdoc's paths table also contains names inside private modules.
"""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
TYPES = {"struct", "enum", "union", "trait", "type_alias"}
# Avoid shadowing names used throughout the host, including the Rust prelude.
PRELUDE = set("""Box Copy Clone Default Drop Eq Err Fn FnMut FnOnce From Into Iterator
    IntoIterator Option None Some Ok Result Ord PartialEq PartialOrd Send Sized String
    Sync ToOwned ToString TryFrom TryInto Vec Self""".split())
# These facade exports are reached through public external modules. Rustdoc
# does not index the contents of those modules in the consuming crate.
EQUIVALENT = {"rune::Color": "rune::color::Color"}
IDENT = re.compile(r"[A-Za-z_][A-Za-z_0-9]*")


def host_names(source):
    """Read the proof host's top-level flat and grouped imports, not arbitrary Rust."""
    occupied = PRELUDE | set(re.findall(
        r"^(?:pub )?(?:type|struct|enum|trait|union|mod|const|static) (\w+)", source, re.M))
    existing = {}
    for public, statement in re.findall(r"^(pub )?use ([^;]+);", source, re.M):
        prefix, sep, group = statement.partition("{")
        if sep:
            if "{" in group or not group.endswith("}"):
                raise ValueError(f"review nested host import {statement}")
            paths = [prefix + name.strip() for name in group[:-1].split(",") if name.strip()]
        else:
            paths = [statement]
        for path in paths:
            if path == "counters::*":  # proof-local counter functions only
                continue
            if "*" in path:
                raise ValueError(f"review glob host import {path}")
            target, _, alias = path.partition(" as ")
            name = alias or target.split("::")[-1]
            occupied.add(name)
            if public:
                existing[target] = name
    for target, alternate in EQUIVALENT.items():
        if alternate in existing:
            existing[target] = existing[alternate]
    return occupied, existing


def collect(doc):
    """Group public type paths by definition ID within one rustdoc unit."""
    index = doc["index"]
    root = index[str(doc["root"])]
    local = root["crate_id"]
    paths = defaultdict(set)
    skipped = set()

    def walk(item, path, seen):
        if item["id"] in seen:
            return
        seen = seen | {item["id"]}
        for number in item["inner"]["module"]["items"]:
            child = index[str(number)]
            if child["visibility"] != "public":
                continue
            use = child["inner"].get("use")
            name = use["name"] if use else child["name"]
            if not name or name == "_":
                continue
            number = str(use["id"] if use else number)
            target = index.get(number)
            meta = doc["paths"].get(number, {})
            kind = next(iter(target["inner"])) if target else meta.get("kind")
            location = path + "::" + name
            if use and use["is_glob"]:
                if kind == "module" and target and target["crate_id"] == local:
                    walk(target, path, seen)
                else:
                    skipped.add((path + "::" + use["source"] + "::*", "unexpanded glob"))
            elif kind == "module":
                if target and target["crate_id"] == local:
                    walk(target, location, seen)
                else:
                    skipped.add((location, "external module contents unavailable"))
            elif kind in TYPES:
                paths[number].add(location)
            elif not kind:
                skipped.add((location, "missing target metadata"))

    walk(root, root["name"], set())
    rows = []
    for number, choices in paths.items():
        ordered = sorted(choices, key=lambda p: (p.count("::"), p))
        item = index.get(number)
        meta = doc["paths"].get(number, {})
        if item is not None and item["crate_id"] == local:
            kind, spec = next(iter(item["inner"].items()))
            params = spec["generics"]["params"]
            generics = [p["name"] for p in params]
            deprecated = item.get("deprecation") is not None
        else:
            kind, generics, deprecated = meta["kind"], None, False
        rows.append({"path": ordered[0], "aliases": ordered[1:], "kind": kind,
                     "params": generics, "deprecated": deprecated})
    return rows, sorted(skipped)


def classify(row):
    if row["path"] == "rune::clipboard::MemoryClipboard":
        return ("rust_only", "neojac 0.6.7 E5190 / Rust E0507 converting text() -> "
                "Option<Zeroizing<String>> by moving String through Deref")
    if not all(IDENT.fullmatch(part) for part in row["path"].split("::")):
        return "excluded", "unsupported path spelling"
    if row["kind"] == "trait":
        return "excluded", "trait needs an implementation or object binding"
    if row["deprecated"]:
        return "excluded", "deprecated upstream"
    if row["params"] is None:
        return "rust_only", "external definition, generic parameters unknown"
    if row["params"]:
        return "rust_only", "requires type, const or lifetime arguments"
    if row["kind"] == "type_alias":
        return "rust_only", "type alias, underlying signature not probed"
    return "probe", ""


def assign(rows, host):
    """Keep existing exports intact and allocate collision-free new names."""
    occupied, existing = host_names(host)
    groups = {"probe": [], "rust_only": []}
    for row in sorted(rows, key=lambda r: r["path"]):
        status, reason = classify(row)
        for path in [row["path"], *row["aliases"]]:
            if path in existing:
                row.update(status="existing", name=existing[path])
                break
        else:
            row.update(status=status)
            if reason:
                row.update(reason=reason)
            if status in groups:
                groups[status].append(row)
    for group in groups.values():
        for row in group:
            path = row["path"]
            short = path.split("::")[-1]
            name = short
            if name in occupied:
                prefix = "RuneKit" if path.startswith("rune_kit::") else "Rune"
                name = prefix + short
                suffix = 2
                while name in occupied:
                    name = prefix + short + str(suffix)
                    suffix += 1
            occupied.add(name)
            row["name"] = name
    return groups


def rust(rows):
    lines = ["// Generated by generate_exports.py. Append to the staged proof host."]
    for row in rows:
        path, name = row["path"], row["name"]
        alias = "" if name == path.split("::")[-1] else f" as {name}"
        lines.append(f"pub use {path}{alias};")
    return "\n".join(lines) + "\n"


def generate(docs, host):
    rows, skipped = [], []
    targets = set()
    hashes = {}
    for crate in ("rune", "rune_kit"):
        raw = docs[crate]
        doc = json.loads(raw)
        if doc["includes_private"] or doc["index"][str(doc["root"])]["name"] != crate:
            raise ValueError(f"expected public {crate} rustdoc JSON")
        targets.add(doc["target"]["triple"])
        hashes[crate] = hashlib.sha256(raw).hexdigest()
        types, gaps = collect(doc)
        rows.extend(types)
        skipped.extend(gaps)
    if len(targets) != 1:
        raise ValueError("rustdoc targets differ")
    groups = assign(rows, host)
    probes = groups["probe"]
    if not probes:
        raise ValueError("no new import candidates")
    smoke = ['"""Generated import probe. Does not exercise methods or constructors."""',
             "", "import from desktop {", *[f"    {row['name']}," for row in probes],
             "}", "", "with entry {", '    print("Rune imports loaded");', "}", ""]
    report = {
        "target": targets.pop(), "rustdoc_sha256": hashes,
        "counts": dict(sorted(Counter(row["status"] for row in rows).items())),
        "unexpanded": sorted(skipped),
        "types": sorted(rows, key=lambda row: row["path"]),
    }
    return {"exports.rs": rust(probes), "rust_only.rs": rust(groups["rust_only"]),
            "import_smoke.jac": "\n".join(smoke),
            "inventory.json": json.dumps(report, indent=2) + "\n"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rustdoc", type=Path, help="directory with rune.json and rune_kit.json")
    parser.add_argument("--out", type=Path, default=ROOT / "generated_exports")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    docs = {crate: (args.rustdoc / f"{crate}.json").read_bytes() for crate in ("rune", "rune_kit")}
    files = generate(docs, (ROOT / "desktop/src/lib.rs").read_text())
    if not args.check:
        args.out.mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        path = args.out / name
        if args.check:
            if not path.is_file() or path.read_bytes() != data.encode():
                parser.error(f"regenerate {path}")
        else:
            path.write_bytes(data.encode())
    print(json.loads(files["inventory.json"])["counts"])


if __name__ == "__main__":
    main()
