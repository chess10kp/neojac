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
handler through it: slider_on_change_tx(b, f) takes a Jac f(value, done) -> int, as on_press does.
rune_types converts callback inputs to owned values. Optional answers use provide(); edit lenses
use handles into App storage rather than returning a mutable reference from Jac.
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
# Methods adapted by name, as (exported type, method), where Jac cannot take the signature directly:
# row handlers that read the state, which a Jac one answers without it, and borrowed lists of text.
ROW_PROVIDER_METHODS = {("El", "virtual_rows"), ("El", "virtual_row_labels")}
OWNED_ARGUMENT_METHODS = {("El", "accepts_extensions")}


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
    if "array" in t:
        return f"[{spelled(t['array']['type'])}; {t['array']['len']}]"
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
    """Adapters that fix a handler's state type to App: (name, Rust source), sorted by name.
    `definitions(crate, required)` is the JSON with hidden items that each type's methods are read from.
    `decisions`, if given, receives {(canonical key, method name): None for an adapter, else (reason, detail)}
    for every visible public method of each exported struct and enum, and, with None for the method name,
    every exported function. `adapter_map` is keyed the same way."""
    import rune_types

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
        return rune_types.convert(doc, t, named, defs)

    def bounds_of(generics, name):
        """The bounds a generics list puts on its type parameter `name`, inline and in the where clause."""
        found = []
        for param in generics.get("params", []):
            if param["name"] == name and "type" in param["kind"]:
                found += param["kind"]["type"].get("bounds", [])
        for predicate in generics.get("where_predicates", []):
            bound = predicate.get("bound_predicate")
            if bound and bound["type"].get("generic") == name:
                found += bound["bounds"]
        return found

    def traits_of(bounds):
        return [b["trait_bound"]["trait"] for b in bounds if "trait_bound" in b]

    def callback_bounds(t, generics):
        """The bounds of a parameter that is a closure, written impl Fn or as a generic F: Fn; else None."""
        bounds = t.get("impl_trait") or (bounds_of(generics, t["generic"]) if "generic" in t else [])
        if any(tr["path"].split("::")[-1] in ("Fn", "FnMut", "FnOnce") for tr in traits_of(bounds)):
            return bounds
        return None

    def provided(doc, t):
        """The type Jac returns for a handler that returns the owned Option<T> `t`, else None."""
        path = t.get("resolved_path")
        if not path or rune_types.std_name(doc, path) != "Option":
            return None
        args = rune_types.type_args(path)
        if not args or len(args) != 1:
            return None
        inner = args[0]
        if inner.get("primitive") in rune_types.PRIMITIVES:
            return f"Option<{inner['primitive']}>"
        named_path = inner.get("resolved_path")
        if named_path and not named_path.get("args") and rune_types.std_name(doc, named_path) == "String":
            return "Option<String>"
        alias, _ = named(doc, inner)
        return alias and f"Option<{alias}>"

    def edit_lens(doc, bounds, state, var):
        """Only an App-owned slot can lend a mutable value for the lifetime of the App borrow."""
        traits = traits_of(bounds)
        if not state or len(traits) != 1 or traits[0]["path"].split("::")[-1] != "Fn":
            return None
        args = (traits[0].get("args") or {}).get("parenthesized")
        if not args or len(args["inputs"]) != 1:
            return None
        first = args["inputs"][0].get("borrowed_ref")
        if not first or not first["is_mutable"] or first["type"] != {"generic": state}:
            return None
        output = args["output"] or {}
        path = output.get("resolved_path")
        optional = path and rune_types.std_name(doc, path) == "Option"
        if optional:
            types = rune_types.type_args(path)
            if not types or len(types) != 1:
                return None
            output = types[0]
        ref = output.get("borrowed_ref")
        if not ref or not ref["is_mutable"] or ref.get("lifetime") != first.get("lifetime"):
            return None
        ty, key = named(doc, ref["type"])
        if key == "rune_edit::TextEdit":
            # Reuse the draft that box_text and box_set access.
            if not optional:
                return "EditorId", f"text_box::lend_draft({var})"
            return "Option<EditorId>", f"move |app: &mut App| app.store.drafts.get_mut(&{var}.as_ref()?.0)"
        path = ref["type"].get("resolved_path")
        if not ty and path and rune_types.std_name(doc, path) == "String":
            ty = "String"
        if not ty:
            return None
        if optional:
            return f"Option<EditSlot<{ty}>>", f"move |app: &mut App| Some({var}.as_ref()?.edit(app))"
        return f"EditSlot<{ty}>", f"move |app: &mut App| {var}.edit(app)"

    def row_provider(doc, bounds, state):
        """(the type Jac returns, how it becomes the Rust one) of a handler that is Fn(&S, usize) answering
        Cow<str> or El; else None."""
        traits = traits_of(bounds)
        if not state or len(traits) != 1 or traits[0]["path"].split("::")[-1] != "Fn":
            return None
        args = (traits[0].get("args") or {}).get("parenthesized")
        if not args or len(args["inputs"]) != 2 or args["inputs"][1] != {"primitive": "usize"}:
            return None
        first = args["inputs"][0].get("borrowed_ref")
        if not first or first["is_mutable"] or first["type"] != {"generic": state}:
            return None
        output = args.get("output") or {}
        if named(doc, output)[0] == "El":
            return "El", "{}"
        path = output.get("resolved_path")
        if not path or rune_types.std_name(doc, path) != "Cow":
            return None
        applied = ((path.get("args") or {}).get("angle_bracketed") or {}).get("args", [])
        if [a["type"] for a in applied if "type" in a] != [{"primitive": "str"}]:
            return None
        return "String", "{}.into()"

    def handler(doc, bounds, state, transaction):
        """The handler's (arguments, takes a Tx, what it returns, must be Clone) when it is Fn(&mut S, ..).
        What it returns is None, "bool" or an owned Option<T>, as Jac spells it."""
        traits = {tr["path"].split("::")[-1]: tr for tr in traits_of(bounds)}
        trait = "FnOnce" if transaction and "FnOnce" in traits else "Fn"
        if trait not in traits:
            raise NoAdapter("callback_is_fn_mut_or_fn_once")
        extra = set(traits) - {trait}
        if extra - {"Clone"}:
            raise NoAdapter("callback_has_extra_bounds", ", ".join(sorted(extra - {"Clone"})))
        args = (traits[trait].get("args") or {}).get("parenthesized")
        if not args or not args["inputs"]:
            raise NoAdapter("callback_state_not_mut_s")
        output = args.get("output")
        if output == {"tuple": []}:
            output = None
        returns = None if output is None else spelled(output)
        first = args["inputs"][0].get("borrowed_ref")
        if not state or not first or first["type"].get("generic") != state or not first["is_mutable"]:
            if state and first and first["type"].get("generic") == state:
                kind = {None: "callback_reads_state", "bool": "callback_state_predicate"}
                raise NoAdapter(kind.get(returns, "callback_state_value_provider"), returns)
            if returns not in (None, "bool"):
                raise NoAdapter("callback_value_provider", returns)
            raise NoAdapter("callback_state_not_mut_s", spelled(args["inputs"][0]))
        if returns not in (None, "bool"):
            if "&mut " in returns:
                raise NoAdapter("callback_is_lens", returns)
            returns = provided(doc, output)
            if not returns:
                raise NoAdapter("unsupported_callback_return", spelled(output))
        rest = args["inputs"][1:]
        last = (rest[-1].get("borrowed_ref") or {}) if rest else {}
        tx = bool(last.get("is_mutable")) and (last["type"].get("resolved_path") or {}).get("path", "").split("::")[-1] == "Tx"
        if tx:
            rest = rest[:-1]
        converted = [convert(doc, a) for a in rest]
        unsupported = [spelled(a) for a, c in zip(rest, converted) if c is None]
        if unsupported:
            raise NoAdapter("unsupported_callback_argument", ", ".join(unsupported))
        return converted, tx, returns, "Clone" in extra

    def value(doc, t):
        """(the type Jac passes, how it becomes the Rust parameter) of an argument that is no closure."""
        if t.get("primitive") in rune_types.PRIMITIVES:
            return t["primitive"], "{}"
        if "impl_trait" in t:
            traits = traits_of(t["impl_trait"])
            args = ((traits[0].get("args") or {}).get("angle_bracketed") or {}).get("args", []) if len(traits) == 1 else []
            if args and traits[0]["path"].split("::")[-1] == "Into" and spelled(args[0].get("type")) == "String":
                return "String", "{}"
        ref = t.get("borrowed_ref")
        if ref and not ref["is_mutable"]:
            if ref["type"].get("primitive") == "str":
                return "String", "&{}"
            element = (ref["type"].get("slice") or {}).get("borrowed_ref")
            if element and not element["is_mutable"] and element["type"].get("primitive") == "str":
                return "Vec<String>", "&{}.iter().map(String::as_str).collect::<Vec<_>>()"
            alias, _ = named(doc, ref["type"])
            if alias:
                return alias, "&{}"
        path = t.get("resolved_path")
        if path:
            head = path["path"].split("::")[-1]
            if head == "String":
                return "String", "{}"
            args = ((path.get("args") or {}).get("angle_bracketed") or {}).get("args", [])
            if head == "Option" and len(args) == 1 and "type" in args[0]:
                inner = args[0]["type"]
                if inner.get("primitive") in rune_types.PRIMITIVES:
                    return f"Option<{inner['primitive']}>", "{}"
                borrowed = inner.get("borrowed_ref")
                if borrowed and not borrowed["is_mutable"] and borrowed["type"].get("primitive") == "str":
                    return "Option<String>", "{}.as_deref()"
                alias, _ = named(doc, inner)
                if alias:
                    return f"Option<{alias}>", "{}"
        alias, _ = named(doc, t)
        return (alias, "{}") if alias else None

    def returned(doc, t, ident, owner, state):
        """The type the adapter returns for a method or function that returns `t`, not ()."""
        if t.get("generic") == "Self" and owner:
            return owner
        path = t.get("resolved_path")
        if path:
            args = ((path.get("args") or {}).get("angle_bracketed") or {}).get("args", [])
            of_state = all(state and (a.get("type") or {}).get("generic") == state for a in args)
            if ident is not None and path.get("id") == int(ident) and of_state:
                return owner
            choice = names.get(key_of(doc, path["id"]))
            if args and of_state and choice and choice[1] in ("struct", "enum"):
                return f"{choice[0]}<{', '.join('App' for _ in args)}>"
        alias, _ = named(doc, t)
        if not alias:
            raise NoAdapter("unsupported_return", spelled(t))
        return alias

    def adapter(doc, name, fn, ident=None, choice=None, method=None, owner_state=None):
        """(name, Rust source) of the adapter for a free function `method` is None for, or for `method` of
        the type `choice`, whose state parameter is `owner_state` if it is generic; or NoAdapter."""
        header, generics = fn.get("header") or {}, fn["generics"]
        if header.get("is_unsafe") or header.get("is_async"):
            raise NoAdapter("unsafe_or_async_function")
        inputs, output = fn["sig"]["inputs"], fn["sig"]["output"]
        receiver = None
        if inputs and inputs[0][0] == "self":
            receiver, inputs = inputs[0][1], inputs[1:]
        own = [p["name"] for p in generics["params"] if "type" in p["kind"] and not p["kind"]["type"].get("is_synthetic")]
        state = owner_state or ("S" if "S" in own else None)
        closures = [callback_bounds(t, generics) for _, t in inputs]
        if any("function_pointer" in t for _, t in inputs):
            raise NoAdapter("callback_is_fn_pointer")
        if not any(closures) and (choice, method) not in OWNED_ARGUMENT_METHODS:
            raise NoAdapter("no_callback_parameter")
        closure_generics = {t["generic"] for (_, t), bounds in zip(inputs, closures) if bounds and "generic" in t}
        unused = [g for g in own if g != state and g not in closure_generics]
        if unused:
            raise NoAdapter("method_generics_not_only_s", ", ".join(unused))
        constrained = {"S", *closure_generics}
        for predicate in generics.get("where_predicates", []):
            bound = predicate.get("bound_predicate")
            if not bound or bound["type"].get("generic") not in constrained:
                raise NoAdapter("unsupported_where_clause")
        if state:
            required = [tr["path"] for tr in traits_of(bounds_of(generics, state))]
            if required:
                raise NoAdapter("state_has_bounds", ", ".join(required))

        owner = choice and (f"{choice}<App>" if owner_state else choice)
        consuming = receiver is None or receiver.get("generic") == "Self"
        # Tx is lent to a running handler, not an owned builder. Stored completions
        # must go through deliver too, without taking ownership of the transaction.
        transaction = not consuming and owner == "Tx"
        if not consuming:
            borrowed = receiver.get("borrowed_ref")
            if not borrowed or borrowed["type"].get("generic") != "Self":
                raise NoAdapter("unsupported_receiver", spelled(receiver))
            chains = output and ((output.get("borrowed_ref") or {}).get("type") or {}).get("generic") == "Self"
            if output not in (None, {"tuple": []}) and not chains:
                raise NoAdapter("non_consuming_receiver_returns_value", spelled(output))

        params, arguments, shared, position = [], [], [], 0
        many = sum(map(bool, closures)) > 1
        for (_, t), bounds in zip(inputs, closures):
            if bounds is None:
                converted = value(doc, t)
                if converted is None:
                    raise NoAdapter("unsupported_parameter", spelled(t))
                params.append(f"v{len(params)}: {converted[0]}")
                arguments.append(converted[1].format(f"v{len(params) - 1}"))
                continue
            # A handler the receiver does not keep could run while the caller still holds the state.
            if not consuming and {"outlives": "'static"} not in bounds:
                raise NoAdapter("callback_not_stored")
            slot = f"id{position}" if many else "id"
            rows = (choice, method) in ROW_PROVIDER_METHODS and row_provider(doc, bounds, state)
            if rows:
                run = f"f{position}" if many else "f"
                position += 1
                params.append(f"{run}: impl Fn(usize) -> {rows[0]} + 'static")
                answer = rows[1].format(f"{run}(row)")
                arguments.append(f"move |_: &App, row| {answer}")
                continue
            lens = edit_lens(doc, bounds, state, slot)
            if lens:
                params.append(f"{slot}: {lens[0]}")
                arguments.append(lens[1])
                position += 1
                continue
            args, tx, returns, clone = handler(doc, bounds, state, transaction)
            run = f"f{position}" if many else "f"
            position += 1
            names_in = [f"a{i}" for i in range(len(args))]
            closure = ["app: &mut App"] + names_in + (["tx: &mut Tx"] if tx else [])
            call = f"{run}(" + ", ".join(conv.format(p) for (_, conv), p in zip(args, names_in)) + ")"
            answers = returns not in (None, "bool")
            body = f"{'provide' if answers else 'deliver'}(app, {'Some(tx)' if tx else 'None'}, || {call})"
            params.append(f"{run}: impl Fn({', '.join(t for t, _ in args)}) -> {returns if answers else 'i64'} + 'static")
            arguments.append(f"move |{', '.join(closure)}| {body if returns else '{ ' + body + '; }'}")
            if clone:
                shared.append(f"    let {run} = std::rc::Rc::new({run});\n")

        if receiver is not None:
            mutable = not consuming and receiver["borrowed_ref"]["is_mutable"]
            if transaction:
                params.insert(0, "b: &mut Tx" if mutable else "b: &Tx")
            else:
                params.insert(0, f"{'mut ' if mutable else ''}b: {owner}")
            target = f"b.{method}"
        elif method:
            target = f"{choice}::<App>::{method}" if owner_state else f"{choice}::{method}"
        else:
            target = choice
        call = f"{target}({', '.join(arguments)})"
        if transaction:
            result, body = None, f"    {call};\n"
        elif not consuming:
            result, body = owner, f"    {call};\n    b\n"
        elif output in (None, {"tuple": []}):
            result, body = None, f"    {call};\n"
        else:
            result, body = returned(doc, output, ident, owner, state), f"    {call}\n"
        if name in used or name in out:
            raise NoAdapter("adapter_name_taken", name)
        arrow = f" -> {result}" if result else ""
        return name, f"pub fn {name}({', '.join(params)}){arrow} {{\n{''.join(shared)}{body}}}\n"

    def owner_state_of(item, impl):
        """The state parameter of the impl's type, None if the type is not generic; NoAdapter unless the
        type and the impl are both generic over the state S alone, or neither is generic."""
        declared, params = item["generics"]["params"], impl["generics"]["params"]
        if not declared:
            if params:
                raise NoAdapter("generic_impl")
            return None

        def only_state(found):
            return len(found) == 1 and found[0]["name"] == "S" and "type" in found[0]["kind"]

        if not only_state(declared):
            raise NoAdapter("generic_type")
        applied = (((impl.get("for") or {}).get("resolved_path") or {}).get("args") or {}).get("angle_bracketed", {}).get("args", [])
        if not only_state(params) or [a.get("type") for a in applied] != [{"generic": "S"}]:
            raise NoAdapter("generic_impl")
        required = [tr["path"] for tr in traits_of(bounds_of(item["generics"], "S") + bounds_of(impl["generics"], "S"))]
        if required:
            raise NoAdapter("state_has_bounds", ", ".join(required))
        return "S"

    def record(decided, make):
        try:
            name, source = make()
            if name in out:
                raise NoAdapter("adapter_name_taken", name)
        except NoAdapter as no:
            if decisions is not None:
                decisions[decided] = no.args
            return
        out[name] = source
        if adapter_map is not None:
            adapter_map[decided] = name
        if decisions is not None:
            decisions[decided] = None

    out = {}
    for via, path, kind, key, choice in resolved:
        if kind not in ("struct", "enum", "function"):
            continue
        found = defs.find(key)
        if not found:
            continue
        doc, ident = found
        if kind == "function":
            fn = doc["index"][ident]["inner"].get("function")
            if fn and not hidden(doc["index"][ident]):
                record((key, None), lambda: adapter(doc, f"app_{choice}", fn, choice=choice))
            continue
        item = doc["index"][ident]["inner"][kind]
        for impl_id in item.get("impls", []):
            entry = doc["index"].get(str(impl_id))
            if entry is None:
                continue
            impl = entry["inner"]["impl"]
            if impl.get("trait") or hidden(entry):
                continue
            for fid in impl["items"]:
                f = doc["index"].get(str(fid))
                if f is None:
                    continue
                fn = f["inner"].get("function")
                if not fn or f.get("visibility") != "public" or hidden(f):
                    continue

                def make():
                    state = owner_state_of(item, impl)
                    return adapter(doc, f"{snake(choice)}_{f['name']}", fn, ident, choice, f["name"], state)

                record((key, f["name"]), make)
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
    parser.add_argument("--probe", action="store_true", help="type-check generated direct calls on Linux and annotate the report")
    parser.add_argument("--probe-only", action="append", metavar="KEY", help="probe only this canonical callback key (repeatable)")
    parser.add_argument("--emit-probes", type=Path, help="write direct-call probe inputs instead of running the compiler")
    parser.add_argument("--report", type=Path, default=CRATE / "target" / "rune-api.json",
                        help="destination for the complete machine-readable API inventory")
    args = parser.parse_args()
    if (args.probe or args.probe_only) and sys.platform != "linux":
        parser.error("direct-call probes require the Linux target")
    sys.path.insert(0, str(Path(__file__).parent))
    import rune_coverage
    import rune_kit
    if (args.probe or args.probe_only) and not args.emit_probes:
        # Do not keep the allocator's rustdoc arenas resident during native type checking.
        import rune_probes
        neojac = os.environ.get("NEOJAC_EXE") or "neojac"
        with tempfile.TemporaryDirectory() as folder:
            plan = Path(folder) / "calls.json"
            subprocess.run([neojac, "python", "-I", __file__, *sys.argv[1:], "--emit-probes", str(plan)], check=True)
            calls = json.loads(plan.read_text())
        evidence = rune_probes.probe(calls)
        report = json.loads(args.report.read_text())
        rune_coverage.classify_access(report, "linux", evidence)
        args.report.write_text(json.dumps(report, sort_keys=True, separators=(",", ":")) + "\n")
        print(f"{len(evidence)} Linux calls probed: {report['access']['linux']['totals']}")
        return
    target_dir = args.docs or document()
    scans = {target: load(target_dir / triple) for target, triple in TARGETS.items()}
    docs, crate_doc = scans["linux"][:2]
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

    def publish():
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(json.dumps(report, sort_keys=True, separators=(",", ":")) + "\n")

    if any(report["unmatched"].values()):
        publish()
        sys.exit(f"generated bindings not matched to Rune items: {report['unmatched']}")
    data = json.dumps(report, sort_keys=True, separators=(",", ":")) + "\n"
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
    if args.emit_probes:
        import rune_probes
        only = set(args.probe_only) if args.probe_only else None
        calls = rune_probes.candidates(gen, scans, resolved, report, "linux", only)
        if not calls:
            sys.exit("no matching Rune callback probes")
        if only and only - calls.keys():
            sys.exit(f"no direct-call probe for: {', '.join(sorted(only - calls.keys()))}")
        args.emit_probes.write_text(json.dumps(calls, default=sorted))
    # Compiler evidence is host-specific and must not affect the rustdoc drift check.
    for target in TARGETS:
        rune_coverage.classify_access(report, target, {})
    publish()
    print(f"{len(resolved)} exports, {len(adapters)} adapters, {len(components)} Kit components; inventory: {args.report}")


if __name__ == "__main__":
    main()
