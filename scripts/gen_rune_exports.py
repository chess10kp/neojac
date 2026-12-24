"""Write libraries/rune_api/native/src/exports.rs and callbacks.rs from Rune's rustdoc JSON.

The Rune API Jac can reach is every public struct, enum, union, trait, function, constant, static and
type alias that a public path names in `rune`, and in `rune_kit` (which is `rune-kit-core`). Neojac binds a type
or function when the crate root exposes it, so this file is the one place that list lives, and it is
derived, never edited. A name another item already holds at the root gets a prefix: `Rune` or `RuneKit`
before it, then the module path when that still clashes.

    neojac python -I scripts/gen_rune_exports.py [--check]

It first documents the crate and every crate it depends on (neojac cargo doc, with rustdoc's JSON output) with
the features the crate's manifest gives its dependencies, so the JSON matches what the program builds, but
without the crate's default features, which add only debug tooling. That matters twice: Rune re-exports
whole modules of its internal crates with glob imports (pub use rune_shell::clipboard::*), which rustdoc's
JSON cannot expand, so the generator follows each glob into that crate's own JSON; and a crate built alone
with -p would take its own default features.

Rune's builders take handlers generic over the application state, as in
Slider::on_change_tx<S>(impl Fn(&mut S, f32, bool, &mut Tx)). Attached directly from Jac, such a handler would
skip the runtime's input rule (deliver() in lib.rs), so callbacks.rs fixes S to the crate's App and runs each
handler through it: slider_on_change_tx(b, f) takes a Jac f(value, done) -> int, as on_press does. Only
arguments Jac can take are passed: numbers, bool, strings, Options of those and exported Rune types (cloned
when Rune lends them).
A handler with any other argument, or one that returns something other than () or bool, gets no adapter.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

KINDS = {"struct", "enum", "union", "trait", "function", "constant", "static", "type_alias"}
# Modules that exist only in a debug build, or with Rune's devtools feature: rune_devtools gates rewind on
# all(debug_assertions, feature = "json"), so the JSON of a debug run names it and a release build lacks it.
DEBUG_ONLY = {"rewind"}
CRATE = Path(__file__).resolve().parent.parent / "libraries" / "rune_api" / "native"
# The crate each documented package is reached through, and the prefix its clashing names take.
SOURCES = (("rune", "rune", "Rune"), ("rune_kit_core", "rune_kit", "RuneKit"))


def own_names():
    """Names the native crate's own sources already define or publicly re-export at its root."""
    names = set()
    for path in sorted((CRATE / "src").glob("*.rs")):
        if path.name in ("exports.rs", "callbacks.rs"):
            continue
        text = path.read_text()
        for match in re.finditer(r"^pub (?:unsafe )?(?:fn|struct|enum|const|type|static|trait|mod) ([A-Za-z0-9_]+)", text, re.M):
            names.add(match.group(1))
        for match in re.finditer(r"^pub use rune(?:_kit)?(?:::\w+)*::\{([^}]*)\};", text, re.M):
            names.update(part.strip().split(" as ")[-1] for part in match.group(1).split(",") if part.strip())
        for match in re.finditer(r"^pub use rune(?:_kit)?(?:::\w+)*::([A-Za-z0-9_]+);", text, re.M):
            names.add(match.group(1))
    return names


def hidden(item):
    return any("doc(hidden)" in str(attr).replace(" ", "") for attr in item.get("attrs", []))


