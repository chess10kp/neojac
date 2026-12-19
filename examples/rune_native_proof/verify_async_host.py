"""Drive real headless Rune frames from Jac's native asyncio loop."""
import argparse
import json
import os
from pathlib import Path
from standalone_sources import module_imports
import subprocess
import sys
import tempfile

from prepare_view_engine import ROOT
from verify_exports import REPO, check_prepared, digest, stage_exports

ENTRY = ROOT / "component_async.jac"
TRACE = ["[0, 20, 21]", "Rune async shutdown passed"]


def runtime_files():
    files = {ENTRY.name: ENTRY}
    for module in ("native_ui", "native_tasks", "native_driver"):
        for name in (f"{module}.jac", f"impl/{module}.impl.jac"):
            files[name] = REPO / "stdjac" / name
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--prepared", type=Path)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="async-") as tmp:
        stage = Path(tmp)
        report = stage_exports(args.rune_source.resolve(), cache, stage, args.rustdoc)
        build = args.prepared.resolve() if args.prepared else stage
        files = runtime_files()
        imports = module_imports(["native_ui", "native_tasks", "native_driver"])
        for path, source in files.items():
            dest = stage / path
            dest.parent.mkdir(exist_ok=True)
            dest.write_bytes(imports.get(path, b"") + source.read_bytes())
        inputs = [*files.values(), Path(__file__).resolve(), ROOT / "standalone_sources.py",
                  REPO / "stdjac/archwire.jac"]
        report["modules"] = {name: digest(stage / name) for name in files}
        report["sha256"].update({str(p.relative_to(REPO)): digest(p) for p in inputs})

        def check():
            check_prepared(report["staged_sha256"], build, report["allowed_locks"])
            for name, path in files.items():
                if digest(build / name) != report["modules"][name]:
                    raise ValueError(f"stale runtime source {name}")

        check()
        binary = stage / "async-host"
        report["compiler"] = subprocess.check_output(["neojac", "--version"], text=True).strip()
        subprocess.run(["neojac", "build", "--release", ENTRY.name, "-o", binary],
                       check=True, cwd=build, stdout=sys.stderr, timeout=1800)
        check()
        for _ in range(3):
            run = subprocess.run([binary], check=True, cwd=stage, timeout=15,
                                 text=True, capture_output=True)
            if run.stdout.splitlines() != TRACE or run.stderr:
                raise RuntimeError((run.stdout, run.stderr))
        report.update(binary=digest(binary), runs=3, stdout=TRACE,
                      scope="Jac asyncio with Rune headless Runtime, timer and pointer input")
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
