"""Verify Jac window configuration in an isolated expanded Rune API package."""
import argparse
import ast
from collections import Counter, defaultdict
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from prepare_view_engine import ROOT, REV
from stage_rune_api import populate
from verify_components import PROFILE
from verify_gallery import check_stage, source_hashes
from verify_package import REPO, PACKAGE, TARGET, digest, manifest

TOOLS = ("stage_rune_api.py", "verify_package.py", "verify_exports.py", "generate_exports.py",
         "prepare_view_engine.py", "rune-view-outcomes.patch", "generated_exports/exports.rs",
         "generated_exports/inventory.json", "verify_window_config.py", "window_config.rs",
         "verify_components.py", "verify_gallery.py")
MANIFEST = PACKAGE / "native/Cargo.toml"
WINDOWS = Path("examples/rune_windows")
ADAPTER = ROOT / "window_config.rs"
INVENTORY = REPO / "plans/rune-ui-inventory.py"
TRACE = ["window chrome passed", "window options passed", "window handles passed"]
# This fixture uses value-preserving builders, with these explicit exceptions.
FACTORIES = {
    "window_chrome": "Chrome", "window_effects": "PrewarmEffects",
    "virtual_display": "Display", "default_window_options": "WindowOptions",
    "default_mac_options": "MacWindowOptions", "default_windows_options": "WindowsWindowOptions",
}
RETURNS = {
    ("NativeWindow", "add_child"): "WindowHandle", ("NativeWindow", "boxed"): "AnyWindowSpec",
    ("WindowHandle", "surface_stats"): "SurfaceStats",
    ("WindowOptions", "launcher_panel"): "ConfiguredWindowOptions",
    ("WindowOptions", "windows"): "ConfiguredWindowOptions",
    ("WindowOptions", "macos"): "ConfiguredWindowOptions",
}


def calls(source):
    """Read the entry block's straight-line subset, including nested calls."""
    body = source.split("with entry {", 1)[1].strip().removesuffix("}")
    names = {}
    methods = defaultdict(set)
    checks = 0

    def owner(expr):
        if isinstance(expr, ast.Name):
            return names.get(expr.id, expr.id)
        if isinstance(expr, ast.Attribute):  # enum variant
            return owner(expr.value)
        if isinstance(expr, ast.Call):
            if isinstance(expr.func, ast.Name):
                return FACTORIES[expr.func.id]
            family = owner(expr.func.value)
            return RETURNS.get((family, expr.func.attr), family)
        raise ValueError(f"unrecognized receiver {ast.unparse(expr)}")

    for line in body.split(";"):
        if not line.strip():
            continue
        stmt, = ast.parse(line.strip()).body
        if not isinstance(stmt, (ast.Assign, ast.Expr)):
            raise ValueError("expected an assignment or call")
        for node in ast.walk(stmt):
            if isinstance(node, (ast.IfExp, ast.BoolOp, ast.comprehension, ast.Lambda)):
                raise ValueError("conditional execution in window fixture")
            if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
                methods[owner(node.func.value)].add(node.func.attr)
        if isinstance(stmt, ast.Assign):
            names[stmt.targets[0].id] = owner(stmt.value)
        elif isinstance(stmt.value, ast.Call) and isinstance(stmt.value.func, ast.Name):
            if stmt.value.func.id == "check":
                checks += 1
    return methods, checks


def forwarded(source, used):
    """Recognize the concrete WindowSpec wrappers independently of direct calls."""
    bodies = dict(re.findall(r"^    pub fn (\w+)\([^\n]*?\{\n(.*?)^    }", source, re.M | re.S))
    if not used <= bodies.keys():
        raise ValueError(f"missing NativeWindow method {sorted(used - bodies.keys())}")
    targets = set()
    for name in used:
        body = bodies[name].strip()
        if name == "new":
            if "Self(rune::WindowSpec::new(key, app).state(state))" not in body:
                raise ValueError("review changed WindowSpec constructor")
            targets.update({"new", "state"})
        elif re.fullmatch(r"(?:Self\()?self\.0\." + name + r"\(\w*\)\)?", body):
            targets.add(name)
    return sorted(targets)


