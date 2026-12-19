"""Stage pinned Rune plus the logical frame hook outside the Cargo checkout."""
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
    desktop = staged / "desktop"
    shutil.copytree(ROOT / "desktop", desktop, copy_function=shutil.copyfile, ignore=shutil.ignore_patterns("target"))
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


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("cache", type=Path)
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.cache.resolve()) as tmp:
        staged = prepare(args.source.resolve(), args.cache.resolve(), Path(tmp))
        env = dict(os.environ)
        env.setdefault("CARGO_TARGET_DIR", str(args.cache.resolve() / "target"))
        subprocess.run(["neojac", "cargo", "test", "--lib", "view_tests", "--", "--nocapture"],
                       cwd=staged / "desktop", env=env, check=True)
