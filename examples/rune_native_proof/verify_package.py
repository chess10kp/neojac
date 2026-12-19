"""Verify the Jac Rune library through its standalone counter consumer."""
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

from prepare_view_engine import PATCH, REV, ROOT, prepare

REPO = ROOT.parents[1]
PACKAGE = Path("libraries/rune_api")
COUNTER = Path("examples/rune_counter")
PIN = json.loads((ROOT / "inputs.json").read_text())["rune"]
TARGET = "x86_64-unknown-linux-gnu"
LOCK = str(PACKAGE / "native/Cargo.lock")
FEATURES = {"rune": ["embedded-fonts"], "rune-kit": []}


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def manifest(path):
    with path.open("rb") as stream:
        return tomllib.load(stream)


def stage_package(source, cache, stage):
    native = ROOT / "desktop"
    package_native = REPO / PACKAGE / "native"
    if not package_native.samefile(native):
        raise ValueError("the proof and library must share the same native crate")
    cargo = manifest(native / "Cargo.toml")
    if PIN["revision"] != REV:
        raise ValueError("different engine pins in inputs.json and prepare_view_engine")
    if PIN["default_features"] is not False or PIN["features"] != FEATURES["rune"]:
        raise ValueError("unexpected Rune feature pin in inputs.json")
    for name, enabled in FEATURES.items():
        dep = cargo["dependencies"][name]
        if dep.get("default-features") is not False or dep.get("features", []) != enabled:
            raise ValueError(f"unexpected manifest features for {name}")
    patches = cargo["patch"]["crates-io"]
    if set(patches) != set(PIN["patches"]):
        raise ValueError("unexpected Rune patch set")
    for name in ("rune", "rune-kit", *patches):
        spec = patches[name] if name in patches else cargo["dependencies"][name]
        if spec.get("git") != PIN["repository"] or spec.get("rev") != REV:
            raise ValueError(f"unverified source for {name}")

    prepare(source, cache, stage)
    for folder in (PACKAGE, COUNTER):
        shutil.copytree(REPO / folder, stage / folder,
                        ignore=shutil.ignore_patterns("native", ".jac", "dist", "target", "__pycache__"))
    (stage / "desktop").rename(stage / PACKAGE / "native")
    package = manifest(stage / PACKAGE / "jac.toml")
    consumer = manifest(stage / COUNTER / "jac.toml")
    if (package["project"]["name"] != "rune_api" or package["project"]["kind"] != "library"
            or (stage / COUNTER / consumer["packages"]["rune_api"]["path"]).resolve() != stage / PACKAGE):
        raise ValueError("counter must consume the staged rune_api library by path")


def check_closure(stage, cache):
    native = stage / PACKAGE / "native"
    # The patch replaces the Git source with paths in this private copy.
    # Cargo refreshes these entries in the staged lock, leaving the original intact.
    graph = json.loads(subprocess.check_output(
        ["cargo", "metadata", "--format-version", "1", "--filter-platform", TARGET],
        cwd=native, timeout=120))
    engine = cache / f"{REV}-{digest(PATCH)[:16]}"
    packages = {p["id"]: p for p in graph["packages"]}
    nodes = {n["id"]: n for n in graph["resolve"]["nodes"]}
    root = graph["resolve"]["root"]
    if Path(packages[root]["manifest_path"]) != native / "Cargo.toml":
        raise ValueError("unexpected Cargo workspace root")
    reachable = set()
    queue = [root]
    while queue:
        key = queue.pop()
        if key not in reachable:
            reachable.add(key)
            queue.extend(nodes[key]["dependencies"])
    crates = {}
    vendor = {}
    for key in sorted(reachable):
        pkg = packages[key]
        name = pkg["name"]
        if name == "rune" or name.startswith("rune-"):
            if name in crates:
                raise ValueError(f"more than one resolved copy of {name}")
            path = Path(pkg["manifest_path"]).resolve()
            if pkg["source"] is not None or not path.is_relative_to(engine):
                raise ValueError(f"{name} must come from the patched checkout")
            if name in ("rune", "rune-kit") and path != engine / "crates" / name / "Cargo.toml":
                raise ValueError(f"unexpected crate path for {name}")
            crates[name] = {"version": pkg["version"], "features": sorted(nodes[key]["features"])}
        if name in PIN["patches"]:
            if name in vendor or pkg["source"] != f'git+{PIN["repository"]}?rev={REV}#{REV}':
                raise ValueError(f"unexpected or duplicate vendor source for {name}")
            vendor[name] = pkg["version"]
    if not {"rune", "rune-kit", "rune-core", "rune-edit"} <= crates.keys():
        raise ValueError("missing Rune dependency")
    for name, enabled in FEATURES.items():
        if crates[name]["features"] != enabled:
            raise ValueError(f"unexpected resolved features for {name}: {crates[name]['features']}")
    root_features = sorted(nodes[root]["features"])
    if root_features != ["default", "proof-counters", "view-outcomes"]:
        raise ValueError(f"unexpected resolved native features: {root_features}")
    return {"target": TARGET, "reachable_packages": len(reachable),
            "native_features": root_features,
            "rune_crates": crates, "vendor_crates": vendor,
            "staged_lock_sha256": digest(native / "Cargo.lock")}


