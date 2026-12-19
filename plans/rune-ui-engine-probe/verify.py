#!/usr/bin/env python3
"""Build and verify the Rune engine and its Jac callback probe."""

import argparse
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile


FIXTURE = Path(__file__).resolve().parent
ENGINE = "rune_actual_probe"
COMMAND_TIMEOUT = 300
ENGINE_MARKERS = ("Rune + rune-kit: layout and retained click handler passed",)
JAC_MARKERS = (
    "Rune registration returned before Jac dispatch",
    "Rune mutated captured Jac state: 41 -> 42 -> 43",
    "Rune discarded queued work and released Jac context once",
    "Failed Jac callback was contained and released once",
)


def run(command, env, markers=()):
    print(f"+ {shlex.join(command)}", flush=True)
    result = subprocess.run(
        command, cwd=FIXTURE, env=env, text=True, errors="replace",
        stdout=subprocess.PIPE if markers else None,
        timeout=COMMAND_TIMEOUT,
    )
    if result.stdout:
        print(result.stdout, end="", flush=True)
    result.check_returncode()
    if markers:
        lines = iter(line.strip() for line in result.stdout.splitlines())
        for marker in markers:
            if marker not in lines:
                raise RuntimeError(f"{command[0]} missing or out-of-order output: {marker}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xkb-lib-dir", type=Path, default=os.getenv("RUNE_PROBE_XKB_LIB_DIR"),
                        help="directory containing libxkbcommon.a (or set RUNE_PROBE_XKB_LIB_DIR)")
    parser.add_argument("--target-dir", type=Path, default=os.getenv("CARGO_TARGET_DIR"),
                        help="Cargo artifact directory (defaults to CARGO_TARGET_DIR or fixture/target)")
    parser.add_argument("--offline", action=argparse.BooleanOptionalAction, default=True,
                        help="build Cargo dependencies offline (default: enabled)")
    parser.add_argument("--locked", action=argparse.BooleanOptionalAction, default=True,
                        help="require an unchanged Cargo.lock (default: enabled)")
    parser.add_argument("--live", action="store_true", help="also drive the live X11 window under Xvfb")
    args = parser.parse_args()

    env = os.environ.copy()
    if args.xkb_lib_dir is not None:
        xkb_lib_dir = args.xkb_lib_dir.expanduser().resolve()
        if not (xkb_lib_dir / "libxkbcommon.a").is_file():
            parser.error(f"libxkbcommon.a not found in {xkb_lib_dir}")
        env["RUNE_PROBE_XKB_LIB_DIR"] = str(xkb_lib_dir)

    target_dir = (args.target_dir or FIXTURE / "target").expanduser().resolve()
    env["CARGO_TARGET_DIR"] = str(target_dir)
    debug_dir = target_dir / "debug"
    cargo_args = ["--manifest-path", str(FIXTURE / "Cargo.toml"), "--lib"]
    if args.offline:
        cargo_args.append("--offline")
    if args.locked:
        cargo_args.append("--locked")

    try:
        run(["neojac", "cargo", "test", *cargo_args], env)
        run(["neojac", "cargo", "build", *cargo_args, "--bin", ENGINE], env)
        run([str(debug_dir / ENGINE)], env, ENGINE_MARKERS)
        with tempfile.TemporaryDirectory(prefix="rune-jac-probe-") as tmp:
            executable = str(Path(tmp) / "rune-jac-probe")
            run(["neojac", "build", str(FIXTURE / "main.jac"), "-o", executable], env)
            library = str(debug_dir / f"lib{ENGINE}.so")
            run([executable, library], env, JAC_MARKERS)
            if args.live:
                run(["xvfb-run", "-a", "-s", "-screen 0 800x600x24 -dpi 96",
                     sys.executable, str(FIXTURE / "live_smoke.py"), executable, library], env)
    except (OSError, subprocess.SubprocessError, RuntimeError) as error:
        print(f"Verification failed: {error}", file=sys.stderr)
        return 1

    print("Rune engine and Jac probe verified.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
