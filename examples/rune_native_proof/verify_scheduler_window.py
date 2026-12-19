"""Verify explicit waits or automatic asyncio discovery with two TCP readers."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from prepare_view_engine import ROOT, REV, PATCH, prepare
from verify_events import REPO, sources, check_stage, digest
from verify_multiple_interests import ADAPTERS, exercise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--automatic", action="store_true", help="use ordinary asyncio.sleep and sock_recv")
    args = parser.parse_args()
    family = "asyncio" if args.automatic else "scheduler"
    entry = f"{family}_window.jac"
    bridge = f"desktop_{family}.jac"
    modules = {entry: ROOT / entry, bridge: ROOT / bridge}
    for module in ("native_ui", f"native_{family}"):
        for path in (f"{module}.jac", f"impl/{module}.impl.jac"):
            modules[path] = REPO / "stdjac" / path
    scope = ("automatic timer, executor and epoll wakes" if args.automatic else "explicit deadlines and waits")
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix=f"{family}-") as tmp:
        stage = Path(tmp) / "stage"
        stage.mkdir()
        prepare(args.rune_source.resolve(), cache, stage)
        with (stage / "desktop/src/lib.rs").open("ab") as host:
            for src in ADAPTERS:
                host.write(b"\n" + src.read_bytes())
        for name, src in modules.items():
            dest = stage / name
            dest.parent.mkdir(exist_ok=True)
            dest.write_bytes(src.read_bytes())
        subprocess.run(["cargo", "metadata", "--format-version", "1",
                        "--filter-platform", "x86_64-unknown-linux-gnu"],
                       cwd=stage / "desktop", stdout=subprocess.DEVNULL, check=True, timeout=120)
        expected = sources(stage)
        inputs = [*ADAPTERS, *modules.values(), PATCH, Path(__file__).resolve(),
                  ROOT / "prepare_view_engine.py", ROOT / "verify_events.py",
                  ROOT / "verify_multiple_interests.py"]
        inputs.extend(ROOT / name for name in expected if name.startswith("desktop/"))
        report = {"revision": REV, "staged_sha256": expected,
                  "compiler": subprocess.check_output(["neojac", "--version"], text=True).strip(),
                  "sha256": {str(src.relative_to(REPO)): digest(src) for src in inputs}}
        binary = Path(tmp) / family
        subprocess.run(["neojac", "build", "--release", entry, "-o", binary],
                       cwd=stage, stdout=sys.stderr, timeout=1800, check=True)
        check_stage(stage, expected)
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        report.update(binary=digest(binary), runs=[exercise(binary, i) for i in (0, 1)],
                      scope=f"Jac asyncio on Rune X11, two TCP readers with {scope}")
        for name, original in report["sha256"].items():
            if digest(REPO / name) != original:
                raise ValueError(f"source changed during verification: {name}")
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
