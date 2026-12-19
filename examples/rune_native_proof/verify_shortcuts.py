"""Verify owned Jac shortcut queries and matching without exposing Vec<ChordMod>."""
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

ENTRY = ROOT / "shortcuts.jac"
ADAPTER = ROOT / "chord_adapter.rs"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="chords-") as tmp:
        stage = Path(tmp) / "stage"
        stage.mkdir()
        prepare(args.rune_source.resolve(), cache, stage)
        with (stage / "desktop/src/lib.rs").open("ab") as host:
            host.write(b"\n" + ADAPTER.read_bytes())
        (stage / ENTRY.name).write_bytes(ENTRY.read_bytes())
        subprocess.run(["cargo", "metadata", "--format-version", "1",
                        "--filter-platform", "x86_64-unknown-linux-gnu"],
                       cwd=stage / "desktop", stdout=subprocess.DEVNULL, check=True, timeout=120)
        expected = sources(stage)
        inputs = [ADAPTER, ENTRY, PATCH, Path(__file__).resolve(), ROOT / "prepare_view_engine.py",
                  ROOT / "verify_events.py"]
        inputs.extend(ROOT / name for name in expected if name.startswith("desktop/"))
        report = {"revision": REV, "staged_sha256": expected,
                  "compiler": subprocess.check_output(["neojac", "--version"], text=True).strip(),
                  "sha256": {str(src.relative_to(REPO)): digest(src) for src in inputs}}
        binary = Path(tmp) / "shortcuts"
        subprocess.run(["neojac", "build", "--release", ENTRY.name, "-o", binary],
                       cwd=stage, stdout=sys.stderr, timeout=1800, check=True)
        check_stage(stage, expected)
        run = subprocess.run([binary], text=True, cwd=tmp, capture_output=True, timeout=30)
        if run.returncode or run.stdout.splitlines() != ["chord queries passed", "platform bindings passed"] or run.stderr:
            raise RuntimeError((run.returncode, run.stdout, run.stderr))
        report.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      scope="Owned adapters for Rune chords, shortcut events and platform bindings")
        for name, value in report["sha256"].items():
            if digest(REPO / name) != value:
                raise ValueError(f"source changed during verification: {name}")
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
