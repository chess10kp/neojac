"""Generate Rust exports and callbacks, typed Jac Kit components and the API inventory from rustdoc JSON.

The Rune API Jac can reach is every public struct, enum, union, trait, function, constant, static and
type alias that a public path names in `rune`, and in `rune_kit` (which is `rune-kit-core`). Neojac binds a type
or function when the crate root exposes it, so this file is the one place that list lives, and it is
derived, never edited. A name another item already holds at the root gets a prefix: `Rune` or `RuneKit`
before it, then the module path when that still clashes.

    neojac python -I scripts/gen_rune_exports.py [--check]

It first documents every crate the native crate depends on (neojac cargo doc, with rustdoc's JSON output),
for each target neojac builds native apps for, through a package that has the crate's dependencies and
lockfile and nothing else: each dependency gets the features the program builds it with (documented alone
with -p, it would take its own default features), and the crate, whose exports this writes, need not compile
for a target yet. Linux's JSON is the API; an export or adapter another target lacks carries a cfg naming the
targets that have it.

Rune re-exports whole modules of its internal crates, by glob (pub use rune_shell::clipboard::*), which
rustdoc's JSON cannot expand, and by name (pub use rune_headless as headless), so the generator follows each
into that crate's own JSON.

rustdoc strips a #[doc(hidden)] module from that JSON even when a public path re-exports what it defines, as
rune_el does with El. So each target is documented a second time with --document-hidden-items, and that JSON is
read for one thing: the methods of the types the first one names. It exports nothing, and a hidden method or
impl in it still gets no adapter.

Rune's builders take handlers generic over the application state, as in
Slider::on_change_tx<S>(impl Fn(&mut S, f32, bool, &mut Tx)). Attached directly from Jac, such a handler would
skip the runtime's input rule (deliver() in lib.rs), so callbacks.rs fixes S to the crate's App and runs each
handler through it: slider_on_change_tx(b, f) takes a Jac f(value, done) -> int, as on_press does. Only
arguments Jac can take are passed: numbers, bool, strings, Options of those and exported Rune types (cloned
when Rune lends them).
A handler with any other argument, or one that returns something other than () or bool, gets no adapter.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib

KINDS = {"struct", "enum", "union", "trait", "function", "constant", "static", "type_alias"}
# Modules that exist only in a debug build, or with Rune's devtools feature: rune_devtools gates rewind on
# all(debug_assertions, feature = "json"), so the JSON of a debug run names it and a release build lacks it.
DEBUG_ONLY = {"rewind"}
CRATE = Path(__file__).resolve().parent.parent / "libraries" / "rune_api" / "native"
# The crate each documented package is reached through, and the prefix its clashing names take.
SOURCES = (("rune", "rune", "Rune"), ("rune_kit_core", "rune_kit", "RuneKit"))
# The targets neojac builds native apps for, by their target_os. Linux, where CI compares the exports, is
# first: its JSON is the API.
TARGETS = {"linux": "x86_64-unknown-linux-gnu", "macos": "aarch64-apple-darwin", "windows": "x86_64-pc-windows-gnullvm"}


def own_names():
    """Names the native crate's own sources already define or publicly re-export at its root: its
    modules' public items, and every item of lib.rs, a private one of which would hide an export."""
    names = set()
    for path in sorted((CRATE / "src").glob("*.rs")):
        if path.name in ("exports.rs", "callbacks.rs"):
            continue
        text = path.read_text()
        visibility = r"(?:pub(?:\([^)]*\))? )?" if path.name == "lib.rs" else "pub "
        for match in re.finditer(rf"^{visibility}(?:unsafe )?(?:fn|struct|enum|const|type|static|trait|mod) ([A-Za-z0-9_]+)", text, re.M):
            names.add(match.group(1))
        for match in re.finditer(r"^pub use rune(?:_kit)?(?:::\w+)*::\{([^}]*)\};", text, re.M):
            names.update(part.strip().split(" as ")[-1] for part in match.group(1).split(",") if part.strip())
        for match in re.finditer(r"^pub use rune(?:_kit)?(?:::\w+)*::([A-Za-z0-9_]+);", text, re.M):
            names.add(match.group(1))
    return names


def hidden(item):
    return any("doc(hidden)" in str(attr).replace(" ", "") for attr in item.get("attrs", []))


