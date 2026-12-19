"""Build and run typed Rune enum and value cases on the staged export host."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from variant_cases import API, MATRIX, ROOT, coverage
from verify_exports import LOCK, REPO, check_prepared, digest, stage_exports

TRACE = ["Rune variant layouts passed", "Rune value checks passed"]


def check_stage(stage, record):
    check_prepared(record["staged_sha256"], stage, record["allowed_locks"])
    if digest(stage / MATRIX.name) != record["matrix_sha256"]:
        raise ValueError(f"stale {MATRIX.name} in prepared stage")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--prepared", type=Path)
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    metadata = coverage(args.rustdoc)
    with tempfile.TemporaryDirectory(dir=cache, prefix="variants-") as tmp:
        stage = Path(tmp)
        record = stage_exports(args.rune_source.resolve(), cache, stage, args.rustdoc)
        inputs = [Path(__file__).resolve(), ROOT / "variant_cases.py", ROOT / "kit_cases.py",
                  ROOT / "verify_components.py", ROOT / "builder_cases.py", MATRIX, API]
        record["sha256"].update({str(p.relative_to(REPO)): digest(p) for p in inputs})
        shutil.copyfile(MATRIX, stage / MATRIX.name)
        record["matrix_sha256"] = digest(MATRIX)
        build = args.prepared.resolve() if args.prepared else stage
        check_stage(build, record)
        record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        record["lock_before_sha256"] = digest(build / LOCK)
        binary = stage / "variant-matrix"
        subprocess.run(["neojac", "build", "--release", MATRIX.name, "-o", binary],
                       cwd=build, check=True, stdout=sys.stderr, timeout=args.build_timeout)
        check_stage(build, record)
        run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=120)
        if run.returncode or run.stdout.splitlines() != TRACE or run.stderr:
            raise RuntimeError(f"unexpected variant run {run.returncode} {run.stdout!r} {run.stderr!r}")
        record.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      lock_after_sha256=digest(build / LOCK), coverage=metadata,
                      scope="Typed unit enum layouts and value calls. No visual or input assertions.")
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