def reachable(doc, crate_doc):
    """Every public item the crate's public paths name: (path in the crate, kind, canonical key).

    A glob import (pub use other_crate::module::*) is followed into that crate's own JSON, which
    crate_doc(name) returns, so the items it brings in are named by the path they have here."""
    found, active = {}, set()

    def kind_of(d, ident):
        key = str(ident)
        if key in d["index"]:
            return next(iter(d["index"][key]["inner"]))
        return d["paths"].get(key, {}).get("kind", "?")

    def canonical(d, ident, name):
        entry = d["paths"].get(str(ident))
        return "::".join(entry["path"]) if entry else f"local:{ident}:{name}"

    def follow(d, use, prefix):
        """Walk the module a glob import names, whichever crate it is in."""
        key = str(use["id"])
        if key in d["index"]:
            if kind_of(d, key) == "module":
                walk(d, key, prefix)
            return
        entry = d["paths"].get(key)
        if not entry or entry["kind"] != "module":
            return
        other = crate_doc(entry["path"][0])
        if len(entry["path"]) == 1:
            walk(other, other["root"], prefix)
            return
        for ident, there in other["paths"].items():
            if there["path"] == entry["path"] and there["kind"] == "module":
                walk(other, ident, prefix)
                return
        sys.exit(f"{'::'.join(entry['path'])} is not in the JSON of {entry['path'][0]}")

    def walk(d, module, prefix):
        mark = (id(d), str(module))
        if mark in active:  # a glob that names a module still being walked: a cycle
            return
        active.add(mark)
        for ident in d["index"][str(module)]["inner"]["module"]["items"]:
            item = d["index"][str(ident)]
            inner = item["inner"]
            kind = next(iter(inner))
            if kind == "module":
                if item.get("visibility") == "public" and not hidden(item):
                    walk(d, ident, prefix + [item["name"]])
            elif kind == "use":
                use = inner["use"]
                if item.get("visibility") != "public":
                    continue
                if use["is_glob"]:
                    follow(d, use, prefix)
                    continue
                if kind_of(d, use["id"]) not in KINDS:
                    continue
                if str(use["id"]) in d["index"] and hidden(d["index"][str(use["id"])]):
                    continue
                path = prefix + [use["name"]]
                found.setdefault(canonical(d, use["id"], use["name"]), []).append((path, kind_of(d, use["id"])))
            elif kind in KINDS and item.get("visibility") == "public" and not hidden(item):
                path = prefix + [item["name"]]
                found.setdefault(canonical(d, ident, item["name"]), []).append((path, kind))
        active.discard(mark)

    walk(doc, doc["root"], [])
    # One path per item: the shortest, then the alphabetically first. Debug-only items are no API.
    return [
        (min(paths_, key=lambda p: (len(p[0]), p[0])), key)
        for key, paths_ in found.items()
        if not any(part in DEBUG_ONLY for path, _ in paths_ for part in path[:-1])
        and not any(f"::{name}::" in key for name in DEBUG_ONLY)
    ]


def camel(parts):
    return "".join(part[:1].upper() + part[1:] for piece in parts for part in piece.split("_"))


def alias_for(name, kind, prefix, module):
    """The names to try, in order, when `name` is taken."""
    if kind in ("function", "static"):
        base = "rune_kit" if prefix == "RuneKit" else "rune"
        return [f"{base}_{name}", f"{base}_{'_'.join(module + [name])}"]
    if kind == "constant":
        base = "RUNE_KIT" if prefix == "RuneKit" else "RUNE"
        return [f"{base}_{name}", f"{base}_{'_'.join(m.upper() for m in module)}_{name}"]
    return [f"{prefix}{name}", f"{prefix}{camel(module)}{name}"]


def resolve(docs, crate_doc):
    """Every exported item: (crate it is reached through, path, kind, canonical key, exported name)."""
    taken = own_names()
    rows = []
    for package, via, prefix in SOURCES:
        for (path, kind), key in reachable(docs[package], crate_doc):
            rows.append((via, prefix, path, kind, key))
    # Root items first, then by path, so a bare name goes to the most prominent item.
    rows.sort(key=lambda r: (len(r[2]), r[0] != "rune", r[2]))
    out, used = [], set(taken)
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
        out.append((via, path, kind, key, choice))
    return out


def build(docs, crate_doc, adapters=()):
    lines = [
        f"pub use {'::'.join([via] + path)}" + ("" if choice == path[-1] else f" as {choice}") + ";"
        for via, path, kind, key, choice in resolve(docs, crate_doc)
    ]
    lines += [f"pub use crate::callbacks::{name};" for name in adapters]
    return sorted(lines)


PRIMITIVES = {"bool", "char", "f32", "f64", "i8", "i16", "i32", "i64", "isize", "u8", "u16", "u32", "u64", "usize"}


def snake(name):
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", name).lower()


class Definitions:
    """Finds where an item is defined, by its canonical path, in the JSON of the crate that defines it."""

    def __init__(self, crate_doc):
        self.crate_doc, self.by_path = crate_doc, {}

    def find(self, key):
        crate = key.split("::")[0]
        if key.startswith("local:"):
            return None
        doc = self.crate_doc(crate, False)
        if doc is None:
            return None
        if crate not in self.by_path:
            self.by_path[crate] = {"::".join(e["path"]): i for i, e in doc["paths"].items() if i in doc["index"]}
        ident = self.by_path[crate].get(key)
        return (doc, ident) if ident else None

    def is_clone(self, key):
        found = self.find(key)
        if not found:
            return False
        doc, ident = found
        inner = doc["index"][ident]["inner"]
        kind = next(iter(inner))
        impls = inner[kind].get("impls", []) if isinstance(inner[kind], dict) else []
        return any((doc["index"].get(str(i), {}).get("inner", {}).get("impl", {}).get("trait") or {}).get("path") in ("Clone", "core::clone::Clone") for i in impls)


