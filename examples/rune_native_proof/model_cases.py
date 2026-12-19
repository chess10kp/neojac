"""Audit the direct Jac calls in the Rune Kit model release fixture."""
import ast
from collections import Counter, defaultdict
import json
from pathlib import Path
import subprocess
import sys
import textwrap

from kit_cases import API, INVENTORY, PROFILE, REV, ROOT, digest

MATRIX = ROOT / "model_matrix.jac"
FACTORIES = {"model_tree": "TreeModel", "model_combo": "ComboboxState",
             "model_recorder": "ShortcutRecorderState", "model_diff": "DiffState"}
# A call may supply the receiver of another recorded method only if it
# produces the same Kit owner. In particular Option projections, El builders
# and all free functions are outside the count.
FLUENT = {
    "TreeModel": {"multi_select"},
    "TreeStyle": {"from_kit", "hover", "gap", "radius", "fade_long_labels",
                  "chevron_only_folders", "chevron_colors", "chevron_nudge", "guides_on_hover"},
    "TreeItem": {"new", "highlight", "label_color", "icon_color", "changes", "dot", "badge", "trailing"},
    "FileTree": {"new", "key", "compact_folders", "dirs_first"},
    "TableColumn": {"new", "width"},
    "RuneKitCell": {"text", "mono", "muted", "color"},
    "TableState": {"new"},
    "DiffState": {"new"},
    "FileDiff": {"from_texts", "from_texts_with"},
    "DiffOptions": {"new", "context"},
}


def analyze(source, names, factories=None, fluent=None):
    """Infer receivers from known concrete factory results and fluent return types."""
    factories = FACTORIES if factories is None else factories
    fluent = FLUENT if fluent is None else fluent
    _, body = source.split("\nwith entry {\n")
    if not body.endswith("}\n"):
        raise ValueError("unexpected entry block")
    owners = {name: name for name in names}
    methods = defaultdict(set)
    checks = layouts = 0

    def owner(node):
        if isinstance(node, ast.Name):
            if node.id in owners:
                return owners[node.id]
            raise ValueError(f"unknown owner {node.id}")
        if isinstance(node, ast.Call):
            if isinstance(node.func, ast.Name):
                if node.func.id not in factories:
                    raise ValueError("unapproved factory")
                return factories[node.func.id]
            name = owner(node.func.value)
            if node.func.attr in fluent.get(name, set()):
                return name
        raise ValueError("unexpected receiver")

    # Parse complete statements so wrapped calls and semicolons in strings
    # keep the same meaning after neojac fmt.
    code = textwrap.dedent(body[:-2])
    lines = code.splitlines()
    for stmt in ast.parse(code).body:
        if not isinstance(stmt, (ast.Expr, ast.Assign)) or not isinstance(stmt.value, ast.Call):
            raise ValueError("unexpected control flow or non-call statement")
        if not lines[stmt.end_lineno - 1].rstrip().endswith(";"):
            raise ValueError("missing statement terminator")
        if isinstance(stmt, ast.Assign):
            target, = stmt.targets
            if target.id in owners:
                raise ValueError("shadowed owner")
            owners[target.id] = owner(stmt.value)
        for node in ast.walk(stmt):
            if isinstance(node, (ast.BoolOp, ast.IfExp, ast.comprehension, ast.Lambda, ast.NamedExpr)):
                raise ValueError("conditional or deferred call")
            if isinstance(node, ast.Compare) and len(node.ops) > 1:
                raise ValueError("chained comparison")
            if not isinstance(node, ast.Call):
                continue
            if isinstance(node.func, ast.Name):
                if node.func.id == "check":
                    checks += 1
                    arg = node.args[0]
                    if isinstance(arg, ast.Call) and isinstance(arg.func, ast.Name) and arg.func.id == "finite":
                        layouts += 1
            elif node.func.attr not in {"is_some", "is_none", "unwrap"}:
                methods[names[owner(node.func.value)]].add(node.func.attr)
    return {k: sorted(v) for k, v in sorted(methods.items())}, layouts, checks - layouts


def coverage(directory, matrix=MATRIX, factories=None, fluent=None):
    inv = json.loads(INVENTORY.read_text())
    paths = [directory / f"{name}.json" for name in ("rune", "rune_kit")]
    if {p.stem: digest(p) for p in paths} != inv["rustdoc_sha256"]:
        raise ValueError("metadata differs from generated exports")
    report = json.loads(subprocess.check_output([
        sys.executable, API, "--revision", REV, "--target", inv["target"],
        "--profile", PROFILE, *paths]))
    concrete = set((FACTORIES if factories is None else factories).values())
    names = {r["name"]: r["path"] for r in inv["types"]
             if r["status"] in {"existing", "probe"} or r.get("name") in concrete}
    methods, layouts, checks = analyze(matrix.read_text(), names, factories, fluent)
    counts = Counter(call["path"] for call in report["callables"])
    for family, members in methods.items():
        for name in members:
            if counts[f"{family}::{name}"] != 1:
                raise ValueError(f"unknown or ambiguous {family}::{name}")
    return {
        "profile": PROFILE, "target": inv["target"],
        "metadata": {p.name: digest(p) for p in paths},
        "local_callables": len(report["callables"]), "public_uses": len(report["public_uses"]),
        "layouts": layouts, "state_assertions": checks,
        "families": {k: {"total": report["callable_counts"][k], "direct": v}
                     for k, v in methods.items()},
    }


if __name__ == "__main__":
    result = coverage(Path(sys.argv[1]))
    print(result["layouts"], "layouts,", result["state_assertions"], "assertions,",
          sum(len(f["direct"]) for f in result["families"].values()), "candidate calls")
