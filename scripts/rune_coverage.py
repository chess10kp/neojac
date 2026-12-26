"""The inventory of Rune's and Rune Kit's public API, and how much of it the generator reaches.

It counts from rustdoc's JSON, on each platform by itself. "exported" means the native crate re-exports the
item and "adapter" or "component" that the generator writes one for it: neither says that Jac can call the
item or a member of it directly. Callback candidates are found by their signatures (an Fn bound or a
function pointer among the inputs or generics, the enclosing impl's or trait's bounds included), so one hidden
behind a type alias is not found. Each has a role, from what its callbacks return and how long they live: an
"event" reports something, a "lens" lends part of what it borrows, a "provider" hands back a value, and a
"non_event" runs within the call and is never stored ("unclassified": no signature to judge by). A signature
fingerprint hashes a callable's receiver, argument and return types and generics, with each item named by its
path, so it changes when the signature does and not when rustdoc renumbers its JSON. Each candidate without
an adapter carries a gap, {"reason", "detail" (optional)}: the generator's own reason where it judged the
callable, else why it never does. Its blanket reasons for generics are replaced by the declarations that block.

The generator passes itself in as `gen`; this module does not import it.

classify_access then says of each candidate how Jac can reach it. Only "direct" rests on Jac evidence: an
adapter, generated or handwritten, is Rust that exists, not proof that a Jac program ran it.
"""
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import tomllib

API = Path(__file__).resolve().parent.parent / "libraries" / "rune_api"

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
FN_TRAITS = {"Fn", "FnMut", "FnOnce", "AsyncFn", "AsyncFnMut", "AsyncFnOnce"}
# A callable with several callbacks has the first of these roles that one of them has.
ROLES = ("event", "lens", "provider", "non_event", "unclassified")
ACCESS = ("direct", "generated_adapter", "handwritten_adapter", "unsupported", "unverified")
# Wrappers in native/src that pass a Jac callback to a candidate:
# candidate: (module, Rust function that calls it, symbol the module's Jac implementation uses).
HANDWRITTEN = {
    "rune_el::el::El::on_drag": ("events", "region_on_drag", "region_on_drag"),
    "rune_el::el::El::on_drop_files": ("events", "region_on_drop_files", "region_on_drop_files"),
    "rune_host::app::App::on_open_files": ("shell", "configure_app", "on_open_files"),
    "rune_host::app::App::on_open_url": ("shell", "configure_app", "on_open_url"),
    "rune_kit_core::code_editor::gutter::LineNumberGutter::on_gutter_press": ("panels", "scene_gutter", "scene_gutter"),
    "rune_kit_core::controls::shortcut_recorder::ShortcutRecorder::on_change": ("inputs", "scene_shortcut", "scene_shortcut"),
    "rune_kit_core::media_viewer::view::MediaViewer::on_playhead": ("media", "media_viewer", "media_viewer"),
    "rune_kit_core::overlays::sheet::Sheet::on_close_tx": ("overlays", "overlay_sheet", "overlay_sheet"),
    "rune_kit_core::shell::dock::Dock::on_pane_drop": ("panels", "scene_dock", "scene_dock"),
    "rune_kit_core::shell::dock::Dock::on_ratio_change_tx": ("panels", "scene_dock", "scene_dock"),
    "rune_kit_core::shell::navigation_stack::NavigationStack::on_pop": ("panels", "scene_navigation", "scene_navigation"),
    "rune_kit_core::shell::tab_strip::TabStrip::on_close": ("widgets", "widget_tab_strip", "widget_tab_strip"),
    "rune_kit_core::shell::tab_strip::TabStrip::on_reorder": ("widgets", "widget_tab_strip", "widget_tab_strip"),
    "rune_kit_core::shell::tab_strip::TabStrip::on_select": ("widgets", "widget_tab_strip", "widget_tab_strip"),
    "rune_kit_core::timeline::view::Timeline::on_playhead": ("panels", "scene_timeline", "scene_timeline"),
    "rune_kit_core::tree::view::Tree::on_open": ("inputs", "scene_tree", "scene_tree"),
    "rune_kit_core::tree::view::Tree::on_select": ("inputs", "scene_tree", "scene_tree"),
    "rune_kit_core::tree::view::Tree::on_toggle": ("inputs", "scene_tree", "scene_tree"),
    "rune_kit_core::wheel_picker::date::DateWheel::on_change": ("widgets", "widget_date_wheel", "widget_date_wheel"),
    "rune_kit_core::wheel_picker::picker::WheelPicker::on_change": ("widgets", "widget_wheel", "widget_wheel"),
    "rune_kit_core::wheel_picker::time::TimeWheel::on_change": ("widgets", "widget_time_wheel", "widget_time_wheel"),
}
# The generator's reasons that name no particular constraint, and the reasons that do.
GENERIC_REASONS = {"generic_type": "unsupported_type_generics", "generic_impl": "unsupported_impl_generics"}