def callbacks(docs, crate_doc, resolved):
    """Adapters that fix a builder handler's state type to App: (name, Rust source), sorted by name."""
    defs = Definitions(crate_doc)
    names = {key: (choice, kind) for via, path, kind, key, choice in resolved}
    used = own_names() | {choice for _, _, _, _, choice in resolved}

    def key_of(doc, ident):
        entry = doc["paths"].get(str(ident))
        return "::".join(entry["path"]) if entry else None

    def named(doc, t):
        """The exported name of a plain (non-generic) struct or enum type, if it has one."""
        path = t.get("resolved_path")
        if not path or path.get("args") and path["args"].get("angle_bracketed", {}).get("args"):
            return None, None
        key = key_of(doc, path["id"])
        choice = names.get(key)
        return (choice[0], key) if choice and choice[1] in ("struct", "enum") else (None, None)

    def convert(doc, t):
        """(the type Jac receives, how the Rust argument becomes it) or None."""
        if t.get("primitive") in PRIMITIVES:
            return t["primitive"], "{}"
        ref = t.get("borrowed_ref")
        if ref and not ref["is_mutable"]:
            if ref["type"].get("primitive") == "str":
                return "String", "{}.to_string()"
            alias, key = named(doc, ref["type"])
            if alias and defs.is_clone(key):
                return alias, "{}.clone()"
            return None
        path = t.get("resolved_path")
        if path and path["path"].split("::")[-1] == "Option":
            args = path.get("args", {}).get("angle_bracketed", {}).get("args", [])
            if len(args) == 1 and "type" in args[0]:
                inner = args[0]["type"]
                if inner.get("primitive") in PRIMITIVES:
                    return f"Option<{inner['primitive']}>", "{}"
                if (inner.get("borrowed_ref") or {}).get("type", {}).get("primitive") == "str" and not inner["borrowed_ref"]["is_mutable"]:
                    return "Option<String>", "{}.map(str::to_string)"
                alias, _ = named(doc, inner)
                if alias:
                    return f"Option<{alias}>", "{}"
            return None
        alias, _ = named(doc, t)
        return (alias, "{}") if alias else None

    def handler(doc, t):
        """The handler's (arguments, takes a Tx, returns bool, must be Clone) when it is Fn(&mut S, ..)."""
        bounds = [(b.get("trait_bound") or {}).get("trait") for b in t.get("impl_trait", [])]
        extra = {tr["path"].split("::")[-1] for tr in bounds if tr} - {"Fn"}
        if extra - {"Clone"}:
            return None
        for trait in bounds:
            if not trait or trait["path"].split("::")[-1] != "Fn":
                continue
            args = (trait.get("args") or {}).get("parenthesized")
            if not args or not args["inputs"]:
                return None
            first = args["inputs"][0].get("borrowed_ref")
            if not first or not first["is_mutable"] or first["type"].get("generic") != "S":
                return None
            rest = args["inputs"][1:]
            last = (rest[-1].get("borrowed_ref") or {}) if rest else {}
            tx = bool(last.get("is_mutable")) and (last["type"].get("resolved_path") or {}).get("path", "").split("::")[-1] == "Tx"
            if tx:
                rest = rest[:-1]
            output = args.get("output")
            if output is not None and output.get("primitive") != "bool":
                return None
            converted = [convert(doc, a) for a in rest]
            if any(c is None for c in converted):
                return None
            return converted, tx, output is not None, "Clone" in extra
        return None

    out = {}
    for via, path, kind, key, choice in resolved:
        if kind not in ("struct", "enum"):
            continue
        found = defs.find(key)
        if not found:
            continue
        doc, ident = found
        item = doc["index"][ident]["inner"][kind]
        if item["generics"]["params"]:
            continue
        for impl_id in item.get("impls", []):
            impl = doc["index"][str(impl_id)]["inner"]["impl"]
            if impl.get("trait") or impl["generics"]["params"]:
                continue
            for fid in impl["items"]:
                f = doc["index"][str(fid)]
                fn = f["inner"].get("function")
                if not fn or f.get("visibility") != "public" or hidden(f):
                    continue
                own = [p["name"] for p in fn["generics"]["params"] if "type" in p["kind"] and not p["kind"]["type"].get("is_synthetic")]
                inputs, output = fn["sig"]["inputs"], fn["sig"]["output"]
                if own != ["S"] or len(inputs) != 2 or inputs[0][0] != "self" or inputs[0][1].get("generic") != "Self":
                    continue
                if not output or (output.get("generic") != "Self" and (output.get("resolved_path") or {}).get("id") != int(ident)):
                    continue
                shape = handler(doc, inputs[1][1])
                if not shape:
                    continue
                args, tx, returns, shared = shape
                name = f"{snake(choice)}_{f['name']}"
                if name in used or name in out:
                    continue
                params = [f"a{i}" for i in range(len(args))]
                closure = ["app: &mut App"] + params + (["tx: &mut Tx"] if tx else [])
                call = "f(" + ", ".join(conv.format(p) for (_, conv), p in zip(args, params)) + ")"
                body = f"deliver(app, {'Some(tx)' if tx else 'None'}, || {call})"
                out[name] = (
                    f"pub fn {name}(b: {choice}, f: impl Fn({', '.join(t for t, _ in args)}) -> i64 + 'static) -> {choice} {{\n"
                    + ("    let f = std::rc::Rc::new(f);\n" if shared else "")
                    + f"    b.{f['name']}(move |{', '.join(closure)}| {body if returns else '{ ' + body + '; }'})\n"
                    "}\n"
                )
    return sorted(out.items())