def public_paths(doc, crate_doc):
    """Every public path of the crate that names an item: {canonical key: [(late, path, kind)]}.

    A glob import (pub use other_crate::module::*) is followed into that crate's own JSON, which
    crate_doc(name) returns, so the items it brings in are named by the path they have here. So is a
    module re-exported by name (pub use rune_headless as headless), unless hidden: a path through one is
    late, so that what is named without it keeps that name."""
    found, active = {}, set()

    def kind_of(d, ident):
        key = str(ident)
        if key in d["index"]:
            return next(iter(d["index"][key]["inner"]))
        return d["paths"].get(key, {}).get("kind", "?")

    def canonical(d, ident, name):
        entry = d["paths"].get(str(ident))
        return "::".join(entry["path"]) if entry else f"local:{ident}:{name}"

    def module_of(d, use):
        """(JSON, id) of the module an import names, whichever crate it is in; None if it names none."""
        key = str(use["id"])
        if key in d["index"]:
            return (d, key) if kind_of(d, key) == "module" else None
        entry = d["paths"].get(key)
        if not entry or entry["kind"] != "module" or entry["path"][0] in ("std", "core", "alloc"):
            return None
        other = crate_doc(entry["path"][0])
        if len(entry["path"]) == 1:
            return other, str(other["root"])
        for there, module in other["paths"].items():
            if module["path"] == entry["path"] and module["kind"] == "module" and there in other["index"]:
                return other, there
        if use["is_glob"]:
            sys.exit(f"{'::'.join(entry['path'])} is not in the JSON of {entry['path'][0]}")
        return None  # rustdoc strips a hidden module, and what is inside one

    def walk(d, module, prefix, late):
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
                    walk(d, ident, prefix + [item["name"]], late)
            elif kind == "use":
                use = inner["use"]
                if item.get("visibility") != "public":
                    continue
                target = module_of(d, use)
                if use["is_glob"]:
                    if target:
                        walk(*target, prefix, late)
                    continue
                if target:
                    other, there = target
                    if not hidden(item) and not hidden(other["index"][there]):
                        walk(other, there, prefix + [use["name"]], True)
                    continue
                if kind_of(d, use["id"]) not in KINDS:
                    continue
                if str(use["id"]) in d["index"] and hidden(d["index"][str(use["id"])]):
                    continue
                path = prefix + [use["name"]]
                found.setdefault(canonical(d, use["id"], use["name"]), []).append((late, path, kind_of(d, use["id"])))
            elif kind in KINDS and item.get("visibility") == "public" and not hidden(item):
                path = prefix + [item["name"]]
                found.setdefault(canonical(d, ident, item["name"]), []).append((late, path, kind))
        active.discard(mark)

    walk(doc, doc["root"], [], False)
    return found


def reachable(doc, crate_doc):
    """Every public item the crate's public paths name: (path in the crate, kind, canonical key, late)."""
    out = []
    for key, paths in public_paths(doc, crate_doc).items():
        # Debug-only items are no API.
        if any(part in DEBUG_ONLY for _, path, _ in paths for part in path[:-1]) or any(f"::{name}::" in key for name in DEBUG_ONLY):
            continue
        # One path per item: one that needs no module re-exported by name, then the shortest, then the
        # alphabetically first.
        late, path, kind = min(paths, key=lambda p: (p[0], len(p[1]), p[1]))
        out.append((path, kind, key, late))
    return out


def paths_of(docs, crate_doc):
    """Every public (crate it is reached through, path) a target's JSON names."""
    return {
        (via, tuple(path))
        for package, via, _ in SOURCES
        for paths in public_paths(docs[package], crate_doc).values()
        for _, path, _ in paths
    }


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
        for path, kind, key, late in reachable(docs[package], crate_doc):
            rows.append((late, via, prefix, path, kind, key))
    # What needs no module re-exported by name goes first, so it keeps the name it has; then root items,
    # then by path, so a bare name goes to the most prominent item.
    rows.sort(key=lambda r: (r[0], len(r[3]), r[1] != "rune", r[3]))
    out, used, exported = [], set(taken), set()
    for late, via, prefix, path, kind, key in rows:
        if late and key in exported:  # the other crate already exports it
            continue
        if not key.startswith("local:"):
            exported.add(key)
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


def cfg(on, targets):
    """The attribute, and the space after it, that keeps an item to those of `targets` in `on`."""
    if len(on) == len(targets):
        return ""
    names = ", ".join(f'target_os = "{target}"' for target in on)
    return f"#[cfg({names})] " if len(on) == 1 else f"#[cfg(any({names}))] "


