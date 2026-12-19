"""Generate Jac calls for Rune callables whose arguments are all scalars or strings."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import subprocess
import sys

from builder_cases import format_matrix
from model_cases import ROOT, coverage as matrix_coverage, INVENTORY, API, PROFILE, REV

MATRIX = ROOT / "scalar_matrix.jac"
EXCLUDED = ROOT / "scalar_excluded.json"
FACTORIES = {"el": "El"}
TRACE = ["Scalar calls passed"]
PREFERRED = ("new", "default", "neutral", "empty", "horizontal")
INTS = re.compile(r"[iu](8|16|32|64|size)")
# Owners whose constructor needs a view pass or an unavailable resource.
SKIP_OWNERS = {"Runtime", "App", "Tx", "Cx", "Playground", "Story", "Gpu", "Renderer"}
# Host or system resources: keyring, process arguments, tray and dialogs.
SKIP_OWNERS |= {"Credentials", "Args", "Tray", "FileDialogs", "Instance", "Offscreen"}


def rustdoc_paths(directory):
    return [directory / f"{name}.json" for name in ("rune", "rune_kit")]


def type_name(node):
    path = node.get("resolved_path") if node else None
    return path["path"].split("::")[-1] if path else None


def scalar_argument(name, node, generics):
    """Return a Jac literal for one parameter or None if it is not a scalar."""
    if "primitive" in node:
        kind = node["primitive"]
        if kind == "bool":
            return "True"
        if kind in ("f32", "f64"):
            return "0.0" if name == "min" else "1.0"
        if INTS.fullmatch(kind):
            return "1"
        return '"a"' if kind == "str" else None
    if "borrowed_ref" in node:
        inner = node["borrowed_ref"]["type"]
        return '"a"' if inner.get("primitive") == "str" and not node["borrowed_ref"]["is_mutable"] else None
    if type_name(node) == "String":
        return '"a"'
    if "generic" in node and node["generic"] in generics:
        return '"a"'
    if "impl_trait" in node and any(
            b.get("trait_bound", {}).get("trait", {}).get("path", "").endswith(("Into", "AsRef"))
            for b in node["impl_trait"]):
        return '"a"'
    return None


def generic_strings(function):
    """Names of type parameters bounded by Into<String> or AsRef<str>."""
    names = set()
    for param in function["generics"]["params"]:
        bounds = param["kind"].get("type", {}).get("bounds", [])
        if any(b.get("trait_bound", {}).get("trait", {}).get("path", "").endswith(("Into", "AsRef"))
               for b in bounds):
            names.add(param["name"])
    return names


def safe_output(node, owner, importable):
    if node is None or node == {"tuple": []} or "primitive" in node:
        return True
    if node == {"generic": "Self"}:
        return True
    if "borrowed_ref" in node:
        inner = node["borrowed_ref"]["type"]
        return inner == {"generic": "Self"} or inner.get("primitive") == "str"
    name = type_name(node)
    if name is None:
        return False
    args = (node["resolved_path"].get("args") or {}).get("angle_bracketed", {}).get("args", [])
    if name == "String":
        return True
    if name == "Option":
        return all("type" in a and safe_output(a["type"], owner, importable) for a in args)
    return name in importable and not args


def methods_by_owner(directory):
    table = defaultdict(dict)
    for path in rustdoc_paths(directory):
        doc = json.loads(path.read_text())
        index = doc["index"]
        for item in index.values():
            inner = item["inner"]
            block = inner.get("impl")
            if not block or block["trait"] is not None:
                continue
            owner = type_name(block["for"])
            if not owner or block["generics"]["params"]:
                continue
            for item_id in block["items"]:
                fn = index[str(item_id)]
                function = fn["inner"].get("function")
                if function is None or fn["visibility"] != "public" or fn.get("deprecation"):
                    continue
                if function["header"]["is_unsafe"] or function["header"]["is_async"]:
                    continue
                sig = function["sig"]
                inputs = sig["inputs"]
                receiver = None
                if inputs and inputs[0][0] == "self":
                    node = inputs[0][1]
                    receiver = ("&mut" if node["borrowed_ref"]["is_mutable"] else "&") \
                        if "borrowed_ref" in node else "value"
                    inputs = inputs[1:]
                generics = generic_strings(function)
                args = [scalar_argument(n, t, generics) for n, t in inputs]
                if None in args or function["generics"]["where_predicates"]:
                    continue
                table[owner][fn["name"]] = {
                    "receiver": receiver, "args": args, "output": sig["output"]}
    return table


def excluded():
    """Callables the compiler rejects, with its reason. Keyed by family path."""
    return json.loads(EXCLUDED.read_text()) if EXCLUDED.is_file() else {}


def array_field_owners(directory):
    """Types with a public array field, which the importer cannot bind."""
    found = set()
    for path in rustdoc_paths(directory):
        index = json.loads(path.read_text())["index"]
        for item in index.values():
            kind = item["inner"].get("struct", {}).get("kind")
            if not isinstance(kind, dict):
                continue
            ids = kind.get("plain", {}).get("fields", []) + [i for i in kind.get("tuple", []) if i]
            if any("array" in (index[str(i)]["inner"].get("struct_field") or {}) for i in ids):
                found.add(item["name"])
    return found


def recorded(directory):
    """Methods other release fixtures already call, keyed by family path."""
    seen = set()
    for path in ROOT.glob("*-evidence.json"):
        if path.name == "scalar-evidence.json":
            continue
        coverage = json.loads(path.read_text()).get("coverage")
        for family, data in (coverage or {}).get("families", {}).items():
            seen.update(f"{family}::{name}" for name in data["direct"])
    return seen


def plan(directory):
    inventory = json.loads(INVENTORY.read_text())
    paths = rustdoc_paths(directory)
    report = json.loads(subprocess.check_output([
        sys.executable, API, "--revision", REV, "--target", inventory["target"],
        "--profile", PROFILE, *paths]))
    importable = {r["name"]: r["path"] for r in inventory["types"]
                  if r["status"] in {"existing", "probe"}}
    known = {c["path"] for c in report["callables"]}
    table = methods_by_owner(directory)
    done = recorded(directory)
    unbindable = array_field_owners(directory)
    rejected = excluded()
    lines, fluent, calls, used = [], defaultdict(set), defaultdict(set), set()
    for owner in sorted(table):
        if owner not in importable or owner in SKIP_OWNERS or owner in unbindable:
            continue
        family = importable[owner]
        members = table[owner]
        statics = [n for n in sorted(members) if members[n]["receiver"] is None
                   and (members[n]["output"] == {"generic": "Self"}
                        or type_name(members[n]["output"]) == owner)]
        ctor = next((n for n in PREFERRED if n in statics), statics[0] if statics else None)
        if owner == "El":
            ctor = "el"
        for name in sorted(members):
            full = f"{family}::{name}"
            info = members[name]
            if full not in known or full in done or full in rejected:
                continue
            if not safe_output(info["output"], owner, importable):
                continue
            args = ", ".join(info["args"])
            if info["receiver"] is None:
                lines.append(f"    {owner}.{name}({args});")
                calls[family].add(name)
                continue
            if ctor is None or ctor == name or f"{family}::{ctor}" in rejected:
                continue
            if owner == "El":
                call = "el()"
            else:
                call = f"{owner}.{ctor}({', '.join(members[ctor]['args'])})"
            fluent[owner].add(ctor)
            if owner == "El":
                fluent[owner].add("el")
            if info["receiver"] == "&mut":
                lines.append(f"    v{len(lines)} = {call};")
                lines.append(f"    v{len(lines) - 1}.{name}({args});")
            else:
                lines.append(f"    {call}.{name}({args});")
            if info["output"] == {"generic": "Self"} and info["receiver"] == "value":
                fluent[owner].add(name)
            calls[family].update({name, ctor} if owner != "El" else {name})
    used = {o for o in table if importable.get(o) in calls}
    return lines, {k: v for k, v in fluent.items()}, calls, used


def generate(directory):
    lines, fluent, calls, used = plan(directory)
    owners = sorted(used)
    head = ['"""Generated by scalar_cases.py from the pinned Rune rustdoc JSON."""', "",
            "import from desktop {", "    el,", *[f"    {o}," for o in owners if o != "El"], "    El,", "}",
            "", "with entry {"]
    # Statements stay in generated order so each receiver is rebuilt for its call.
    code = format_matrix("\n".join([*head, *lines, '    print("Scalar calls passed");', "}", ""]))
    return code, fluent, calls


def coverage(directory):
    _, fluent, _ = generate(directory)
    return matrix_coverage(directory, MATRIX, FACTORIES, fluent)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rustdoc", type=Path)
    args = parser.parse_args()
    print(generate(args.rustdoc)[0], end="")
