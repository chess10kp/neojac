"""Verify Jac controls on a persistent Rune component host."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from runtime_controls import bindings
from runtime_checks import generate
from prepare_view_engine import ROOT, REV, PATCH, prepare
from verify_events import REPO, sources, check_stage, digest

ENTRY = ROOT / "controls.jac"
ADAPTER = ROOT / "runtime_controls.rs"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    args = parser.parse_args()
    for name, body in {"runtime_controls.rs": bindings(), **generate()}.items():
        if (ROOT / name).read_text() != body:
            parser.error(f"regenerate {name}")
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="controls-") as tmp:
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
        inputs = [ADAPTER, ENTRY, ROOT / "runtime_controls.py", ROOT / "runtime_checks.py", PATCH, Path(__file__).resolve(), ROOT / "prepare_view_engine.py",
                  ROOT / "verify_events.py"]
        inputs.extend(ROOT / name for name in expected if name.startswith("desktop/"))
        report = {"revision": REV, "staged_sha256": expected,
                  "compiler": subprocess.check_output(["neojac", "--version"], text=True).strip(),
                  "sha256": {str(src.relative_to(REPO)): digest(src) for src in inputs}}
        binary = Path(tmp) / "controls"
        subprocess.run(["neojac", "build", "--release", ENTRY.name, "-o", binary],
                       cwd=stage, stdout=sys.stderr, timeout=1800, check=True)
        check_stage(stage, expected)
        run = subprocess.run([binary], text=True, cwd=tmp, capture_output=True, timeout=30)
        if run.returncode or run.stdout.splitlines() != ["84 component host controls passed"] or run.stderr:
            raise RuntimeError((run.returncode, run.stdout, run.stderr))
        report.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      scope="Headless component host controls through Rust adapters")
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