def build(docs, crate_doc, adapters=(), elsewhere=None):
    """The lines of exports.rs: each item of Linux's JSON, and each of `adapters`, (name, cfg attribute).
    `elsewhere` is {target_os: paths_of its JSON}: an item a target lacks gets a cfg."""
    elsewhere = elsewhere or {}
    targets = ["linux", *elsewhere]
    lines = [f"{attr}pub use crate::callbacks::{name};" for name, attr in adapters]
    for via, path, kind, key, choice in resolve(docs, crate_doc):
        on = ["linux"] + [target for target, paths in elsewhere.items() if (via, tuple(path)) in paths]
        rename = "" if choice == path[-1] else f" as {choice}"
        lines.append(cfg(on, targets) + f"pub use {'::'.join([via] + path)}{rename};")
    return sorted(lines, key=lambda line: line[line.index("pub use ") :])


PRIMITIVES = {"bool", "char", "f32", "f64", "i8", "i16", "i32", "i64", "isize", "u8", "u16", "u32", "u64", "usize"}


def snake(name):
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", name).lower()


class NoAdapter(Exception):
    """Why a method gets no adapter: a reason code and, where it helps, the part of the signature at fault."""

    def __init__(self, reason, detail=None):
        super().__init__(reason, detail)


def spelled(t):
    """A rustdoc type, roughly as Rust writes it."""
    if t is None:
        return "()"
    if "primitive" in t:
        return t["primitive"]
    if "generic" in t:
        return t["generic"]
    if "borrowed_ref" in t:
        ref = t["borrowed_ref"]
        return ("&mut " if ref["is_mutable"] else "&") + spelled(ref["type"])
    if "resolved_path" in t:
        path = t["resolved_path"]
        args = ((path.get("args") or {}).get("angle_bracketed") or {}).get("args", [])
        inner = ", ".join(spelled(a["type"]) for a in args if "type" in a)
        return path["path"] + (f"<{inner}>" if inner else "")
    if "slice" in t:
        return f"[{spelled(t['slice'])}]"
    if "tuple" in t:
        return f"({', '.join(map(spelled, t['tuple']))})"
    return next(iter(t))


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