def nodes(value):
    """Every JSON object in `value`, itself included."""
    if isinstance(value, dict):
        yield value
        value = value.values()
    elif not isinstance(value, list):
        return
    for part in value:
        yield from nodes(part)


def bounds_of(*generics):
    """{type parameter: every bound that the `generics` put on it}."""
    out = {}
    for declared in generics:
        for param in declared.get("params", []):
            out.setdefault(param["name"], []).extend(param["kind"].get("type", {}).get("bounds", []))
        for predicate in declared.get("where_predicates", []):
            bound = predicate.get("bound_predicate")
            if bound and "generic" in bound["type"]:
                out.setdefault(bound["type"]["generic"], []).extend(bound["bounds"])
    return out


def callbacks_in(value, bounds, stored=True, seen=frozenset()):
    """(inputs, output, can be stored) of each callback the type `value` takes."""
    if isinstance(value, list):
        for part in value:
            yield from callbacks_in(part, bounds, stored, seen)
    if not isinstance(value, dict):
        return
    if "function_pointer" in value:
        sig = value["function_pointer"].get("sig", {})
        yield [t for _, t in sig.get("inputs", [])], sig.get("output"), stored
    elif "impl_trait" in value:
        yield from bound_callbacks(value["impl_trait"], bounds, stored, seen)
    elif isinstance(value.get("generic"), str):
        name = value["generic"]
        if name not in seen:
            yield from bound_callbacks(bounds.get(name, []), bounds, stored, seen | {name})
    elif "borrowed_ref" in value:
        ref = value["borrowed_ref"]
        yield from callbacks_in(ref["type"], bounds, stored and ref.get("lifetime") == "'static", seen)
    elif "dyn_trait" in value:
        # A trait object is 'static unless it says or borrows otherwise.
        stored = stored and value["dyn_trait"].get("lifetime") in (None, "'static")
        traits = [{"trait_bound": part} for part in value["dyn_trait"]["traits"]]
        yield from bound_callbacks([*traits, {"outlives": "'static"}], bounds, stored, seen)
    else:
        for part in value.values():
            yield from callbacks_in(part, bounds, stored, seen)


def bound_callbacks(found, bounds, stored, seen):
    """callbacks_in for the bounds of one impl Trait, type parameter or trait object."""
    outlives = any("outlives" in bound for bound in found)
    for bound in found:
        trait = (bound.get("trait_bound") or {}).get("trait")
        if not trait:
            continue
        if trait.get("path", "").split("::")[-1] in FN_TRAITS:
            args = (trait.get("args") or {}).get("parenthesized") or {}
            yield args.get("inputs", []), args.get("output"), stored and outlives
        else:  # as in Into<Box<dyn Fn()>>
            yield from callbacks_in(trait.get("args"), bounds, stored, seen)


def takes_callback(function, outer=()):
    """Whether the function takes a callback; `outer` is the generics of the impl or trait around it."""
    inputs, generics = function.get("sig", {}).get("inputs", []), function.get("generics", {})
    return any(
        "function_pointer" in node or isinstance(node.get("path"), str) and node["path"].split("::")[-1] in FN_TRAITS
        for node in nodes([inputs, generics])
    ) or any(True for _ in callbacks_in([t for _, t in inputs], bounds_of(*outer, generics)))


