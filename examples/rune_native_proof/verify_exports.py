"""Reproduce the typed Rune import probe and emit JSON evidence on success."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from generate_exports import generate
from prepare_view_engine import PATCH, REV, ROOT, prepare

REPO = ROOT.parents[1]
GENERATED = ROOT / "generated_exports"
LOCK = Path("desktop/Cargo.lock")
SMOKE = Path("import_smoke.jac")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def sources(stage):
    desktop = stage / "desktop"
    files = [stage / SMOKE]
    files.extend(p for p in desktop.rglob("*")
                 if "target" not in p.relative_to(desktop).parts and p.is_file())
    return {str(p.relative_to(stage)): digest(p) for p in sorted(files)
            if p.relative_to(stage) != LOCK}


def check_prepared(expected, build, allowed_locks):
    actual = sources(build)
    for name in sorted(expected.keys() | actual.keys()):
        if expected.get(name) != actual.get(name):
            raise ValueError(f"stale or unexpected prepared source {name}")
    # Cargo refreshes Git dependencies to paths in the staged lockfile.
    if not (build / LOCK).is_file():
        raise ValueError("missing prepared desktop/Cargo.lock")
    if digest(build / LOCK) not in allowed_locks:
        raise ValueError("unexpected prepared desktop/Cargo.lock")


def stage_exports(source, cache, stage, rustdoc):
    docs = {name: (rustdoc / f"{name}.json").read_bytes() for name in ("rune", "rune_kit")}
    files = generate(docs, (ROOT / "desktop/src/lib.rs").read_text())
    for name, content in files.items():
        if (GENERATED / name).read_bytes() != content.encode():
            raise ValueError(f"stale {name}, regenerate with generate_exports.py")
    inventory = json.loads(files["inventory.json"])
    prepare(source, cache, stage)
    original = digest(stage / LOCK)
    subprocess.run(["cargo", "metadata", "--format-version", "1",
                    "--filter-platform", "x86_64-unknown-linux-gnu"],
                   cwd=stage / "desktop", stdout=subprocess.DEVNULL, check=True, timeout=120)
    with (stage / "desktop/src/lib.rs").open("ab") as host:
        host.write(files["exports.rs"].encode())
    (stage / SMOKE).write_bytes(files[str(SMOKE)].encode())
    inputs = [Path(__file__).resolve(), ROOT / "generate_exports.py",
              ROOT / "prepare_view_engine.py", PATCH, *[GENERATED / name for name in files]]
    inputs.extend(ROOT / name for name in [*sources(stage), LOCK] if name != str(SMOKE))
    return {
        "revision": REV,
        "allowed_locks": [original, digest(stage / LOCK)],
        "inventory_target": inventory["target"],
        "rustdoc_sha256": inventory["rustdoc_sha256"],
        "counts": inventory["counts"],
        "sha256": {str(p.relative_to(REPO)): digest(p) for p in inputs},
        "staged_sha256": sources(stage),
    }


def split_imports(source, count, batches):
    """Stripe the checked import list while retaining the same Rust module."""
    prefix, imports = source.split("import from desktop {\n")
    body, suffix = imports.split("}\n", 1)
    names = body.splitlines(keepends=True)
    if len(names) != count or len(set(names)) != count or not 1 <= batches <= count:
        raise ValueError("unexpected import count or batch count")
    return [prefix + "import from desktop {\n" + "".join(names[i::batches]) + "}\n" + suffix
            for i in range(batches)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True, help="local pinned Rune checkout")
    parser.add_argument("--rustdoc", type=Path, required=True, help="matching public rustdoc JSON directory")
    parser.add_argument("--prepared", type=Path, help="reuse a staged proof with exports.rs already appended")
    parser.add_argument("--batches", type=int, default=10, help="split imports for memory-limited builds")
    parser.add_argument("--binary-out", type=Path, help="retain the tested executable")
    parser.add_argument("--build-timeout", type=int, default=1800)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="exports-") as tmp:
        stage = Path(tmp)
        evidence = stage_exports(args.rune_source.resolve(), cache, stage, args.rustdoc)
        build = args.prepared.resolve() if args.prepared else stage
        check_prepared(evidence["staged_sha256"], build, evidence["allowed_locks"])
        evidence["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
        evidence["lock_before_sha256"] = digest(build / LOCK)
        parts = split_imports((stage / SMOKE).read_text(), evidence["counts"]["probe"], args.batches)
        evidence["batches"] = []
        for i, part in enumerate(parts):
            binary = stage / "import-smoke"
            with tempfile.NamedTemporaryFile(mode="w", dir=build, prefix="imports_", suffix=".jac") as entry:
                entry.write(part)
                entry.flush()
                source = Path(entry.name)
                subprocess.run(["neojac", "build", "--release", source.name, "-o", binary],
                               cwd=build, check=True, stdout=sys.stderr, timeout=args.build_timeout)
                if source.read_text() != part:
                    raise ValueError("import source changed during build")
                check_prepared(evidence["staged_sha256"], build, evidence["allowed_locks"])
                result = subprocess.run([binary], cwd=stage, check=True, text=True, capture_output=True, timeout=60)
                if result.stdout.splitlines() != ["Rune imports loaded"] or result.stderr:
                    raise RuntimeError(f"unexpected import probe output {result.stdout!r} {result.stderr!r}")
                evidence["batches"].append(dict(binary=digest(binary), source=digest(source),
                                                stdout=result.stdout.splitlines()))
                print(f"Verified import batch {i+1}/{len(parts)}", file=sys.stderr)
                if args.binary_out:
                    suffix = f"-{i+1}" if len(parts) > 1 else ""
                    shutil.copy2(binary, str(args.binary_out) + suffix)
                binary.unlink()
        evidence.update(lock_after_sha256=digest(build / LOCK),
                        scope="Batched release imports only. No constructor or method assertions.")
        print(json.dumps(evidence, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