def callbacks(definitions, resolved, adapter_map=None, decisions=None):
    """Adapters that fix a builder handler's state type to App: (name, Rust source), sorted by name.
    `definitions(crate, required)` is the JSON with hidden items that each type's methods are read from.
    `decisions`, if given, receives {(canonical key, method name): None for an adapter, else (reason, detail)}
    for every visible public method of each exported struct and enum."""
    defs = Definitions(definitions)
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
        traits = {tr["path"].split("::")[-1] for tr in bounds if tr}
        if "Fn" not in traits:
            if traits & {"FnMut", "FnOnce"}:
                raise NoAdapter("callback_is_fn_mut_or_fn_once")
            raise NoAdapter("callback_not_impl_fn", spelled(t))
        extra = traits - {"Fn"}
        if extra - {"Clone"}:
            raise NoAdapter("callback_has_extra_bounds", ", ".join(sorted(extra - {"Clone"})))
        trait = next(tr for tr in bounds if tr and tr["path"].split("::")[-1] == "Fn")
        args = (trait.get("args") or {}).get("parenthesized")
        if not args or not args["inputs"]:
            raise NoAdapter("callback_state_not_mut_s")
        first = args["inputs"][0].get("borrowed_ref")
        if not first or not first["is_mutable"] or first["type"].get("generic") != "S":
            raise NoAdapter("callback_state_not_mut_s", spelled(args["inputs"][0]))
        rest = args["inputs"][1:]
        last = (rest[-1].get("borrowed_ref") or {}) if rest else {}
        tx = bool(last.get("is_mutable")) and (last["type"].get("resolved_path") or {}).get("path", "").split("::")[-1] == "Tx"
        if tx:
            rest = rest[:-1]
        output = args.get("output")
        if output is not None and output.get("primitive") != "bool":
            raise NoAdapter("unsupported_callback_return", spelled(output))
        converted = [convert(doc, a) for a in rest]
        unsupported = [spelled(a) for a, c in zip(rest, converted) if c is None]
        if unsupported:
            raise NoAdapter("unsupported_callback_argument", ", ".join(unsupported))
        return converted, tx, output is not None, "Clone" in extra

    def adapter(doc, ident, choice, f, fn):
        """(name, Rust source) of the adapter for the method `f`, or NoAdapter."""
        inputs, output = fn["sig"]["inputs"], fn["sig"]["output"]
        if not inputs or inputs[0][0] != "self":
            raise NoAdapter("no_self_receiver")
        if inputs[0][1].get("generic") != "Self":
            raise NoAdapter("self_not_by_value", spelled(inputs[0][1]))
        own = [p["name"] for p in fn["generics"]["params"] if "type" in p["kind"] and not p["kind"]["type"].get("is_synthetic")]
        if own != ["S"]:
            raise NoAdapter("method_generics_not_only_s", ", ".join(own))
        if len(inputs) != 2:
            raise NoAdapter("not_exactly_one_parameter", ", ".join(spelled(t) for _, t in inputs[1:]))
        if not output or (output.get("generic") != "Self" and (output.get("resolved_path") or {}).get("id") != int(ident)):
            raise NoAdapter("does_not_return_self", spelled(output))
        args, tx, returns, shared = handler(doc, inputs[1][1])
        name = f"{snake(choice)}_{f['name']}"
        if name in used or name in out:
            raise NoAdapter("adapter_name_taken", name)
        params = [f"a{i}" for i in range(len(args))]
        closure = ["app: &mut App"] + params + (["tx: &mut Tx"] if tx else [])
        call = "f(" + ", ".join(conv.format(p) for (_, conv), p in zip(args, params)) + ")"
        body = f"deliver(app, {'Some(tx)' if tx else 'None'}, || {call})"
        return name, (
            f"pub fn {name}(b: {choice}, f: impl Fn({', '.join(t for t, _ in args)}) -> i64 + 'static) -> {choice} {{\n"
            + ("    let f = std::rc::Rc::new(f);\n" if shared else "")
            + f"    b.{f['name']}(move |{', '.join(closure)}| {body if returns else '{ ' + body + '; }'})\n"
            "}\n"
        )

    out = {}
    for via, path, kind, key, choice in resolved:
        if kind not in ("struct", "enum"):
            continue
        found = defs.find(key)
        if not found:
            continue
        doc, ident = found
        item = doc["index"][ident]["inner"][kind]
        generic_type = bool(item["generics"]["params"])
        if generic_type and decisions is None:
            continue
        for impl_id in item.get("impls", []):
            entry = doc["index"].get(str(impl_id))
            if entry is None:
                continue
            impl = entry["inner"]["impl"]
            if impl.get("trait") or hidden(entry):
                continue
            blocked = "generic_type" if generic_type else "generic_impl" if impl["generics"]["params"] else None
            if blocked and decisions is None:
                continue
            for fid in impl["items"]:
                f = doc["index"].get(str(fid))
                if f is None:
                    continue
                fn = f["inner"].get("function")
                if not fn or f.get("visibility") != "public" or hidden(f):
                    continue
                try:
                    if blocked:
                        raise NoAdapter(blocked)
                    name, source = adapter(doc, ident, choice, f, fn)
                except NoAdapter as no:
                    if decisions is not None:
                        decisions[key, f["name"]] = no.args
                    continue
                out[name] = source
                if adapter_map is not None:
                    adapter_map[key, f["name"]] = name
                if decisions is not None:
                    decisions[key, f["name"]] = None
    return sorted(out.items())


def document():
    """Documents, for each of TARGETS, what the native crate depends on, and returns the Cargo target
    directory holding the JSON: <triple>/hidden with hidden items, then <triple>/doc without. A package with
    the crate's dependencies and lockfile stands in for it."""
    neojac = os.environ.get("NEOJAC_EXE") or shutil.which("neojac")
    if not neojac:
        sys.exit("no neojac: run this as `neojac python -I scripts/gen_rune_exports.py`")
    scan = CRATE / "target" / "export-scan"
    (scan / "src").mkdir(parents=True, exist_ok=True)
    (scan / "src" / "lib.rs").write_text("")
    dependencies = tomllib.loads((CRATE / "Cargo.toml").read_text())["dependencies"]
    tables = [
        f"{name} = {{ {', '.join(f'{key} = {json.dumps(value)}' for key, value in spec.items())} }}\n"
        for name, spec in dependencies.items()
    ]
    (scan / "Cargo.toml").write_text(
        '[package]\nname = "rune_export_scan"\nversion = "0.0.0"\nedition = "2024"\n\n[workspace]\n\n'
        "[dependencies]\n" + "".join(tables)
    )
    shutil.copyfile(CRATE / "Cargo.lock", scan / "Cargo.lock")
    flags = "-Z unstable-options --output-format json"
    env = dict(os.environ, RUSTC_BOOTSTRAP="1", CARGO_TARGET_DIR=str(CRATE / "target"))
    for triple in TARGETS.values():
        command = [neojac, "cargo", "doc", "--lib", "--target", triple]
        built = CRATE / "target" / triple
        subprocess.run(command, cwd=scan, env=dict(env, RUSTDOCFLAGS=f"{flags} --document-hidden-items"), check=True)
        shutil.rmtree(built / "hidden", ignore_errors=True)
        (built / "hidden").mkdir()
        # Moved, so a second run that rustdoc skipped would be missed rather than read with hidden items.
        for path in (built / "doc").glob("*.json"):
            path.rename(built / "hidden" / path.name)
        subprocess.run(command, cwd=scan, env=dict(env, RUSTDOCFLAGS=flags), check=True)
    return CRATE / "target"