def coverage(rustdoc):
    docs = [rustdoc / "rune.json", rustdoc / "rune_kit.json"]
    inventory = json.loads(subprocess.check_output([
        sys.executable, INVENTORY, "--revision", REV, "--target", TARGET, "--profile", PROFILE,
        *docs], timeout=120))
    counts = Counter(item["path"] for item in inventory["callables"])
    methods, checks = calls((REPO / WINDOWS / "main.jac").read_text())
    adapter = methods.pop("NativeWindow")
    targets = forwarded(ADAPTER.read_text(), adapter)
    for target in targets:
        if counts[f"rune::WindowSpec::{target}"] != 1:
            raise ValueError(f"unknown WindowSpec target {target}")
    families = {}
    for family, members in methods.items():
        path = f"rune::{family}"
        for name in members:
            if counts[f"{path}::{name}"] != 1:
                raise ValueError(f"unknown or ambiguous {path}::{name}")
        families[path] = {"direct": sorted(members), "total": inventory["callable_counts"][path]}
    return {"profile": PROFILE, "target": TARGET, "state_assertions": checks,
            "metadata": {p.name: digest(p) for p in docs}, "families": families,
            "adapter_calls": {"NativeWindow": sorted(adapter)},
            "adapter_targets": {"rune::WindowSpec": targets},
            "local_callables": len(inventory["callables"]), "public_uses": len(inventory["public_uses"])}


def manifest_digest(cache=None, path=None):
    """Fingerprint staged Cargo settings independently of the VM's cache location."""
    engine = f"{REV}-{digest(ROOT / 'rune-view-outcomes.patch')[:16]}"
    cargo = manifest(path or REPO / MANIFEST)
    if path is None:
        cargo["features"]["default"].append("view-outcomes")
        cargo["build-dependencies"]["blake3"] = {"version": "1", "features": ["pure"]}
    for name in ("rune", "rune-kit"):
        dep = cargo["dependencies"][name]
        relative = Path(engine) / "crates" / name
        if path is None:
            del dep["git"], dep["rev"]
        elif dep.get("path") != str(cache / relative):
            raise ValueError(f"unexpected staged {name} path")
        dep["path"] = str(relative)
    return hashlib.sha256(json.dumps(cargo, sort_keys=True).encode()).hexdigest()


def stage_windows(source, rustdoc, cache, stage):
    report = populate(source, rustdoc, REPO / WINDOWS, cache, stage)
    with (stage / PACKAGE / "native/src/lib.rs").open("ab") as host:
        host.write(b"\n" + ADAPTER.read_bytes())
    for name in ("package", "consumer", "stage"):
        del report[name]
    report["staged_sha256"] = source_hashes(stage)
    if report["closure"] != expected_closure():
        raise ValueError("unexpected staged Cargo profile")
    report["normalized_manifest_sha256"] = manifest_digest(cache, stage / MANIFEST)
    if report["normalized_manifest_sha256"] != manifest_digest():
        raise ValueError("unexpected staged Cargo manifest")
    report["coverage"] = coverage(rustdoc)
    report["tools_sha256"] = {name: digest(ROOT / name) for name in TOOLS}
    files = [INVENTORY, *(ROOT / name for name in report["tools_sha256"]),
             *(REPO / name for name in report["staged_sha256"])]
    report["sha256"] = {str(p.relative_to(REPO)): digest(p) for p in files}
    return report


def execute(stage, report, binary):
    check_stage(stage, report["staged_sha256"])
    subprocess.run(["neojac", "build", "--release", "windows", "-o", binary],
                   cwd=stage / WINDOWS, stdout=sys.stderr, timeout=1800, check=True)
    check_stage(stage, report["staged_sha256"])
    result = subprocess.run([binary], cwd=binary.parent, timeout=60, capture_output=True,
                            text=True, check=True)
    if result.stdout.splitlines() != TRACE or result.stderr:
        raise RuntimeError(f"unexpected windows output {result.stdout!r} {result.stderr!r}")
    report.update(binary_sha256=digest(binary), stdout=result.stdout.splitlines(),
                  scope="Pre-launch options, owned application trees and unbound window handles. "
                        "No native windows created or platform effects observed.")


# Cargo metadata on the pinned Linux target resolves the 13 patched Rune
# crates by path and adds the build-time blake3 dependency.
STAGED_LOCK = "4fe3cd7dae164cd2d1df69c7877d6e8f0d3b446657b84a6e4415804e5e87f905"


