"""Verify additional direct Rune WindowSpec calls in an isolated release."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from verify_models import LOCK, REPO, check_stage, digest, stage_models
from window_api_cases import MATRIX, coverage

TRACE = ["Rune playground configured", "Rune window configured", "Rune window converted",
         "Rune unbound handles checked", "Rune window API builders passed"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    metadata = coverage(args.rustdoc)
    with tempfile.TemporaryDirectory(dir=cache, prefix="window-api-") as tmp:
        stage = Path(tmp)
        record = stage_models(args.rune_source.resolve(), cache, stage, args.rustdoc, "window_api", MATRIX)
        verifier = Path(__file__).resolve()
        record["sha256"][str(verifier.relative_to(REPO))] = digest(verifier)
        check_stage(stage, record, MATRIX)
        record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        record["lock_before_sha256"] = digest(stage / LOCK)
        binary = stage / "window-api"
        subprocess.run(["neojac", "build", "--release", MATRIX.name, "-o", binary],
                       cwd=stage, check=True, stdout=sys.stderr, timeout=1800)
        check_stage(stage, record, MATRIX)
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=60)
        if run.returncode or run.stdout.splitlines() != TRACE or run.stderr:
            raise RuntimeError(f"unexpected window API run {run.returncode}: {run.stdout!r} {run.stderr!r}")
        record.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      lock_after_sha256=digest(stage / LOCK), coverage=metadata,
                      scope="Direct typed window and playground builders before launch.")
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
