"""Build the standalone Jac app and overlay services example on Linux."""
import argparse
import ast
from collections import Counter, defaultdict
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from stage_rune_api import populate
from verify_gallery import check_stage, source_hashes
from verify_window_config import (
    MANIFEST, REPO, PACKAGE, ROOT, INVENTORY, PROFILE, REV, TARGET, digest,
    expected_closure, manifest_digest,
)

APP = Path("examples/rune_services")
ADAPTER = ROOT / "window_services.rs"
EXTENSIONS = [ROOT / "window_config.rs", ADAPTER]
TRACE = ["app requests passed", "overlay settings passed", "overlay requests passed"]
# Opaque wrappers and explicit changes of receiver in the straight-line Jac program.
TYPES = {
    "NativeAppHandle": "AppHandle", "NativeOverlayHandle": "OverlayHandle",
    "NativeOverlay": "ConfiguredOverlay", "NativeWindow": "App",
}
RESULT = {
    "app_handle": "NativeAppHandle", "add_overlay": "NativeOverlayHandle",
    "boxed": "AnyWindowSpec", "surface_stats": "SurfaceStats", "key_policy": "KeyPolicy",
}


def calls(source):
    methods = defaultdict(set)
    owners = dict(zip(TYPES, TYPES))
    checks = 0

    def owner(node):
        if isinstance(node, ast.Name):
            return owners[node.id]
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
            return RESULT.get(node.func.attr, owner(node.func.value))
        raise ValueError(f"unknown receiver {ast.unparse(node)}")

    body = source.split("with entry {", 1)[1].strip().removesuffix("}")
    for line in body.split(";"):
        if not line.strip():
            continue
        stmt, = ast.parse(line.strip()).body
        if not isinstance(stmt, (ast.Assign, ast.Expr)):
            raise ValueError("unexpected control flow")
        for node in ast.walk(stmt):
            if (isinstance(node, (ast.IfExp, ast.BoolOp, ast.comprehension, ast.Lambda, ast.NamedExpr))
                    or isinstance(node, ast.Compare) and len(node.ops) > 1):
                raise ValueError("conditional or deferred call")
            if not isinstance(node, ast.Call):
                continue
            if isinstance(node.func, ast.Name):
                checks += node.func.id == "check"
            elif node.func.attr not in ("is_none", "is_some"):
                methods[owner(node.func.value)].add(node.func.attr)
        if isinstance(stmt, ast.Assign):
            owners[stmt.targets[0].id] = owner(stmt.value)
    return {key: sorted(methods[key]) for key in TYPES}, checks


def coverage(docs):
    inventory = json.loads(subprocess.check_output([
        sys.executable, INVENTORY, "--revision", REV, "--target", TARGET, "--profile", PROFILE,
        docs / "rune.json", docs / "rune_kit.json"], timeout=120))
    counts = Counter(item["path"] for item in inventory["callables"])
    methods, checks = calls((REPO / APP / "main.jac").read_text())
    source = ADAPTER.read_text()
    targets = defaultdict(set)
    for wrapper, family in TYPES.items():
        block = source.split(f"impl {wrapper} {{", 1)[1].split("\n}", 1)[0]
        for name, body in re.findall(r"^    pub fn (\w+)\([^\n]*?\{\n(.*?)^    }", block, re.M | re.S):
            if name in methods[wrapper]:
                targets[family].update(re.findall(r"self\.0\s*\.(?:app\.)?(\w+)\(", body))
    for family, members in targets.items():
        for member in members:
            if counts[f"rune::{family}::{member}"] != 1:
                raise ValueError(f"unknown or ambiguous {family}::{member}")
    if set(targets) != set(TYPES.values()):
        raise ValueError("missing adapter family")
    return {"adapter_calls": methods, "state_assertions": checks,
            "adapter_targets": {"rune::" + key: sorted(items) for key, items in targets.items()}}


def stage_services(source, docs, cache, stage):
    report = populate(source, docs, REPO / APP, cache, stage)
    with (stage / PACKAGE / "native/src/lib.rs").open("ab") as host:
        for path in EXTENSIONS:
            host.write(b"\n" + path.read_bytes())
    for name in ("package", "consumer", "stage"):
        del report[name]
    if report["closure"] != expected_closure() or manifest_digest(cache, stage / MANIFEST) != manifest_digest():
        raise ValueError("unexpected staged dependencies")
    report.update(staged_sha256=source_hashes(stage), coverage=coverage(docs),
                  normalized_manifest_sha256=manifest_digest())
    tools = [Path(__file__).resolve(), *EXTENSIONS, INVENTORY, ROOT / "verify_components.py",
             ROOT / "verify_gallery.py", ROOT / "verify_window_config.py"]
    tools.extend(ROOT / name for name in report["tools_sha256"])
    tools.extend(REPO / name for name in report["staged_sha256"])
    report["sha256"] = {str(path.relative_to(REPO)): digest(path) for path in tools}
    return report


def execute(stage, report, binary):
    check_stage(stage, report["staged_sha256"])
    subprocess.run(["neojac", "build", "--release", "services", "-o", binary],
                   cwd=stage / APP, stdout=sys.stderr, timeout=1800, check=True)
    check_stage(stage, report["staged_sha256"])
    run = subprocess.run([binary], cwd=binary.parent, timeout=60, capture_output=True, text=True)
    if run.returncode or run.stderr or run.stdout.splitlines() != TRACE:
        raise RuntimeError((run.returncode, run.stdout, run.stderr))
    del report["staged_sha256"][str(MANIFEST)]
    report.update(binary_sha256=digest(binary), stdout=TRACE,
                  scope="Pre-launch service adapters. No native effects or direct method credit.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--stage-only", type=Path)
    args = parser.parse_args()
    if args.stage_only and args.binary_out:
        parser.error("--binary-out requires a release build")
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="services-") as tmp:
        stage = args.stage_only.resolve() if args.stage_only else Path(tmp) / "stage"
        stage.mkdir(parents=True, exist_ok=False)
        report = stage_services(args.rune_source.resolve(), args.rustdoc.resolve(), cache, stage)
        if args.stage_only:
            print(f"Prepared {stage}")
        else:
            report["compiler"] = subprocess.check_output(["neojac", "--version"], text=True).strip()
            binary = Path(tmp) / "services"
            execute(stage, report, binary)
            if args.binary_out:
                shutil.copy2(binary, args.binary_out)
            print(json.dumps(report, indent=2, sort_keys=True))
