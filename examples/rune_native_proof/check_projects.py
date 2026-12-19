"""Reconstruct package and consumer sources for the offline repository check.

The release builds replace Git dependencies with private, patched paths and
resolve a new Cargo lock. Check the original manifest and the known Linux
closure here. Compare every staged Jac file and the composed Rust source with
the actual release inputs without fetching crates or invoking a compiler.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

# Also run under neojac python -I, which omits the script directory.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import stage_runtime
import verify_services
import verify_window_config as windows
from stage_rune_api import consumer_path, copy_project
from verify_gallery import EXPECTED, source_hashes
from verify_package import LOCK, PACKAGE, PATCH, REPO, REV, ROOT, digest, manifest

APPS = {
    "counter": ("package", ["center=(60, 20) first=1 second=2"]),
    "gallery": ("gallery", EXPECTED),
    "windows": ("window-config", windows.TRACE),
    "services": ("services", verify_services.TRACE),
    "live": ("live", None),
}


def arch(project, *options):
    graph = json.loads(subprocess.check_output(
        [os.environ.get("NEOJAC_EXE") or "neojac", "arch", *options, "--json"],
        cwd=project, timeout=30))
    if graph["errors"]:
        raise ValueError(graph["errors"])
    return graph["boxes"]


def stage_project(stage, app):
    relative = Path("examples") / ("rune_" + app)
    if consumer_path(REPO / relative) != relative:
        raise ValueError("unexpected consumer")
    for folder in (PACKAGE, relative):
        copy_project(REPO / folder, stage / folder)
    lib = stage / PACKAGE
    project = stage / relative
    if manifest(lib / "jac.toml")["project"] != {"name": "rune_api", "kind": "library"}:
        raise ValueError("expected rune_api library")
    spec = manifest(project / "jac.toml")
    if (spec["project"]["name"] != relative.name
            or (project / spec["packages"]["rune_api"]["path"]).resolve() != lib):
        raise ValueError("unexpected staged app dependency")
    if app != "counter":
        with (lib / "native/src/lib.rs").open("ab") as host:
            host.write((ROOT / "generated_exports/exports.rs").read_bytes())
            extensions = {"windows": [windows.ADAPTER], "services": verify_services.EXTENSIONS}
            for path in extensions.get(app, []):
                host.write(b"\n" + path.read_bytes())
    if app == "live":
        stage_runtime.attach(stage)
    arch(lib)
    arch(project)
    boxes = arch(project, "--view", "spaces")
    if {b["id"]: b["members"] for b in boxes if b["kind"] in {"app", "space"}} != {
            "space:" + app: ["main"], "app:" + app: [app]}:
        raise ValueError("unexpected entry point")
    return source_hashes(stage)


def validate(app, hashes, record):
    _, trace = APPS[app]
    if (record["revision"] != REV or record["closure"] != windows.expected_closure()
            or "linux-x86_64" not in record["compiler"]):
        raise ValueError("unexpected Linux package, revision or compiler")
    if app == "live":
        binary = record["window"]["binary"]
        if record["window"]["clicks"] != 4 or record["async_demo"] != ["[0, 1, 2]", "cancelled"]:
            raise ValueError("incomplete live demo")
    else:
        binary = record["binary_sha256"]
        if record["stdout"] != trace:
            raise ValueError("unexpected release output")
    if not re.fullmatch("[0-9a-f]{64}", binary):
        raise ValueError("invalid release digest")
    expected = hashes.copy()
    original = expected.pop(str(windows.MANIFEST))
    if app in ("gallery", "live"):
        package = json.loads((ROOT / "package-evidence.json").read_text())
        if original != package["original_manifest_sha256"]:
            raise ValueError("unexpected base Cargo manifest")
    if app == "counter":
        if (record["mode"] != "release" or record["patch_sha256"] != digest(PATCH)
                or record["original_manifest_sha256"] != original
                or record["verifier_sha256"] != digest(ROOT / "verify_package.py")):
            raise ValueError("stale package release")
        staged = record["staged_inputs_sha256"].copy()
    else:
        staged = record["staged_sha256"].copy()
        expected[LOCK] = windows.STAGED_LOCK
    if app in ("services", "windows"):
        if (record["normalized_manifest_sha256"] != windows.manifest_digest()
                or record["sha256"][str(windows.MANIFEST)] != original):
            raise ValueError("unexpected normalized Cargo manifest")
    else:
        # Absolute Cargo paths are specific to the machine that ran the gate.
        if not re.fullmatch("[0-9a-f]{64}", staged.pop(str(windows.MANIFEST))):
            raise ValueError("missing staged Cargo manifest digest")
    changed = sorted(k for k in staged.keys() | expected.keys() if staged.get(k) != expected.get(k))
    if changed:
        raise ValueError(f"{app} release inputs changed: {changed}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", nargs="?", choices=APPS)
    args = parser.parse_args()
    for app in [args.app] if args.app else APPS:
        name, _ = APPS[app]
        record = json.loads((ROOT / f"{name}-evidence.json").read_text())
        with tempfile.TemporaryDirectory() as temp:
            hashes = stage_project(Path(temp).resolve(), app)
            validate(app, hashes, record)
        print(f"rune_api and {app} match staged Linux release sources")


if __name__ == "__main__":
    main()
