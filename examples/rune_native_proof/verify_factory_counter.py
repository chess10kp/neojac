#!/usr/bin/env python3
"""Lower, build, and exercise the JSX counter on a private Xvfb display."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

from verify_window import WINDOW_TITLE, png_dimensions, png_pixels
from lower_jsx import lower


ROOT = Path(__file__).resolve().parent
MARKERS = ["factory_counter_open Count: 0", "factory_counter_click=1",
           "factory_counter_passed count=1"]


def command(*argv):
    return subprocess.check_output(argv, text=True, timeout=3).strip()


def exercise(binary, artifacts):
    env = os.environ.copy()
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE",
                 "RUNE_PROBE_REPAINT_FILE"):
        env.pop(name, None)
    env.update(XDG_SESSION_TYPE="x11", RUNE_GPU_LOG="1")
    stdout = artifacts / "runtime.stdout"
    with stdout.open("w") as out, (artifacts / "runtime.stderr").open("w") as err:
        with subprocess.Popen([str(binary)], cwd=ROOT, env=env, stdout=out, stderr=err) as app:
            try:
                started = time.monotonic()
                window = None
                while app.poll() is None and time.monotonic() < started + 8:
                    found = subprocess.run(
                        ["xdotool", "search", "--onlyvisible", "--all", "--pid", str(app.pid),
                         "--name", f"^{re.escape(WINDOW_TITLE)}$"],
                        capture_output=True, text=True, timeout=3,
                    ).stdout.split()
                    if len(found) > 1:
                        raise RuntimeError(f"ambiguous windows: {found}")
                    if found:
                        window = found[0]
                        break
                    time.sleep(0.1)
                if window is None:
                    raise RuntimeError("fixture did not map its X11 window")

                geometry = command("xdotool", "getwindowgeometry", "--shell", window)
                fields = dict(line.split("=", 1) for line in geometry.splitlines() if "=" in line)
                width, height = int(fields["WIDTH"]), int(fields["HEIGHT"])
                command("xdotool", "windowfocus", window)

                def capture(name, rgb, deadline):
                    path = artifacts / name
                    # Two centered 40px rows with an 8px gap; sample the
                    # label well away from text and from the button below it.
                    x, y = width // 2 - 90, height // 2 - 28
                    while app.poll() is None and time.monotonic() < deadline:
                        command("scrot", "-u", "-o", str(path))
                        if png_dimensions(path) != (width, height):
                            raise RuntimeError("screenshot does not match window geometry")
                        pixels = png_pixels(path)
                        offsets = [(row * width + x) * 3 for row in range(y, y + 8)]
                        if all(pixels[i:i + 24] == rgb * 8 for i in offsets):
                            return
                        time.sleep(0.1)
                    raise RuntimeError(f"{name}: expected label marker {tuple(rgb)}")

                capture("before.png", bytes((255, 0, 255)), started + 9)
                command("xdotool", "mousemove", "--window", window,
                        str(width // 2), str(height // 2 + 24), "click", "1")
                capture("after.png", bytes((0, 255, 0)), time.monotonic() + 3)
                if app.wait(timeout=max(0, started + 20 - time.monotonic())) != 0:
                    raise RuntimeError(f"fixture exited with status {app.returncode}")
            finally:
                if app.poll() is None:
                    app.kill()
                    app.wait()
    lines = [line for line in stdout.read_text().splitlines() if line.startswith("factory_counter_")]
    if lines != MARKERS:
        raise RuntimeError(f"unexpected counter trace: {lines!r}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--neojac", default="neojac")
    parser.add_argument("--xkb-lib-dir", type=Path)
    parser.add_argument("--build-timeout", type=int, default=900)
    parser.add_argument("--binary", type=Path, help="exercise a previously built fixture")
    args = parser.parse_args()
    if not os.environ.get("DISPLAY") or any(not shutil.which(tool) for tool in ("xdotool", "scrot")):
        parser.error("run under xvfb-run; xdotool and scrot are required")
    base = ROOT / "artifacts"
    base.mkdir(exist_ok=True)
    artifacts = Path(tempfile.mkdtemp(prefix="factory-counter-", dir=base))
    print(f"Artifacts: {artifacts}", flush=True)
    try:
        if args.binary:
            binary = args.binary.resolve(strict=True)
        else:
            binary = artifacts / "factory-counter"
            compiler = shutil.which(args.neojac)
            if not compiler:
                raise RuntimeError(f"neojac not found: {args.neojac}")
            xkb = args.xkb_lib_dir or os.environ.get("RUNE_PROBE_XKB_LIB_DIR")
            if not xkb or not (Path(xkb) / "libxkbcommon.a").is_file():
                raise RuntimeError("point --xkb-lib-dir at the directory containing libxkbcommon.a")
            env = dict(os.environ, RUNE_PROBE_XKB_LIB_DIR=str(Path(xkb).resolve()))
            (artifacts / "compiler.txt").write_text(command(compiler, "--version") + "\n")
            source = ROOT / "factory_counter.jac.jsx"
            jac = lower(source.read_bytes().decode(), source).encode()
            (artifacts / "factory_counter.jac").write_bytes(jac)
            # Stage next to the source so `import from desktop` resolves normally.
            with tempfile.NamedTemporaryFile(dir=ROOT, prefix="factory_counter_lowered_", suffix=".jac") as staged, \
                    tempfile.TemporaryDirectory() as scratch, (artifacts / "build.log").open("w") as log:
                staged.write(jac)
                staged.flush()
                env["TMPDIR"] = scratch
                subprocess.run([compiler, "build", staged.name, "-o", str(binary)],
                               cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT,
                               check=True, timeout=args.build_timeout)
        exercise(binary, artifacts)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"FAIL: {error}; see {artifacts}")
        return 1
    print("PASS: one X11 click, visible label repaint, count=1, clean exit")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
