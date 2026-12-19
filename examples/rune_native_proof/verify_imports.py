"""Build and run all generated imports together using the debug profile."""
import argparse
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import tempfile

from verify_exports import SMOKE, REPO, LOCK, digest, check_prepared, stage_exports


def filtered_source(source, excluded, expected):
    names = re.findall(r"^    (\w+),$", source, re.M)
    valid = set(names)
    if len(valid) != expected or len(names) != expected:
        raise ValueError("review generated import syntax")
    if len(excluded) != len(set(excluded)) or not set(excluded) < valid:
        raise ValueError("unknown, duplicate or exhaustive exclusions")
    for name in excluded:
        source = source.replace(f"    {name},\n", "")
    return source


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--prepared", type=Path)
    parser.add_argument("--exclude", action="append", default=[],
                        help="omit one named import and record the omission")
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="imports-") as tmp:
        stage = Path(tmp)
        record = stage_exports(args.rune_source.resolve(), cache, stage, args.rustdoc)
        verifier = Path(__file__).resolve()
        record["sha256"][str(verifier.relative_to(REPO))] = digest(verifier)
        record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True).strip()
        build = args.prepared.resolve() if args.prepared else stage
        check_prepared(record["staged_sha256"], build, record["allowed_locks"])
        record["lock_before_sha256"] = digest(build / LOCK)
        binary = stage / "imports"
        content = filtered_source((stage / SMOKE).read_text(), args.exclude, record["counts"]["probe"])
        with tempfile.NamedTemporaryFile(mode="w", dir=build, prefix="probe_", suffix=".jac") as file:
            file.write(content)
            file.flush()
            entry = Path(file.name)
            record.update(excluded=sorted(args.exclude), imports=record["counts"]["probe"] - len(args.exclude),
                          entry_sha256=digest(entry))
            subprocess.run(["neojac", "build", entry.name, "-o", binary], cwd=build, check=True,
                           stdout=sys.stderr, timeout=1800)
            if digest(entry) != record["entry_sha256"]:
                raise ValueError("import entry changed during compilation")
        check_prepared(record["staged_sha256"], build, record["allowed_locks"])
        dependencies = subprocess.check_output(["ldd", binary], text=True, timeout=30)
        shared = {}
        for line in dependencies.splitlines():
            if "libneojac" in line:
                name, separator, resolution = line.strip().partition(" => ")
                if not separator or "not found" in resolution:
                    raise RuntimeError(f"unresolved native library {line}")
                shared[name] = digest(Path(resolution.rsplit(" (", 1)[0]))
        record["neojac_shared_libraries"] = shared
        result = subprocess.run([binary], cwd=stage, timeout=60, capture_output=True, text=True)
        if result.returncode or result.stdout.splitlines() != ["Rune imports loaded"] or result.stderr:
            raise RuntimeError((result.returncode, result.stdout, result.stderr))
        record.update(binary=digest(binary), lock_after_sha256=digest(build / LOCK),
                      stdout=result.stdout.splitlines(), profile="debug",
                      scope="One Jac import program. No method or constructor coverage.")
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