def callback_role(function, outer=()):
    """The role, of ROLES, of a function that takes a callback."""
    bounds = bounds_of(*outer, function.get("generics", {}))
    roles = {"unclassified"}
    for inputs, output, stored in callbacks_in([t for _, t in function.get("sig", {}).get("inputs", [])], bounds):
        if not stored:
            roles.add("non_event")
        elif any("borrowed_ref" in t for t in inputs) and any(
            "borrowed_ref" in node and node["borrowed_ref"].get("lifetime") != "'static" for node in nodes(output)
        ):
            roles.add("lens")
        elif output is None or output == {"tuple": []}:
            roles.add("event")
        # A handler that changes state says with its bool whether it took the event.
        elif output == {"primitive": "bool"} and inputs and (inputs[0].get("borrowed_ref") or {}).get("is_mutable"):
            roles.add("event")
        else:
            roles.add("provider")
    return min(roles, key=ROLES.index)


def declared(gen, generics):
    """The generics as the source declares them, such as "S, M: Clone + 'static"; "" if there are none."""

    def bound(part):
        if "outlives" in part:
            return part["outlives"]
        trait = part.get("trait_bound")
        if not trait:
            return next(iter(part))
        return ("?" if trait.get("modifier") == "maybe" else "") + trait["trait"]["path"]

    def with_bounds(name, bounds):
        return f"{name}: {' + '.join(map(bound, bounds))}" if bounds else name

    out = []
    for param in generics.get("params", []):
        kind = param["kind"]
        if "const" in kind:
            out.append(f"const {param['name']}")
        elif not kind.get("type", {}).get("is_synthetic"):
            out.append(with_bounds(param["name"], kind.get("type", {}).get("bounds", [])))
    for predicate in generics.get("where_predicates", []):
        where = predicate.get("bound_predicate")
        if where:
            out.append("where " + with_bounds(gen.spelled(where["type"]), where["bounds"]))
    return ", ".join(out)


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
    """((category, name, function or None, generics of its impl or trait) of each public member, whether the
    JSON holds all of them)."""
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
                out.append(("field", field["name"], None, {}))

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
        out.extend(("variant", variant["name"], None, {}) for variant in items(body["variants"]))
    elif kind == "trait":
        for item in items(body["items"]):
            function = item["inner"].get("function")
            if function is None:
                out.append(("trait_item", item["name"], None, {}))
            else:
                out.append(("trait_method", item["name"], function, body.get("generics", {})))

    for impl_item in items(body.get("impls", [])):
        impl = impl_item["inner"]["impl"]
        if impl.get("trait"):
            continue
        for item in items(impl["items"]):
            function = item["inner"].get("function")
            if function is None or item.get("visibility") != "public":
                continue
            category = "constructor" if is_constructor(function, ident) else "method"
            out.append((category, item["name"], function, impl.get("generics", {})))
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
        names = sorted(set().union(*(exports.get(path, ()) for path in paths)))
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
            if here["callback_candidate"]:
                here["callback_role"] = callback_role(body)
            continue
        found_members, complete = members(gen, doc, ident, kind)
        if complete:
            here["definition"] = "resolved"
        else:
            here["reason"] = "definition_incomplete"
        # Impls for different type arguments may give one name several signatures.
        signatures = {}
        type_generics = declared(gen, doc["index"][ident]["inner"][kind].get("generics", {}))
        for category, name, function, outer in found_members:
            member = record["members"].setdefault(
                (category, name),
                {"category": category, "name": name, "platforms": [], "callback_platforms": [], "signatures": {},
                 "blockers": {}},
            )
            if target not in member["platforms"]:
                member["platforms"].append(target)
            if function is None:
                continue
            signatures.setdefault((category, name), set()).add(fingerprint(doc, function))
            if not takes_callback(function, (outer,)):
                continue
            if target not in member["callback_platforms"]:
                member["callback_platforms"].append(target)
            roles = member.setdefault("callback_roles", {})
            roles[target] = min(callback_role(function, (outer,)), roles.get(target, "unclassified"), key=ROLES.index)
            blockers = member["blockers"].setdefault(target, {"generic_type": set(), "generic_impl": set()})
            blockers["generic_type"].add(type_generics)
            blockers["generic_impl"].add(declared(gen, outer))
        for member, found in signatures.items():
            record["members"][member]["signatures"][target] = sorted(found)


