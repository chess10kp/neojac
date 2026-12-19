"""Reproduce the headless Rune event ownership and dispatch checks."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from prepare_view_engine import PATCH, REV, ROOT, prepare

REPO = ROOT.parents[1]
ADAPTER = ROOT / "event_adapter.rs"
MODULES = {
    "native_ui.jac": REPO / "stdjac/native_ui.jac",
    "impl/native_ui.impl.jac": REPO / "stdjac/impl/native_ui.impl.jac",
    "event_handlers.jac": ROOT / "event_handlers.jac",
    "component_events.jac": ROOT / "component_events.jac",
}
EXPECTED = ["typed events passed", "event lifetime passed"]


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def sources(stage):
    result = {}
    for parent, dirs, names in os.walk(stage):
        dirs[:] = [name for name in dirs if name not in {".jac", "target"}]
        for name in names + dirs:
            path = Path(parent) / name
            if path.is_symlink():
                raise ValueError(f"redirected source {path}")
            if name in names:
                result[str(path.relative_to(stage))] = digest(path)
    return result


def check_stage(stage, expected):
    actual = sources(stage)
    for name in sorted(actual.keys() | expected.keys()):
        if actual.get(name) != expected.get(name):
            raise ValueError(f"unexpected event source {name}")


def populate(source, cache, stage):
    prepare(source, cache, stage)
    with (stage / "desktop/src/lib.rs").open("ab") as host:
        host.write(b"\n" + ADAPTER.read_bytes())
    for name, src in MODULES.items():
        dest = stage / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)
    subprocess.run(["cargo", "metadata", "--format-version", "1",
                    "--filter-platform", "x86_64-unknown-linux-gnu"],
                   cwd=stage / "desktop", stdout=subprocess.DEVNULL, check=True, timeout=120)
    inputs = [ADAPTER, PATCH, *MODULES.values(), Path(__file__).resolve(), ROOT / "prepare_view_engine.py"]
    staged = sources(stage)
    inputs.extend(ROOT / name for name in staged if name.startswith("desktop/"))
    return {"revision": REV, "staged_sha256": staged,
            "sha256": {str(src.relative_to(REPO)): digest(src) for src in inputs}}


def execute(report, stage, binary, timeout):
    check_stage(stage, report["staged_sha256"])
    subprocess.run(["neojac", "build", "--release", "component_events.jac", "-o", binary],
                   cwd=stage, stdout=sys.stderr, check=True, timeout=timeout)
    check_stage(stage, report["staged_sha256"])
    result = subprocess.run([binary], cwd=binary.parent, text=True, capture_output=True, timeout=60)
    if result.returncode or result.stdout.splitlines() != EXPECTED or result.stderr:
        raise RuntimeError(f"event test returned {result.returncode} {result.stdout!r} {result.stderr!r}")
    report.update(binary=digest(binary), stdout=result.stdout.splitlines(),
                  scope="Headless ComponentHost input, callbacks, snapshots and retirement")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--prepared", type=Path, help="reuse a verified event stage")
    mode.add_argument("--stage-only", type=Path, help="prepare in a new directory without building")
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="events-") as tmp:
        stage = args.stage_only.resolve() if args.stage_only else Path(tmp) / "stage"
        stage.mkdir(parents=True, exist_ok=False)
        report = populate(args.rune_source.resolve(), cache, stage)
        if args.stage_only:
            print(f"Prepared {stage}")
            return
        report["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        binary = Path(tmp) / "events"
        execute(report, args.prepared.resolve() if args.prepared else stage, binary, args.build_timeout)
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
