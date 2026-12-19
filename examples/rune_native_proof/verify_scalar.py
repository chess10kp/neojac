"""Run the generated Jac scalar calls on the released export host and record evidence."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from scalar_cases import API, MATRIX, TRACE, coverage
from prepare_view_engine import ROOT
from verify_exports import LOCK, REPO, check_prepared, digest, stage_exports


def check_stage(evidence, build):
    check_prepared(evidence["staged_sha256"], build, evidence["allowed_locks"])
    if digest(build / MATRIX.name) != evidence["matrix_sha256"]:
        raise ValueError(f"stale {MATRIX.name} in prepared stage")


def check_trace(result):
    if result.stdout.splitlines() != TRACE or result.stderr:
        raise RuntimeError(f"unexpected scalar output {result.stdout!r} {result.stderr!r}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True, help="local pinned Rune checkout")
    parser.add_argument("--rustdoc", type=Path, required=True, help="matching public rustdoc JSON directory")
    parser.add_argument("--prepared", type=Path,
                        help="reuse an export stage containing an exact copy of scalar_matrix.jac")
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    metadata = coverage(args.rustdoc)
    with tempfile.TemporaryDirectory(dir=cache, prefix="scalar-") as tmp:
        stage = Path(tmp)
        evidence = stage_exports(args.rune_source.resolve(), cache, stage, args.rustdoc)
        inputs = [Path(__file__).resolve(), ROOT / "scalar_cases.py", ROOT / "scalar_excluded.json", ROOT / "kit_cases.py", ROOT / "model_cases.py", ROOT / "verify_components.py", ROOT / "builder_cases.py", MATRIX, API]
        evidence["sha256"].update({str(p.relative_to(REPO)): digest(p) for p in inputs})
        evidence["matrix_sha256"] = digest(MATRIX)
        shutil.copyfile(MATRIX, stage / MATRIX.name)
        build = args.prepared.resolve() if args.prepared else stage
        check_stage(evidence, build)
        evidence["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        evidence["lock_before_sha256"] = digest(build / LOCK)
        binary = stage / "scalar-matrix"
        subprocess.run(["neojac", "build", "--release", MATRIX.name, "-o", binary],
                       cwd=build, check=True, stdout=sys.stderr, timeout=args.build_timeout)
        check_stage(evidence, build)
        result = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=120)
        check_trace(result)
        result.check_returncode()
        evidence.update(binary=digest(binary), stdout=result.stdout.splitlines(),
                        lock_after_sha256=digest(build / LOCK), coverage=metadata,
                        scope="Direct calls with scalar and string arguments. No layout, pixel or platform input claims.")
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(evidence, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
