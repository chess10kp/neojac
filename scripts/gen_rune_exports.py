"""Write libraries/rune_api/native/src/exports.rs from Rune's rustdoc JSON.

The Rune API Jac can reach is every public struct, enum, union, trait, function, constant, static and
type alias that a public path names in `rune`, and in `rune_kit` (which is `rune-kit-core`). Neojac binds a type
or function when the crate root exposes it, so this file is the one place that list lives, and it is
derived, never edited. A name another item already holds at the root gets a prefix: `Rune` or `RuneKit`
before it, then the module path when that still clashes.

    RUSTC_BOOTSTRAP=1 neojac cargo rustdoc -p rune --lib -- -Z unstable-options --output-format json
    RUSTC_BOOTSTRAP=1 neojac cargo rustdoc -p rune-kit-core --lib -- -Z unstable-options --output-format json
    python3 scripts/gen_rune_exports.py --doc target/doc [--check]

Run the two commands from libraries/rune_api/native, so the features of its manifest decide what exists.
"""
import argparse
import json
from pathlib import Path
import re
import sys

KINDS = {"struct", "enum", "union", "trait", "function", "constant", "static", "type_alias"}
CRATE = Path(__file__).resolve().parent.parent / "libraries" / "rune_api" / "native"
# The crate each documented package is reached through, and the prefix its clashing names take.
SOURCES = (("rune", "rune", "Rune"), ("rune_kit_core", "rune_kit", "RuneKit"))


def own_names():
    """Names the native crate's own sources already define or publicly re-export at its root."""
    names = set()
    for path in sorted((CRATE / "src").glob("*.rs")):
        if path.name == "exports.rs":
            continue
        text = path.read_text()
        for match in re.finditer(r"^pub (?:unsafe )?(?:fn|struct|enum|const|type|static|trait|mod) ([A-Za-z0-9_]+)", text, re.M):
            names.add(match.group(1))
        for match in re.finditer(r"^pub use rune(?:_kit)?::\{([^}]*)\};", text, re.M):
            names.update(part.strip().split(" as ")[-1] for part in match.group(1).split(",") if part.strip())
        for match in re.finditer(r"^pub use rune(?:_kit)?::([A-Za-z0-9_]+);", text, re.M):
            names.add(match.group(1))
    return names


def hidden(item):
    return any("doc(hidden)" in str(attr).replace(" ", "") for attr in item.get("attrs", []))


def reachable(doc):
    """Every public item the crate's public paths name: (path in the crate, kind, canonical key)."""
    index, paths = doc["index"], doc["paths"]
    found, seen = {}, set()

    def kind_of(ident):
        key = str(ident)
        if key in index:
            return next(iter(index[key]["inner"]))
        return paths.get(key, {}).get("kind", "?")

    def canonical(ident, name):
        entry = paths.get(str(ident))
        return "::".join(entry["path"]) if entry else f"local:{ident}:{name}"

    def walk(module, prefix):
        for ident in index[str(module)]["inner"]["module"]["items"]:
            item = index[str(ident)]
            inner = item["inner"]
            kind = next(iter(inner))
            if kind == "module":
                if item.get("visibility") == "public" and str(ident) not in seen and not hidden(item):
                    seen.add(str(ident))
                    walk(ident, prefix + [item["name"]])
            elif kind == "use":
                use = inner["use"]
                if use["is_glob"] or kind_of(use["id"]) not in KINDS:
                    continue
                if str(use["id"]) in index and hidden(index[str(use["id"])]):
                    continue
                path = prefix + [use["name"]]
                found.setdefault(canonical(use["id"], use["name"]), []).append((path, kind_of(use["id"])))
            elif kind in KINDS and item.get("visibility") == "public" and not hidden(item):
                path = prefix + [item["name"]]
                found.setdefault(canonical(ident, item["name"]), []).append((path, kind))

    walk(doc["root"], [])
    # One path per item: the shortest, then the alphabetically first.
    return [(min(paths_, key=lambda p: (len(p[0]), p[0])), key) for key, paths_ in found.items()]


def camel(parts):
    return "".join(part[:1].upper() + part[1:] for piece in parts for part in piece.split("_"))


def alias_for(name, kind, prefix, module):
    """The names to try, in order, when `name` is taken."""
    if kind in ("function", "static"):
        low = prefix.lower().replace("rune", "rune_") .rstrip("_") if prefix != "Rune" else "rune"
        base = "rune_kit" if prefix == "RuneKit" else "rune"
        return [f"{base}_{name}", f"{base}_{'_'.join(module + [name])}"]
    if kind == "constant":
        base = "RUNE_KIT" if prefix == "RuneKit" else "RUNE"
        return [f"{base}_{name}", f"{base}_{'_'.join(m.upper() for m in module)}_{name}"]
    return [f"{prefix}{name}", f"{prefix}{camel(module)}{name}"]


def build(docs):
    taken = own_names()
    rows = []
    for package, via, prefix in SOURCES:
        for (path, kind), key in reachable(docs[package]):
            rows.append((via, prefix, path, kind, key))
    # Root items first, then by path, so a bare name goes to the most prominent item.
    rows.sort(key=lambda r: (len(r[2]), r[0] != "rune", r[2]))
    lines, used = [], set(taken)
    for via, prefix, path, kind, key in rows:
        name, module = path[-1], path[:-1]
        choice = None
        for candidate in [name] + alias_for(name, kind, prefix, module):
            if candidate not in used:
                choice = candidate
                break
        if choice is None:
            n = 2
            while f"{name}{n}" in used:
                n += 1
            choice = f"{name}{n}"
        used.add(choice)
        target = "::".join([via] + path)
        lines.append(f"pub use {target}" + ("" if choice == name else f" as {choice}") + ";")
    return sorted(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--doc", type=Path, required=True, help="directory holding rune.json and rune_kit_core.json")
    parser.add_argument("--check", action="store_true", help="fail when exports.rs is not what the JSON gives")
    args = parser.parse_args()
    docs = {package: json.loads((args.doc / f"{package}.json").read_text()) for package, _, _ in SOURCES}
    header = (
        "// Generated by scripts/gen_rune_exports.py from Rune's rustdoc JSON. Do not edit.\n"
        "// Every public item of rune and rune_kit, re-exported so Jac can import it.\n"
        "#![allow(unused_imports, deprecated)]\n"
    )
    text = header + "\n".join(build(docs)) + "\n"
    target = CRATE / "src" / "exports.rs"
    if args.check:
        if target.read_text() != text:
            sys.exit("exports.rs is out of date: run scripts/gen_rune_exports.py")
        print("exports.rs is up to date")
        return
    target.write_text(text)
    print(f"wrote {text.count("pub use")} exports")


if __name__ == "__main__":
    main()
