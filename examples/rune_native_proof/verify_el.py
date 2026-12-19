"""Release-check Jac calls on Rune elements with native style inputs."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from el_cases import ROOT, MATRIX, coverage
from verify_models import LOCK, REPO, check_stage, digest, stage_models

TRACE = ["Rune value styles passed", "Rune motion layouts passed", "Rune inline layouts passed"]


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
    with tempfile.TemporaryDirectory(dir=cache, prefix="elements-") as tmp:
        stage = Path(tmp)
        record = stage_models(args.rune_source.resolve(), cache, stage, args.rustdoc, "el", MATRIX)
        verifier = Path(__file__).resolve()
        record["sha256"][str(verifier.relative_to(REPO))] = digest(verifier)
        check_stage(stage, record, MATRIX)
        record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        record["lock_before_sha256"] = digest(stage / LOCK)
        binary = stage / "element-matrix"
        subprocess.run(["neojac", "build", "--release", MATRIX.name, "-o", binary],
                       cwd=stage, check=True, stdout=sys.stderr, timeout=args.build_timeout)
        check_stage(stage, record, MATRIX)
        run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=120)
        if run.returncode or run.stdout.splitlines() != TRACE or run.stderr:
            raise RuntimeError(f"unexpected element run {run.returncode} {run.stdout!r} {run.stderr!r}")
        record.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      lock_after_sha256=digest(stage / LOCK), coverage=metadata,
                      scope="Direct value calls and finite layouts. No pixel or animation timing claims.")
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
