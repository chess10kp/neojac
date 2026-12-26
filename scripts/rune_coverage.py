"""The inventory of Rune's and Rune Kit's public API, and how much of it the generator reaches.

It counts from rustdoc's JSON, on each platform by itself. "exported" means the native crate re-exports the
item and "adapter" or "component" that the generator writes one for it: neither says that Jac can call the
item or a member of it directly. Callback candidates are found by their signatures (an Fn bound or a
function pointer among the inputs or generics), so one hidden behind a type alias is not found. A signature
fingerprint hashes a callable's receiver, argument and return types and generics, with each item named by its
path, so it changes when the signature does and not when rustdoc renumbers its JSON. Each candidate without
an adapter carries a gap, {"reason", "detail" (optional)}: the generator's own reason where it judged the
method, else why it never does.

The generator passes itself in as `gen`; this module does not import it.
"""
from collections import Counter
import hashlib
import json
import tomllib

# The kinds whose definition is read, for its members or its signature.
DEFINED = {"struct", "enum", "union", "trait", "function"}
# What a definition's body must hold for its members to be counted.
BODY = {
    "struct": ("kind", "impls"),
    "enum": ("variants", "impls"),
    "union": ("fields", "impls"),
    "trait": ("items",),
    "function": ("sig",),
}
MEMBER_COUNTS = {
    "method": "methods",
    "constructor": "constructors",
    "field": "fields",
    "variant": "variants",
    "trait_method": "trait_items",
    "trait_item": "trait_items",
}
FN_TRAITS = {"Fn", "FnMut", "FnOnce"}


def nodes(value):
    """Every JSON object in `value`, itself included."""
    if isinstance(value, dict):
        yield value
        value = value.values()
    elif not isinstance(value, list):
        return
    for part in value:
        yield from nodes(part)


def takes_callback(function):
    return any(
        "function_pointer" in node or isinstance(node.get("path"), str) and node["path"].split("::")[-1] in FN_TRAITS
        for node in nodes([function.get("sig", {}).get("inputs", []), function.get("generics", {})])
    )


def is_constructor(function, ident):
    """An associated function, without self, whose output names the type it belongs to."""
    sig = function.get("sig", {})
    inputs = sig.get("inputs", [])
    if inputs and inputs[0][0] == "self":
        return False
    return any(
        node.get("generic") == "Self" or str((node.get("resolved_path") or {}).get("id")) == str(ident)
        for node in nodes(sig.get("output"))
    )


def normalized(doc, value):
    """`value` with each rustdoc id replaced by the path of the item it names."""
    if isinstance(value, list):
        return [normalized(doc, part) for part in value]
    if not isinstance(value, dict):
        return value
    out = {name: normalized(doc, part) for name, part in value.items() if name not in ("id", "span", "docs")}
    entry = doc["paths"].get(str(value.get("id")))
    if entry:
        out["path"] = "::".join(entry["path"])
    return out


