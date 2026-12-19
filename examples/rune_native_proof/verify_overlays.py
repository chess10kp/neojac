"""Release-check direct Jac calls on layered Rune Kit controls."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from overlays_cases import MATRIX, coverage
from verify_models import LOCK, REPO, check_stage, digest, stage_models

TRACE = ["Rune menu layers passed", "Rune dialog and tooltip layers passed", "Rune choice layers passed"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    metadata = coverage(args.rustdoc)
    with tempfile.TemporaryDirectory(dir=cache, prefix="overlays-") as tmp:
        stage = Path(tmp)
        record = stage_models(args.rune_source.resolve(), cache, stage, args.rustdoc, "overlays", MATRIX)
        script = Path(__file__).resolve()
        record["sha256"][str(script.relative_to(REPO))] = digest(script)
        check_stage(stage, record, MATRIX)
        record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        record["lock_before_sha256"] = digest(stage / LOCK)
        binary = stage / "overlays-matrix"
        subprocess.run(["neojac", "build", "--release", MATRIX.name, "-o", binary],
                       cwd=stage, check=True, stdout=sys.stderr, timeout=args.build_timeout)
        check_stage(stage, record, MATRIX)
        run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=120)
        if run.returncode or run.stdout.splitlines() != TRACE or run.stderr:
            raise RuntimeError(f"unexpected overlay run {run.returncode} {run.stdout!r} {run.stderr!r}")
        for path, saved in record["sha256"].items():
            if digest(REPO / path) != saved:
                raise ValueError(f"source changed during build: {path}")
        record.update(binary=digest(binary), stdout=TRACE, lock_after_sha256=digest(stage / LOCK),
                      coverage=metadata, scope="Headless Kit layer counts and layouts. No input callbacks.")
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
