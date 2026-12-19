"""Count direct calls through native function re-exports."""
import ast
from collections import defaultdict
import json
import re
import subprocess
import sys
import textwrap

from model_cases import API, INVENTORY, PROFILE, REV, ROOT, coverage as matrix_coverage

MATRIX = ROOT / "functions_matrix.jac"
ADAPTER = ROOT / "functions_adapter.rs"
FACTORIES = {
    name: "El" for name in ("native_col", "native_row", "native_el", "native_spacer", "native_text")
}
FLUENT = {"El": {"child"}}


def direct_functions(source, adapter):
    imports, body = source.split("\nwith entry {\n")
    imports = re.search(r"^import from desktop \{([^{}]+)\}", imports, re.M)[1]
    declared = set(re.findall(r"\bnative_\w+\b", imports))
    pairs = re.findall(r"^pub use ((?:rune|rune_kit)(?:::\w+)+) as (native_\w+);$", adapter, re.M)
    aliases = {alias: path for path, alias in pairs}
    calls = {
        node.func.id for node in ast.walk(ast.parse(textwrap.dedent(body[:-2])))
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Name)
        and node.func.id.startswith("native_")
    }
    if len(aliases) != len(pairs) or calls != aliases.keys() or calls != declared:
        raise ValueError("function calls must match the native re-exports and imports")
    return set(aliases.values())


def coverage(directory):
    # The matrix audit rejects branches, shadowed values and deferred calls.
    result = matrix_coverage(directory, MATRIX, FACTORIES, FLUENT)
    paths = direct_functions(MATRIX.read_text(), ADAPTER.read_text())
    target = json.loads(INVENTORY.read_text())["target"]
    metadata = json.loads(subprocess.check_output([
        sys.executable, API, "--revision", REV, "--target", target, "--profile", PROFILE,
        directory / "rune.json", directory / "rune_kit.json",
    ]))
    families = defaultdict(list)
    seen = set()
    for call in metadata["callables"]:
        matched = paths.intersection([call["path"], *call["aliases"]])
        if not matched or call["kind"] != "function":
            continue
        if len(matched) != 1 or seen.intersection(matched):
            raise ValueError("ambiguous native function re-export")
        seen.update(matched)
        families[call["family"]].append(call["path"].rsplit("::", 1)[1])
    if seen != paths:
        raise ValueError("a re-export lacks a canonical function in the pinned API")
    for family, members in families.items():
        result["families"][family] = {
            "total": metadata["callable_counts"][family],
            "direct": sorted(members),
        }
    return result
