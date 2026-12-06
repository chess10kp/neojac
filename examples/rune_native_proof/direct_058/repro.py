import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib

root = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("scratch", type=Path, help="existing directory with build space")
parser.add_argument("--manifest-only", action="store_true")
args = parser.parse_args()
scratch = Path(tempfile.mkdtemp(prefix="rune-058-", dir=args.scratch.resolve()))
home = scratch / "cargo"
home.mkdir()
original = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")).resolve()
for name in ("registry", "git"):
    if (original / name).exists():
        (home / name).symlink_to(original / name, target_is_directory=True)
if not args.manifest_only:
    manifest = tomllib.loads((root / "facade/Cargo.toml").read_text())
    patches = manifest["patch"]["crates-io"]
    (home / "config.toml").write_text("[patch.crates-io]\n" + "".join(
        f'{name} = {{ git = "{spec["git"]}", rev = "{spec["rev"]}" }}\n'
        for name, spec in patches.items()
    ))
env = dict(os.environ, CARGO_HOME=str(home), CARGO_BUILD_JOBS="2")
env.setdefault("NEOJAC_CACHE_DIR", str(scratch / "cache"))
print(f"Scratch directory: {scratch}", flush=True)
subprocess.run(["neojac", "--version"], check=True, env=env)
binary = scratch / "proof"
build = subprocess.run(["neojac", "build", "main.jac", "-o", str(binary)], cwd=root, env=env)
if build.returncode:
    raise SystemExit(build.returncode)
raise SystemExit(subprocess.run([str(binary)], cwd=scratch, env=env).returncode)
