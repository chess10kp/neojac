"""Stage pinned Rune plus the logical frame hook outside the Cargo checkout.

The library depends on Rune at a fixed revision. The runtime needs the view-outcome hook in
rune-view-outcomes.patch, and a Cargo git dependency cannot carry a patch, so this tool applies it
to a cached clone and points a staged copy of the crate at it.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
REV = "41cfc073ca5845f1d689a41535d796f37a8f7eba"
PATCH = ROOT / "rune-view-outcomes.patch"


def prepare(source, cache, staged):
    cache.mkdir(parents=True, exist_ok=True)
    engine = cache / (REV + "-" + hashlib.sha256(PATCH.read_bytes()).hexdigest()[:16])
    if not engine.exists():
        with tempfile.TemporaryDirectory(dir=cache) as tmp:
            checkout = Path(tmp) / "engine"
            subprocess.run(["git", "clone", "--quiet", "--no-checkout", str(source), str(checkout)], check=True)
            subprocess.run(["git", "checkout", "--quiet", "--detach", REV], cwd=checkout, check=True)
            subprocess.run(["git", "apply", str(PATCH)], cwd=checkout, check=True)
            try:
                checkout.rename(engine)
            except OSError:
                # A concurrent verifier can publish the same revision first.
                if not engine.is_dir():
                    raise
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=engine, text=True).strip()
    if head != REV:
        raise ValueError(f"unexpected cached Rune revision {head}")
    subprocess.run(["git", "apply", "--reverse", "--check", str(PATCH)], cwd=engine, check=True)
    desktop = staged / "native"
    shutil.copytree(ROOT, desktop, copy_function=shutil.copyfile, ignore=shutil.ignore_patterns("target"))
    manifest = desktop / "Cargo.toml"
    content = manifest.read_text()
    for package in ("rune", "rune-kit"):
        original = (f'[dependencies.{package}]\ngit = "https://github.com/anomalyco/rune"\nrev = "{REV}"')
        if original not in content:
            raise ValueError(f"unexpected {package} dependency, review the engine patch")
        path = json.dumps(str(engine / "crates" / package))
        content = content.replace(original, f"[dependencies.{package}]\npath = {path}")
    if content.count('default = ["proof-counters"]') != 1:
        raise ValueError("review the desktop feature defaults before staging Rune")
    # neojac 0.6.7 loses the host blake3 assembly search path in its second build.
    if not os.environ.get('RUNE_NO_PURE_BLAKE3'):
        content = content.replace('[build-dependencies]', '[build-dependencies]\nblake3 = { version = "1", features = ["pure"] }')
    manifest.write_text(content.replace('default = ["proof-counters"]', 'default = ["proof-counters", "view-outcomes"]'))
    return staged


def stage_app(source, cache, output, app):
    """Copy the library, with the patched engine, and an app into a build tree."""
    library = ROOT.parent
    repo = library.parents[1]
    if not app.resolve().is_relative_to(repo):
        raise ValueError("the app must be a project in this repository")
    target = output / library.relative_to(repo)
    shutil.copytree(library, target, ignore=shutil.ignore_patterns("target", ".jac", "__pycache__", "native"))
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        shutil.copytree(prepare(source, cache, Path(tmp)) / "native", target / "native",
                        ignore=shutil.ignore_patterns("target"))
    shutil.copytree(app, output / app.resolve().relative_to(repo), ignore=shutil.ignore_patterns("target", ".jac", "__pycache__"))
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True)
    commands = parser.add_subparsers(dest="command", required=True)
    test = commands.add_parser("test", help="run the view-pass tests against the patched engine")
    test.add_argument("source", type=Path)
    build = commands.add_parser("stage", help="copy the library and an app into a tree that builds")
    build.add_argument("source", type=Path)
    build.add_argument("app", type=Path)
    build.add_argument("output", type=Path)
    args = parser.parse_args()
    cache = args.cache.resolve()
    cache.mkdir(parents=True, exist_ok=True)
    if args.command == "stage":
        print(stage_app(args.source.resolve(), cache, args.output.resolve(), args.app.resolve()))
        return
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        staged = prepare(args.source.resolve(), cache, Path(tmp))
        env = dict(os.environ)
        env.setdefault("CARGO_TARGET_DIR", str(cache / "target"))
        subprocess.run(["neojac", "cargo", "test", "--lib", "view_tests", "--", "--nocapture"],
                       cwd=staged / "native", env=env, check=True)


if __name__ == "__main__":
    main()
