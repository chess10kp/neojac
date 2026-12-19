"""Release-check Jac calls on unlaunched applications or isolated views and input transactions."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from verify_models import LOCK, REPO, check_stage, digest, stage_models

TX_TRACE = ["Rune view context passed", "Rune transaction input passed", "Rune transaction requests passed"]
TRACE = ["Rune window builders passed", "Rune app builders passed", "Rune overlay handles passed"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--family", choices=["app", "tx"], default="app")
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    if args.family == "tx":
        from tx_cases import MATRIX, coverage
        trace = TX_TRACE
        scope = "Owned view copy and isolated requests. No transaction committed."
    else:
        from app_cases import MATRIX, coverage
        trace = TRACE
        scope = "Direct configuration and handle calls. No window launch or platform effects."
    metadata = coverage(args.rustdoc)
    with tempfile.TemporaryDirectory(dir=cache, prefix="applications-") as tmp:
        stage = Path(tmp)
        record = stage_models(args.rune_source.resolve(), cache, stage, args.rustdoc, args.family, MATRIX)
        verifier = Path(__file__).resolve()
        record["sha256"][str(verifier.relative_to(REPO))] = digest(verifier)
        check_stage(stage, record, MATRIX)
        record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        record["lock_before_sha256"] = digest(stage / LOCK)
        binary = stage / f"{args.family}-matrix"
        subprocess.run(["neojac", "build", "--release", MATRIX.name, "-o", binary],
                       cwd=stage, check=True, stdout=sys.stderr, timeout=args.build_timeout)
        check_stage(stage, record, MATRIX)
        run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=120)
        if run.returncode or run.stdout.splitlines() != trace or run.stderr:
            raise RuntimeError(f"unexpected {args.family} run {run.returncode} {run.stdout!r} {run.stderr!r}")
        record.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      lock_after_sha256=digest(stage / LOCK), coverage=metadata,
                      scope=scope)
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