def count(records, target):
    """The counts of those of `records` that `target` has."""
    out = dict.fromkeys(
        ("items", "exported", "missing", "unresolved", "components", "methods", "constructors", "fields", "variants",
         "trait_items", "methods_with_adapter", "constructors_with_adapter", "functions_with_adapter", "callback_candidates",
         "callback_candidates_without_adapter"),
        0,
    )
    kinds, gaps, roles = {}, Counter(), Counter()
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
        adapted = target in record.get("adapter_platforms", ())
        out["functions_with_adapter"] += adapted
        if here.get("callback_candidate"):
            out["callback_candidates"] += 1
            if not adapted:
                out["callback_candidates_without_adapter"] += 1
                gaps[here["callback_gap"]["reason"]] += 1
                roles[here["callback_role"]] += 1
        for member in record["members"]:
            if target not in member["platforms"]:
                continue
            out[MEMBER_COUNTS[member["category"]]] += 1
            adapted = target in member.get("adapter_platforms", ())
            if adapted:
                out[MEMBER_COUNTS[member["category"]] + "_with_adapter"] += 1
            if target in member["callback_platforms"]:
                out["callback_candidates"] += 1
                if not adapted:
                    out["callback_candidates_without_adapter"] += 1
                    gaps[member["callback_gaps"][target]["reason"]] += 1
                    roles[member["callback_roles"][target]] += 1
    out["callback_gaps"] = dict(sorted(gaps.items()))
    out["callback_roles"] = dict(sorted(roles.items()))
    out["kinds"] = dict(sorted(kinds.items()))
    return out


def callback_gap(kind, key, name, target, exported, adapter_map, decisions):
    """Why `target` has no adapter for a callback candidate; `name` is None for a free function, and `exported`
    holds the Linux (kind, key)s."""
    decided = decisions.get(target, {})
    if name is None:
        if ("function", key) not in exported:
            return {"reason": "function_not_in_linux_exports"}
        if (key, name) not in decided:
            return {"reason": "free_function"}
    elif kind == "trait":
        return {"reason": "trait_method"}
    elif kind == "union":
        return {"reason": "union_method"}
    elif ("struct", key) not in exported and ("enum", key) not in exported:
        return {"reason": "type_not_in_linux_exports"}
    elif (key, name) not in decided:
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
    are Linux's alone. `decisions` is {target_os: what gen.callbacks decided on it}. A free function is
    (canonical key, None) in both `adapter_map` and `decisions`; its adapter is reported on the item itself.

    A free function's gap and role are platforms.<target_os>.callback_(gap|role); a member's are
    members[].callback_(gaps|roles).<target_os>. counts.<target_os>.(total|crates.<via>) tallies the unadapted
    ones under callback_gaps and callback_roles."""
    targets = sorted(scans, key=lambda target: (target != "linux", target))
    # Globs can give one path two items, each with its own exported name.
    exports = {}
    for via, path, _, _, choice in resolved:
        exports.setdefault((via, tuple(path)), set()).add(choice)
    exported = {(kind, key) for _, _, kind, key, _ in resolved}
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

        def adapt(entry, name, platforms):
            adapter = entry["adapter"] = adapter_map[key, name]
            on = ("linux",) if adapter_targets is None else adapter_targets.get(adapter, ())
            entry["adapter_platforms"] = [target for target in platforms if target in on]
            adapters.add((key, name))

        if kind == "function" and (key, None) in adapter_map:
            adapt(record, None, [target for target in targets if target in record["platforms"]])
        for (category, name), member in record["members"].items():
            blockers = member.pop("blockers")
            if category in ("method", "constructor") and kind in ("struct", "enum") and (key, name) in adapter_map:
                adapt(member, name, member["platforms"])
            gaps = {}
            for target in member["callback_platforms"]:
                if target in member.get("adapter_platforms", ()):
                    continue
                gap = gaps[target] = callback_gap(kind, key, name, target, exported, adapter_map, decisions)
                reason = gap["reason"]
                if reason in GENERIC_REASONS:
                    detail = " | ".join(sorted(blockers[target][reason] - {""}))
                    gap.update({"reason": GENERIC_REASONS[reason], **({"detail": detail} if detail else {})})
            if gaps:
                member["callback_gaps"] = gaps
        for target, here in record["platforms"].items():
            if here.get("callback_candidate") and target not in record.get("adapter_platforms", ()):
                here["callback_gap"] = callback_gap(kind, key, None, target, exported, adapter_map, decisions)
        record["members"] = [member for _, member in sorted(record["members"].items())]
        record["crates"] = sorted(record["crates"])
        record["aliases"] = sorted(record["aliases"])
        records.append(record)

    return {
        "schema_version": 3,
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
            "adapters": [
                [key, method, name]
                for (key, method), name in sorted(adapter_map.items(), key=lambda entry: (entry[0][0], entry[0][1] or ""))
                if (key, method) not in adapters
            ],
            "components": [[key, name] for key, name in sorted(kit_map.items()) if key not in components],
        },
        "items": records,
    }


def handwritten_route(key):
    """The wrapper HANDWRITTEN names for `key`, checked against the sources; None if it names none."""
    if key not in HANDWRITTEN:
        return None
    module, function, symbol = HANDWRITTEN[key]
    owner, method = key.split("::")[-2:]
    source = (API / "native" / "src" / f"{module}.rs").read_text()
    found = re.search(rf"^(?:pub(?:\(crate\))? )?fn {function}\b.*?^}}", source, re.M | re.S)
    jac = (API / "impl" / f"{module}.impl.jac").read_text()
    if not (
        found
        and re.search(rf"\b{owner}\b", found[0])
        and re.search(rf"\.{method}\b", found[0])
        and re.search(rf"\b{symbol}\b", jac)
    ):
        raise ValueError(f"stale handwritten route for {key}: {module}.{function} / {symbol}")
    return {"rust_function": function, "jac_module": f"rune_api.{module}", "jac_symbol": symbol}


def callback_candidates(report, target):
    """(canonical key, generated adapter or None, gap or None) of each of `target`'s callback candidates."""
    for record in report["items"]:
        here = record["platforms"].get(target)
        if here is None:
            continue
        adapted = target in record.get("adapter_platforms", ())
        if here.get("callback_candidate"):
            yield record["key"], record["adapter"] if adapted else None, here.get("callback_gap")
        for member in record["members"]:
            if target in member["callback_platforms"]:
                adapted = target in member.get("adapter_platforms", ())
                yield (
                    f"{record['key']}::{member['name']}",
                    member["adapter"] if adapted else None,
                    member.get("callback_gaps", {}).get(target),
                )