def source_hashes(tree):
    hashes = {}
    for folder in (PACKAGE, COUNTER):
        base = tree / folder
        if base.resolve() != base or not base.is_dir():
            raise ValueError(f"missing or redirected source directory: {base}")
        for directory, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in {".jac", "dist", "target", "__pycache__"}]
            for name in dirs + files:
                path = Path(directory) / name
                if path.is_symlink():
                    raise ValueError(f"redirected source path: {path}")
                if name in files and name != ".gitignore" and path != base / "README.md":
                    hashes[str(path.relative_to(tree))] = digest(path)
    return hashes


def check_prepared(tree, expected, refreshed_lock):
    actual = source_hashes(tree)
    # Accept only the two known lockfiles, never arbitrary dependency drift.
    if actual.get(LOCK) == refreshed_lock:
        actual[LOCK] = expected[LOCK]
    changed = sorted(name for name in actual.keys() | expected.keys()
                     if actual.get(name) != expected.get(name))
    if changed:
        raise ValueError(f"prepared package differs from staged inputs: {changed}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--metadata-only", action="store_true")
    parser.add_argument("--prepared", type=Path, help="reuse a matching staged package tree")
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    if args.metadata_only and args.binary_out:
        parser.error("--binary-out requires a release build")
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="package-") as tmp:
        stage = Path(tmp)
        stage_package(args.rune_source.resolve(), cache, stage)
        hashes = source_hashes(stage)
        report = {"revision": REV, "patch_sha256": digest(PATCH),
                  "verifier_sha256": digest(Path(__file__)),
                  "inputs_sha256": digest(ROOT / "inputs.json"),
                  "prepare_view_engine_sha256": digest(ROOT / "prepare_view_engine.py"),
                  "original_manifest_sha256": digest(REPO / PACKAGE / "native/Cargo.toml"),
                  "staged_inputs_sha256": hashes, "closure": check_closure(stage, cache),
                  "mode": "metadata" if args.metadata_only else "release"}
        build = stage
        if args.prepared:
            build = args.prepared.resolve()
            check_prepared(build, hashes, report["closure"]["staged_lock_sha256"])
        report["prepared"] = bool(args.prepared)
        report["build_lock_sha256"] = digest(build / LOCK)
        if not args.metadata_only:
            report["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
            binary = stage / "counter"
            subprocess.run(["neojac", "build", "--release", "counter", "-o", binary],
                           cwd=build / COUNTER, check=True, stdout=sys.stderr, timeout=args.build_timeout)
            result = subprocess.run([binary], cwd=stage, check=True, text=True, capture_output=True, timeout=60)
            trace = result.stdout.splitlines()
            if (len(trace) != 1 or not re.fullmatch(
                    r"center=\(\d+(?:\.\d+)?, \d+(?:\.\d+)?\) first=1 second=2", trace[0])):
                raise RuntimeError(f"unexpected counter output: {result.stdout!r} {result.stderr!r}")
            report.update(stdout=trace, stderr=result.stderr, binary_sha256=digest(binary))
            if args.binary_out:
                shutil.copy2(binary, args.binary_out)
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
