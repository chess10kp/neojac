"""Build and run the expanded Rune package gallery, checking all staged sources."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from stage_rune_api import populate
from verify_package import REPO, digest

GALLERY = Path("examples/rune_gallery")
EXPECTED = ["AccordionItem", "Divider", "ListItem"]


def source_hashes(stage):
    result = {}
    if not stage.is_dir():
        raise ValueError(f"missing stage {stage}")
    for directory, dirs, names in os.walk(stage):
        dirs[:] = [d for d in dirs if d not in {".jac", "dist", "target", "__pycache__"}]
        for name in dirs + names:
            path = Path(directory) / name
            if path.is_symlink():
                raise ValueError(f"redirected gallery input {path}")
            if name in names and name not in {".gitignore", "README.md"}:
                result[str(path.relative_to(stage))] = digest(path)
    return result


def check_stage(stage, expected):
    actual = source_hashes(stage)
    changed = sorted(name for name in actual.keys() | expected.keys()
                     if actual.get(name) != expected.get(name))
    if changed:
        raise ValueError(f"unexpected gallery inputs {changed}")


def execute(stage, expected, binary, timeout):
    check_stage(stage, expected)
    subprocess.run(["neojac", "build", "--release", "gallery", "-o", binary],
                   cwd=stage / GALLERY, stdout=sys.stderr, timeout=timeout, check=True)
    check_stage(stage, expected)
    result = subprocess.run([binary], cwd=binary.parent, capture_output=True, text=True,
                            timeout=60, check=True)
    if result.stdout.splitlines() != EXPECTED or result.stderr:
        raise RuntimeError(f"unexpected gallery output {result.stdout!r} {result.stderr!r}")
    return {"binary_sha256": digest(binary), "stdout": result.stdout.splitlines()}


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
    with tempfile.TemporaryDirectory(dir=cache, prefix="gallery-") as tmp:
        stage = Path(tmp) / "stage"
        stage.mkdir()
        report = populate(args.rune_source.resolve(), args.rustdoc.resolve(), REPO / GALLERY, cache, stage)
        for key in ("stage", "consumer", "package"):
            del report[key]
        expected = source_hashes(stage)
        report.update(staged_sha256=expected, prepared=bool(args.prepared),
                      verifier_sha256=digest(Path(__file__)),
                      compiler=subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip())
        binary = Path(tmp) / "gallery"
        build = args.prepared.resolve() if args.prepared else stage
        report.update(execute(build, expected, binary, args.build_timeout))
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
