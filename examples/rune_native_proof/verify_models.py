"""Release-check Jac calls on Rune Kit models, editor layouts and a headless runtime."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import model_cases
from model_cases import API, MATRIX, ROOT
from verify_exports import LOCK, REPO, check_prepared, digest, sources, stage_exports

RUNTIME_TRACE = ["Rune runtime settings passed", "Rune runtime queries passed", "Rune runtime input passed"]
EDITOR_TRACE = ["Rune editor layouts passed"]
TRACE = ["Rune tree checks passed", "Rune table checks passed",
         "Rune diff checks passed", "Rune input state checks passed"]


def stage_models(source, cache, stage, rustdoc, family, matrix):
    adapter = ROOT / f"{family}_adapter.rs"
    record = stage_exports(source, cache, stage, rustdoc)
    with (stage / "desktop/src/lib.rs").open("ab") as host:
        host.write(adapter.read_bytes())
    record["staged_sha256"] = sources(stage)
    inputs = [Path(__file__).resolve(), ROOT / "model_cases.py", ROOT / "kit_cases.py",
              ROOT / "verify_components.py", matrix, API, adapter]
    if family != "model":
        inputs.append(ROOT / f"{family}_cases.py")
    record["sha256"].update({str(p.relative_to(REPO)): digest(p) for p in inputs})
    shutil.copyfile(matrix, stage / matrix.name)
    record["matrix_sha256"] = digest(matrix)
    return record


def check_stage(stage, record, matrix=MATRIX):
    check_prepared(record["staged_sha256"], stage, record["allowed_locks"])
    if digest(stage / matrix.name) != record["matrix_sha256"]:
        raise ValueError(f"stale {matrix.name} in prepared stage")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--family", choices=["model", "editor", "runtime"], default="model")
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    if args.family == "editor":
        import editor_cases as cases
        trace = EDITOR_TRACE
    elif args.family == "runtime":
        import runtime_cases as cases
        trace = RUNTIME_TRACE
    else:
        cases = model_cases
        trace = TRACE
    matrix = cases.MATRIX
    metadata = cases.coverage(args.rustdoc)
    with tempfile.TemporaryDirectory(dir=cache, prefix="models-") as tmp:
        stage = Path(tmp)
        record = stage_models(args.rune_source.resolve(), cache, stage, args.rustdoc, args.family, matrix)
        check_stage(stage, record, matrix)
        record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        record["lock_before_sha256"] = digest(stage / LOCK)
        binary = stage / f"{args.family}-matrix"
        subprocess.run(["neojac", "build", "--release", matrix.name, "-o", binary],
                       cwd=stage, check=True, stdout=sys.stderr, timeout=args.build_timeout)
        check_stage(stage, record, matrix)
        run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=120)
        if run.returncode or run.stdout.splitlines() != trace or run.stderr:
            raise RuntimeError(f"unexpected {args.family} run {run.returncode} {run.stdout!r} {run.stderr!r}")
        record.update(binary=digest(binary), stdout=run.stdout.splitlines(),
                      lock_after_sha256=digest(stage / LOCK), coverage=metadata,
                      scope=f"Direct Jac {args.family} calls. Adapter factories and borrowed row rendering excluded.")
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