def fingerprint(doc, function):
    sig = function.get("sig", {})
    shape = {
        # An argument's name is no part of the signature, but whether it is self is.
        "inputs": [[name == "self", t] for name, t in sig.get("inputs", [])],
        "output": sig.get("output"),
        "c_variadic": sig.get("is_c_variadic", False),
        "generics": function.get("generics", {}),
        "header": function.get("header", {}),
    }
    text = json.dumps(normalized(doc, shape), sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(text.encode()).hexdigest()[:16]


def definition(definitions, key, kind):
    """(JSON, id) of the `kind` that `key` names; None if no JSON defines it."""
    found = definitions.find(key)
    if not found:
        return None
    doc, ident = found
    if kind in doc["index"][ident]["inner"]:
        return found
    # An item of another kind has the same path, as a function and a module may.
    for other, entry in doc["paths"].items():
        if other in doc["index"] and "::".join(entry["path"]) == key and kind in doc["index"][other]["inner"]:
            return doc, other
    return None


def members(gen, doc, ident, kind):
    """((category, name, function or None) of each public member, whether the JSON holds all of them)."""
    index = doc["index"]
    body = index[ident]["inner"][kind]
    out, complete = [], True

    def items(ids):
        """The items of `ids` that are not hidden; a missing one makes the definition incomplete."""
        nonlocal complete
        for member in ids:
            item = index.get(str(member))
            if item is None:
                complete = False
            elif not gen.hidden(item):
                yield item

    def fields(ids):
        for field in items(ids):
            if field.get("visibility") == "public":
                out.append(("field", field["name"], None))

    if kind == "struct":
        shape = body["kind"]
        if isinstance(shape, dict):
            if "plain" in shape:
                fields(shape["plain"]["fields"])
            else:  # a tuple struct, with null for each private field
                fields(i for i in shape["tuple"] if i is not None)
    elif kind == "union":
        fields(body["fields"])
    elif kind == "enum":
        out.extend(("variant", variant["name"], None) for variant in items(body["variants"]))
    elif kind == "trait":
        for item in items(body["items"]):
            function = item["inner"].get("function")
            if function is None:
                out.append(("trait_item", item["name"], None))
            else:
                out.append(("trait_method", item["name"], function))

    for impl_item in items(body.get("impls", [])):
        impl = impl_item["inner"]["impl"]
        if impl.get("trait"):
            continue
        for item in items(impl["items"]):
            function = item["inner"].get("function")
            if function is None or item.get("visibility") != "public":
                continue
            category = "constructor" if is_constructor(function, ident) else "method"
            out.append((category, item["name"], function))
    return out, complete


def manifest(crate):
    """The revision and feature flags the native crate builds Rune with."""
    data = tomllib.loads((crate / "Cargo.toml").read_text())
    keys = ("git", "rev", "version", "default-features", "features")
    return {
        "features": data.get("features", {}),
        "dependencies": {
            name: {key: spec[key] for key in keys if key in spec} if isinstance(spec, dict) else {"version": spec}
            for name, spec in sorted(data.get("dependencies", {}).items())
        },
    }


def scan_platform(gen, scan, target, exports, items):
    """Adds what one target's JSON names to `items`, {(kind, key): record}."""
    docs, crate_doc, hidden_doc = scan
    named = {}
    for package, via, _ in gen.SOURCES:
        paths = gen.public_paths(docs[package], crate_doc)
        for path, kind, key, _ in gen.reachable(docs[package], crate_doc):
            every = [(via, tuple(p)) for _, p, k in paths[key] if k == kind]
            # An id in a local: key is this JSON's own, so the path stands for the item instead.
            identity = "local:" + "::".join([via, *path]) if key.startswith("local:") else key
            entry = named.setdefault((kind, identity), (key, set()))
            entry[1].update(every or [(via, tuple(path))])

    definitions = gen.Definitions(hidden_doc)
    for (kind, identity), (key, paths) in named.items():
        record = items.setdefault(
            (kind, identity),
            {"key": identity, "kind": kind, "lookup": key, "crates": set(), "aliases": set(), "platforms": {}, "members": {}},
        )
        aliases = sorted("::".join([via, *path]) for via, path in paths)
        names = sorted({exports[path] for path in paths if path in exports})
        record["crates"].update(via for via, _ in paths)
        record["aliases"].update(aliases)
        here = {"paths": aliases, "exported": bool(names), "exported_names": names, "definition": "not_required"}
        record["platforms"][target] = here
        if kind not in DEFINED:
            continue
        here["definition"] = "unresolved"
        found = definition(definitions, key, kind)
        if not found:
            here["reason"] = "definition_not_found"
            continue
        doc, ident = found
        body = doc["index"][ident]["inner"][kind]
        if any(part not in body for part in BODY[kind]):
            here["reason"] = "definition_incomplete"
            continue
        if kind == "function":
            here["definition"] = "resolved"
            here["signature"] = fingerprint(doc, body)
            here["callback_candidate"] = takes_callback(body)
            continue
        found_members, complete = members(gen, doc, ident, kind)
        if complete:
            here["definition"] = "resolved"
        else:
            here["reason"] = "definition_incomplete"
        # Impls for different type arguments may give one name several signatures.
        signatures = {}
        for category, name, function in found_members:
            member = record["members"].setdefault(
                (category, name),
                {"category": category, "name": name, "platforms": [], "callback_platforms": [], "signatures": {}},
            )
            if target not in member["platforms"]:
                member["platforms"].append(target)
            if function is None:
                continue
            signatures.setdefault((category, name), set()).add(fingerprint(doc, function))
            if takes_callback(function) and target not in member["callback_platforms"]:
                member["callback_platforms"].append(target)
        for member, found in signatures.items():
            record["members"][member]["signatures"][target] = sorted(found)


def count(records, target):
    """The counts of those of `records` that `target` has."""
    out = dict.fromkeys(
        ("items", "exported", "missing", "unresolved", "components", "methods", "constructors", "fields", "variants",
         "trait_items", "methods_with_adapter", "callback_candidates", "callback_candidates_without_adapter"),
        0,
    )
    kinds, gaps = {}, Counter()
    for record in records:
        here = record["platforms"].get(target)
        if here is None:
            continue
        kind = kinds.setdefault(record["kind"], {"items": 0, "exported": 0, "missing": 0})
        status = "exported" if here["exported"] else "missing"
        for bucket in (out, kind):
            bucket["items"] += 1
            bucket[status] += 1
        out["unresolved"] += here["definition"] == "unresolved"
        out["components"] += "component" in record
        if here.get("callback_candidate"):
            out["callback_candidates"] += 1
            out["callback_candidates_without_adapter"] += 1
            gaps[here["callback_gap"]["reason"]] += 1
        for member in record["members"]:
            if target not in member["platforms"]:
                continue
            out[MEMBER_COUNTS[member["category"]]] += 1
            adapted = target in member.get("adapter_platforms", ())
            out["methods_with_adapter"] += adapted
            if target in member["callback_platforms"]:
                out["callback_candidates"] += 1
                if not adapted:
                    out["callback_candidates_without_adapter"] += 1
                    gaps[member["callback_gaps"][target]["reason"]] += 1
    out["callback_gaps"] = dict(sorted(gaps.items()))
    out["kinds"] = dict(sorted(kinds.items()))
    return out


def callback_gap(kind, key, name, target, types, adapter_map, decisions):
    """Why `target` has no adapter for a callback candidate; `name` is None for a free function."""
    if name is None:
        return {"reason": "free_function"}
    if kind == "trait":
        return {"reason": "trait_method"}
    if kind == "union":
        return {"reason": "union_method"}
    if key not in types:
        return {"reason": "type_not_in_linux_exports"}
    decided = decisions.get(target, {})
    if (key, name) not in decided:
        return {"reason": "definition_not_read"}
    if decided[key, name] is None:
        # The target could write one, but callbacks.rs holds only Linux's adapters.
        return {"reason": "adapter_differs_from_linux" if (key, name) in adapter_map else "no_linux_adapter"}
    reason, detail = decided[key, name]
    return {"reason": reason} if detail is None else {"reason": reason, "detail": detail}


def reached(record, target, via):
    """Whether `target`'s JSON names the item through the crate `via`."""
    here = record["platforms"].get(target)
    return here is not None and any(path.startswith(f"{via}::") for path in here["paths"])


def inventory(gen, scans, resolved, adapter_map, kit_map, adapter_targets=None, decisions=None):
    """The JSON-serializable inventory.

    `scans` is {target_os: gen.load(..)} as in gen.main, `resolved` Linux's gen.resolve list, `adapter_map`
    {(canonical key, method name): adapter name} and `kit_map` {canonical key: Jac component name}.
    `adapter_targets` is {adapter name: [target_os]}, where each adapter's cfg keeps it; without it, adapters
    are Linux's alone. `decisions` is {target_os: what gen.callbacks decided on it}.

    Schema 2 adds the gaps: platforms.<target_os>.callback_gap on a free function, members[].callback_gaps.<target_os>
    on a member, and their tally by reason in counts.<target_os>.(total|crates.<via>).callback_gaps."""
    targets = sorted(scans, key=lambda target: (target != "linux", target))
    exports = {(via, tuple(path)): choice for via, path, _, _, choice in resolved}
    types = {key for _, _, kind, key, _ in resolved if kind in ("struct", "enum")}
    decisions = decisions or {}
    items = {}
    for target in targets:
        scan_platform(gen, scans[target], target, exports, items)

    adapters, components = set(), set()
    records = []
    for (kind, identity), record in sorted(items.items(), key=lambda pair: (pair[0][1], pair[0][0])):
        key = record.pop("lookup")
        # An adapter or component belongs to a type, not to a function or constant at the same path.
        if kind in ("struct", "enum") and key in kit_map:
            record["component"] = kit_map[key]
            components.add(key)
        for (category, name), member in record["members"].items():
            if category == "method" and kind in ("struct", "enum") and (key, name) in adapter_map:
                adapter = member["adapter"] = adapter_map[key, name]
                on = ("linux",) if adapter_targets is None else adapter_targets.get(adapter, ())
                member["adapter_platforms"] = [target for target in member["platforms"] if target in on]
                adapters.add((key, name))
            gaps = {
                target: callback_gap(kind, key, name, target, types, adapter_map, decisions)
                for target in member["callback_platforms"]
                if target not in member.get("adapter_platforms", ())
            }
            if gaps:
                member["callback_gaps"] = gaps
        for target, here in record["platforms"].items():
            if here.get("callback_candidate"):
                here["callback_gap"] = callback_gap(kind, key, None, target, types, adapter_map, decisions)
        record["members"] = [member for _, member in sorted(record["members"].items())]
        record["crates"] = sorted(record["crates"])
        record["aliases"] = sorted(record["aliases"])
        records.append(record)

    return {
        "schema_version": 2,
        "manifest": manifest(gen.CRATE),
        "platforms": targets,
        "counts": {
            target: {
                "total": count(records, target),
                "crates": {via: count([r for r in records if reached(r, target, via)], target) for _, via, _ in gen.SOURCES},
            }
            for target in targets
        },
        "unmatched": {
            "adapters": [[key, method, name] for (key, method), name in sorted(adapter_map.items()) if (key, method) not in adapters],
            "components": [[key, name] for key, name in sorted(kit_map.items()) if key not in components],
        },
        "items": records,
    }
