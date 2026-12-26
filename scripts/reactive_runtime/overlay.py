"""Build an isolated NEOJAC_CARRIED directory from a stock 0.8.4 rt directory.

    python3 scripts/reactive_runtime/overlay.py /path/to/carried/<id>/rt /tmp/observed
    cd scripts/reactive_runtime
    NEOJAC_CARRIED=/tmp/observed neojac test

The Reactive runtime workflow also distributes the tested Linux x86_64 build.
Extract reactive-runtime.tar.gz into an empty directory and set NEOJAC_CARRIED
to that directory (the parent of rt) when using neojac 0.8.4.

For a local build, run a native program once to populate artifacts-v3/carried.
The build uses this checkout's stdjac and never patches the installed runtime.
Import NativeObservation from stdjac, install one instance on the main thread,
and close it after disposing queries. Graph reads share a topology source.
Queries observe native collection reads, including reads through aliases.
Compiler-inlined operations such as len do not call the runtime.
"""

import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DIGESTS = {
    'core.jac': 'a0a716738db334c3c164a153e1ee4c69e35462394d8b3e3a41b3218d240dd5c2',
    'impl/core.impl.jac': '6daed825786c0d1b66ed4623c28f38cdb87fb7f9baba53f1bbc579107cd7b955',
}


def build(source, destination):
    for name, expected in DIGESTS.items():
        if hashlib.sha256((source / name).read_bytes()).hexdigest() != expected:
            raise SystemExit(f'Not the stock 0.8.4 runtime: {source / name}')
    if destination.resolve().is_relative_to(source.resolve()):
        raise SystemExit('Choose an output directory outside the installed runtime')
    destination.mkdir()
    shutil.copyfile(ROOT / 'LICENSE', destination / 'LICENSE')
    rt = destination / 'rt'
    shutil.copytree(source, rt, ignore=shutil.ignore_patterns('stdjac', '.jac'))
    std = rt / 'stdjac'
    shutil.copytree(ROOT / 'stdjac', std, ignore=shutil.ignore_patterns('.jac'))
    subprocess.run(['patch', '-p1', '--batch', '--fuzz=0', '-i', HERE / 'core.patch'],
                   cwd=destination, check=True)
    with (std / 'reactive.jac').open('a') as module:
        module.write('\n' + (HERE / 'reactive.jac.inc').read_text())
    with (std / 'surface.toml').open('a') as surface:
        surface.write('\nNativeObservation = "reactive"\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('destination', type=Path)
    args = parser.parse_args()
    build(args.source, args.destination)