def reader(doc_dir):
    """crate_doc(name): the JSON of that crate in `doc_dir`."""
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

    return crate_doc


def load(built):
    """One target's scan: the JSON of each crate of SOURCES, crate_doc(name) for any other's, and
    definitions(name) for the JSON with hidden items."""
    crate_doc = reader(built / "doc")
    return {package: crate_doc(package) for package, _, _ in SOURCES}, crate_doc, reader(built / "hidden")


def kit_sources(files, imports):
    """Keep the Kit imports in one dedicated block alongside hand-written wires."""
    wire = (CRATE.parent / "archwire.jac").read_text()
    block = (
        "graph import {\n"
        "    ui ++> kit { View, Render, Style, styled }\n"
        "    widgets ++> kit { WidgetView, SceneWidgetView }\n"
        f"    native ++> kit {{ {', '.join(sorted(set(imports) | {'El'}))} }}\n"
        "}"
    )
    pattern = r"(?ms)^graph import \{\s+ui \+\+> kit \{.*?^\}"
    if re.search(pattern, wire):
        wire = re.sub(pattern, block, wire)
    else:
        wire = wire.rstrip() + "\n\n" + block + "\n"
    files = {**files, "archwire.jac": wire}
    with tempfile.TemporaryDirectory() as folder:
        for name, text in files.items():
            path = Path(folder) / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        subprocess.run([os.environ.get("NEOJAC_EXE") or "neojac", "fmt", "--fix", folder], check=True)
        return {CRATE.parent / name: (Path(folder) / name).read_text() for name in files}


def write_outputs(files, check):
    if check:
        stale = [path.name for path, text in files.items() if not path.is_file() or path.read_text() != text]
        if stale:
            sys.exit(f"{', '.join(stale)} out of date: run neojac python -I scripts/gen_rune_exports.py")
    else:
        for path, text in files.items():
            path.write_text(text)