def rustdoc():
    """The directory of the rustdoc JSON of the crate and every crate it depends on, documented now."""
    neojac = os.environ.get("NEOJAC_EXE") or shutil.which("neojac")
    if not neojac:
        sys.exit("no neojac: run this as `neojac python -I scripts/gen_rune_exports.py`")
    env = dict(os.environ, RUSTC_BOOTSTRAP="1", RUSTDOCFLAGS="-Z unstable-options --output-format json")
    subprocess.run([neojac, "cargo", "doc", "--lib", "--no-default-features"], cwd=CRATE, env=env, check=True)
    return CRATE / "target" / "doc"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--doc", type=Path, help="directory of the rustdoc JSON; by default the crate is documented first")
    parser.add_argument("--check", action="store_true", help="fail when exports.rs is not what the JSON gives")
    args = parser.parse_args()
    doc_dir = args.doc or rustdoc()
    docs = {package: json.loads((doc_dir / f"{package}.json").read_text()) for package, _, _ in SOURCES}
    cache = {}

    def crate_doc(name, required=True):
        if name not in cache:
            path = doc_dir / f"{name}.json"
            if not path.exists():
                if not required:
                    return None
                sys.exit(f"{path} is missing: rustdoc wrote no JSON for that crate")
            cache[name] = json.loads(path.read_text())
        return cache[name]

    header = (
        "// Generated by scripts/gen_rune_exports.py from Rune's rustdoc JSON. Do not edit.\n"
        "// Every public item of rune and rune_kit, re-exported so Jac can import it.\n"
        "#![allow(unused_imports, deprecated)]\n"
    )
    adapters = callbacks(docs, crate_doc, resolve(docs, crate_doc))
    files = {
        "exports.rs": header + "\n".join(build(docs, crate_doc, [name for name, _ in adapters])) + "\n",
        "callbacks.rs": (
            "// Generated by scripts/gen_rune_exports.py from Rune's rustdoc JSON. Do not edit.\n"
            "// Rune builder handlers with the state fixed to App, so Jac can pass a function.\n"
            "#![allow(deprecated)]\nuse super::*;\n\n" + "\n".join(source for _, source in adapters)
        ),
    }
    if args.check:
        stale = [name for name, text in files.items() if (CRATE / "src" / name).read_text() != text]
        if stale:
            sys.exit(f"{', '.join(stale)} out of date: run neojac python -I scripts/gen_rune_exports.py")
        print("exports.rs and callbacks.rs are up to date")
        return
    for name, text in files.items():
        (CRATE / "src" / name).write_text(text)
    print(f"wrote {files['exports.rs'].count('pub use')} exports and {len(adapters)} handler adapters")


if __name__ == "__main__":
    main()
