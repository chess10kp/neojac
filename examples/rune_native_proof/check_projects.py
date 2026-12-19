"""Stage the rune_api library with each Rune app and check their architecture.

The staged tree is what a release build compiles: the library, the app, the
generated exports and each app's host extensions. The check runs `neojac arch`
on the library and the app and confirms the app has one entry point. It builds
nothing and fetches no crates.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

# Also run under neojac python -I, which omits the script directory.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import stage_runtime
import verify_services
import verify_window_config as windows
from stage_rune_api import consumer_path, copy_project
from verify_gallery import source_hashes
from verify_package import PACKAGE, REPO, ROOT, manifest

APPS = ("counter", "gallery", "windows", "services", "live")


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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", nargs="?", choices=APPS)
    args = parser.parse_args()
    for app in [args.app] if args.app else APPS:
        with tempfile.TemporaryDirectory() as temp:
            stage_project(Path(temp).resolve(), app)
        print(f"rune_api and {app} stage and pass the architecture check")


if __name__ == "__main__":
    main()