def _builder_routes(skipped):
    """Reviewed high-level controls for builders that have no generated tag.

    Use defining paths: headless re-exports often share the Kit builder's name.
    A control is a way to use the builder, not a binding for every option.
    """
    controls = {
        "inputs": """
            containers::editable_grid::view::EditableGrid containers::table::view::Table
            controls::date_picker::field::DateField controls::shortcut_recorder::ShortcutRecorder
            overlays::combobox::Combobox tree::view::Tree
        """,
        "media": """
            ansi_log::view::AnsiLogView=AnsiText code_editor::source::CodeView=CodeBlock
            diff::view::DiffView=Diff image_zoom::Preview image_zoom::frame::PreviewFrame
            image_zoom::pane::ImagePane image_zoom::stage::Stage=ImageStage media_viewer::view::MediaViewer
        """,
        "overlays": """
            overlays::dialog::Dialog overlays::drawer::Drawer overlays::hover_card::HoverCard
            overlays::menu::Menu overlays::menu::menubar::Menubar overlays::overlay::Tooltip
            overlays::popover_widget::Popover overlays::popup_list::PopupList overlays::select::Select
            overlays::sheet::Sheet
        """,
        "panels": """
            ansi_log::virtual_view::LogView code_editor::gutter::LineNumberGutter
            node_graph::view::NodeGraph shell::dock::Dock shell::navigation_stack::NavigationStack
            sortable::list::SortableList swipe_row::SwipeRow timeline::view::Timeline zoom_pan::canvas::Canvas=ZoomCanvas
        """,
        "widgets": """
            shell::tab_strip::TabStrip wheel_picker::date::DateWheel wheel_picker::picker::WheelPicker
            wheel_picker::time::TimeWheel notes::Note
        """,
    }
    handwritten = {}
    for module, paths in controls.items():
        declarations = (CRATE.parent / f"{module}.jac").read_text()
        for spec in paths.split():
            path, _, alias = spec.partition("=")
            key = f"rune_kit_core::{path}"
            name = alias or path.split("::")[-1]
            if key in skipped and re.search(rf"^def {name}\b", declarations, re.M):
                handwritten[key] = f"rune_api.{module}.{name}"
    return {
        "handwritten": handwritten,
        "headless": sorted(key for key in skipped if key.startswith("rune_headless::")),
        "unmapped": sorted(key for key in skipped if not key.startswith("rune_headless::") and key not in handwritten),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--docs", type=Path, help="a Cargo target directory with each target's rustdoc JSON; by default the dependencies are documented first")
    parser.add_argument("--check", action="store_true", help="check Rust exports, Jac Kit bindings and API coverage for drift")
    parser.add_argument("--report", type=Path, default=CRATE / "target" / "rune-api.json",
                        help="destination for the complete machine-readable API inventory")
    args = parser.parse_args()
    sys.path.insert(0, str(Path(__file__).parent))
    import rune_coverage
    import rune_kit
    target_dir = args.docs or document()
    scans = {target: load(target_dir / triple) for target, triple in TARGETS.items()}
    docs, crate_doc, _ = scans["linux"]
    resolved = resolve(docs, crate_doc)
    # Linux's adapters are the API; a target has those it would write the same.
    adapter_map, decisions = {}, {target: {} for target in scans}
    written = {
        target: dict(callbacks(definitions, resolved, adapter_map if target == "linux" else None, decisions[target]))
        for target, (_, _, definitions) in scans.items()
    }
    adapter_targets = {
        name: [target for target in TARGETS if written[target].get(name) == source]
        for name, source in written["linux"].items()
    }
    adapters = [(name, source, cfg(adapter_targets[name], TARGETS)) for name, source in written["linux"].items()]
    elsewhere = {target: paths_of(other, others) for target, (other, others, _) in scans.items() if target != "linux"}

    header = (
        "// Generated by scripts/gen_rune_exports.py from Rune's rustdoc JSON. Do not edit.\n"
        "// Every public item of rune and rune_kit on Linux, re-exported so Jac can import it; a cfg keeps one\n"
        "// to the targets that have it.\n"
        "#![allow(unused_imports, deprecated)]\n"
    )
    files = {
        "exports.rs": header + "\n".join(build(docs, crate_doc, [(name, attr) for name, _, attr in adapters], elsewhere)) + "\n",
        "callbacks.rs": (
            "// Generated by scripts/gen_rune_exports.py from Rune's rustdoc JSON. Do not edit.\n"
            "// Rune builder handlers with the state fixed to App, so Jac can pass a function.\n"
            "#![allow(deprecated)]\nuse super::*;\n\n"
            + "\n".join((f"{attr.rstrip()}\n" if attr else "") + source for _, source, attr in adapters)
        ),
    }
    gen = sys.modules[__name__]
    kit, components, imports, skipped = rune_kit.generate(gen, scans, resolved)
    outputs = {CRATE / "src" / name: text for name, text in files.items()}
    outputs.update(kit_sources(kit, imports))
    report = rune_coverage.inventory(gen, scans, resolved, adapter_map, components, adapter_targets, decisions)
    report["skipped_builders"] = skipped
    report["skipped_builder_routes"] = _builder_routes(skipped)
    data = json.dumps(report, sort_keys=True, separators=(",", ":")) + "\n"
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(data)
    summary = {
        "sha256": hashlib.sha256(data.encode()).hexdigest(),
        "exports": len(resolved),
        "adapters": len(adapters),
        "components": sorted(components.values()),
        "skipped_builders": skipped,
        "skipped_builder_routes": report["skipped_builder_routes"],
        "coverage": report["counts"],
        "manifest": report["manifest"],
        "unmatched": report["unmatched"],
    }
    outputs[CRATE.parent / "coverage.json"] = json.dumps(summary, indent=2, sort_keys=True) + "\n"
    write_outputs(outputs, args.check)
    print(f"{len(resolved)} exports, {len(adapters)} adapters, {len(components)} Kit components; inventory: {args.report}")


if __name__ == "__main__":
    main()
