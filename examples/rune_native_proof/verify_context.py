"""Verify Jac access to owned environment snapshots and scoped Rune requests."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from prepare_view_engine import ROOT, REV, PATCH, prepare
from verify_events import REPO, sources, check_stage, digest

ENTRY = ROOT / "component_context.jac"
ADAPTER = ROOT / "context_adapter.rs"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="context-") as tmp:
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
        binary = Path(tmp) / "context"
        subprocess.run(["neojac", "build", "--release", ENTRY.name, "-o", binary],
                       cwd=stage, stdout=sys.stderr, timeout=1800, check=True)
        check_stage(stage, expected)
        run = subprocess.run([binary], text=True, cwd=tmp, capture_output=True, timeout=30)
        if run.returncode or run.stdout.splitlines() != ["environment and scope checks passed"] or run.stderr:
            raise RuntimeError((run.returncode, run.stdout, run.stderr))
        report.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      scope="Headless render and input scope adapter, owned environment snapshots")
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