def expected_closure():
    native = REPO / PACKAGE / "native"
    cargo = manifest(native / "Cargo.toml")
    locked = manifest(native / "Cargo.lock")["package"]
    deps = cargo["dependencies"]
    features = {
        "rune": deps["rune"].get("features", []), "rune-kit": deps["rune-kit"].get("features", []),
        "rune-motion": ["default"], "rune-spell": ["hunspell"], "rune-taffy": ["default"],
        "rune-text": ["embedded-fonts"], "rune-tiny-skia-path": ["default", "std"],
    }
    source = f"git+{deps['rune']['git']}?rev={REV}#{REV}"
    rune, vendor = {}, {}
    for package in locked:
        if package.get("source") != source:
            continue
        name, version = package["name"], package["version"]
        if name in cargo["patch"]["crates-io"]:
            vendor[name] = version
        elif name == "rune" or name.startswith("rune-"):
            rune[name] = {"version": version, "features": features.get(name, [])}
    return {"target": TARGET, "reachable_packages": 227, "staged_lock_sha256": STAGED_LOCK,
            "native_features": sorted(["default", "view-outcomes", *cargo["features"]["default"]]),
            "rune_crates": rune, "vendor_crates": vendor}


def validate_record(record, docs, compiler):
    """Validate a saved release against the current package, consumer and rustdoc."""
    if (record.get("compiler") != compiler or record.get("revision") != REV
            or record.get("stdout") != TRACE
            or not re.fullmatch(r"[a-f0-9]{64}", str(record.get("binary_sha256")))):
        raise ValueError("unverified window configuration release")
    if record.get("tools_sha256") != {name: digest(ROOT / name) for name in TOOLS}:
        raise ValueError("window configuration tools changed")
    original = {str(folder / name): value for folder in (WINDOWS, PACKAGE)
                for name, value in source_hashes(REPO / folder).items()}
    inputs = [INVENTORY, *(ROOT / name for name in TOOLS)]
    hashes = {str(p.relative_to(REPO)): digest(p) for p in inputs}
    if record.get("sha256") != hashes | original:
        raise ValueError("window configuration sources changed")
    staged = record.get("staged_sha256", {})
    native = PACKAGE / "native"
    host = native / "src/lib.rs"
    content = ((REPO / host).read_bytes() + (ROOT / "generated_exports/exports.rs").read_bytes()
               + b"\n" + ADAPTER.read_bytes())
    original[str(host)] = hashlib.sha256(content).hexdigest()
    if record.get("normalized_manifest_sha256") != manifest_digest():
        raise ValueError("unexpected staged Cargo manifest")
    del original[str(MANIFEST)]
    if record.get("closure") != expected_closure():
        raise ValueError("unexpected staged Cargo profile")
    original[str(native / "Cargo.lock")] = STAGED_LOCK
    if staged != original:
        raise ValueError("window configuration stage mismatch")
    inventory = json.loads((ROOT / "generated_exports/inventory.json").read_text())
    if (record.get("rustdoc_sha256") != inventory["rustdoc_sha256"]
            or record.get("counts") != inventory["counts"]
            or any(digest(docs / (name + ".json")) != value
                   for name, value in inventory["rustdoc_sha256"].items())):
        raise ValueError("unexpected window metadata")
    expected = coverage(docs)
    if record.get("coverage") != expected:
        raise ValueError("window coverage mismatch")
    return expected


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--prepared", type=Path)
    mode.add_argument("--stage-only", type=Path)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    if args.stage_only and args.binary_out:
        parser.error("--binary-out requires a release build")
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="window-config-") as tmp:
        stage = args.stage_only.resolve() if args.stage_only else Path(tmp) / "stage"
        stage.mkdir(parents=True, exist_ok=False)
        report = stage_windows(args.rune_source.resolve(), args.rustdoc.resolve(), cache, stage)
        if args.stage_only:
            print(f"Prepared {stage}")
            return
        report.update(prepared=bool(args.prepared),
                      compiler=subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip())
        binary = Path(tmp) / "windows"
        execute(args.prepared.resolve() if args.prepared else stage, report, binary)
        # Both runtime checks use the exact Cargo.toml bytes. Keep its portable
        # normalized fingerprint in the published evidence.
        del report["staged_sha256"][str(MANIFEST)]
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