def classify_access(report, target, evidence):
    """Sets report["access"][target] = {"totals": {status: count}, "candidates": {key: entry},
    "unmatched_evidence": [key]}, with every status of ACCESS in the totals.

    `report` is inventory's. `evidence` is {canonical key: {"status": "direct" or "failed", "diagnostic"}} of
    Jac probes on `target`, a key being "owner::method" or a free function's path. An entry has "status" and,
    where they apply, "adapter" (generated Rust), "route" (handwritten), "gap" and "evidence". The first
    status that holds is: direct evidence; a generated adapter; a handwritten route; unsupported, for a gap
    neojac cannot bind; unverified. A failed probe alone proves nothing: it is kept on the entry."""
    for key, probe in evidence.items():
        if probe["status"] not in ("direct", "failed"):
            raise ValueError(f"evidence for {key} has status {probe['status']!r}, not direct or failed")
    candidates = {}
    for key, adapter, gap in callback_candidates(report, target):
        entry = {}
        route = handwritten_route(key)
        probe = evidence.get(key)
        if adapter:
            entry["adapter"] = adapter
        if route:
            entry["route"] = route
        if gap:
            entry["gap"] = gap
        if probe:
            entry["evidence"] = probe
        if probe and probe["status"] == "direct":
            entry["status"] = "direct"
        elif adapter:
            entry["status"] = "generated_adapter"
        elif route:
            entry["status"] = "handwritten_adapter"
        elif probe and re.search(r"E5138.*(?:other\((?:for<[^>]+> )?fn\(|ref\(slice\(tuple\()|E5090.*does not support the Rust type",
                                 probe.get("diagnostic", "")):
            entry["status"] = "unsupported"
        else:
            entry["status"] = "unverified"
        candidates[key] = entry
    totals = Counter(entry["status"] for entry in candidates.values())
    report.setdefault("access", {})[target] = {
        "totals": {status: totals[status] for status in ACCESS},
        "candidates": candidates,
        "unmatched_evidence": sorted(evidence.keys() - candidates.keys()),
    }
