#!/usr/bin/env python3
"""Build and verify live_lifecycle.jac on a private X11 display (xvfb-run -a)."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

from lower_jsx import lower
from prepare_view_engine import PATCH, prepare, REV
from verify_window import WINDOW_TITLE, png_dimensions, png_pixels


ROOT = Path(__file__).resolve().parent
MAGENTA, GREEN = bytes((255, 0, 255)), bytes((0, 255, 0))


def lifecycle_trace(output):
    return [line for line in output.splitlines() if line.startswith("lifecycle ")]


def run_headless(binary, artifacts, wm_close):
    args = [str(binary)]
    if wm_close:
        args.append("--close-mounted")
    env = dict(os.environ)
    for name in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET"):
        env.pop(name, None)
    result = subprocess.run(args, cwd=ROOT, env=env, capture_output=True, text=True, timeout=5)
    (artifacts / "headless.stdout").write_text(result.stdout)
    (artifacts / "headless.stderr").write_text(result.stderr)
    actual = result.stdout.splitlines()
    if result.returncode or result.stderr or not actual or actual[-1] != "lifecycle passed":
        raise RuntimeError(f"headless fixture failed (exit {result.returncode}); see headless.stdout and headless.stderr")
    return actual


def compare_headless(binary, artifacts, wm_close):
    actual = run_headless(binary, artifacts, wm_close)
    expected = lifecycle_trace((artifacts / "runtime.stdout").read_text())
    if actual != expected:
        raise RuntimeError("headless parity failed; compare runtime.stdout and headless.stdout")


def generate_component(artifacts, compiler):
    source = ROOT / "lifecycle_component.jac.jsx"
    generated = ROOT / "lifecycle_component_generated.jac"
    content = lower(source.read_text(), source).encode()
    # Publish atomically: independent desktop and headless runs import the same module.
    with tempfile.TemporaryDirectory(dir=ROOT) as temp:
        staged = Path(temp) / generated.name
        staged.write_bytes(content)
        subprocess.run([compiler, "fmt", str(staged)], cwd=ROOT, check=True, timeout=30)
        shutil.copyfile(staged, artifacts / generated.name)
        staged.replace(generated)


def command(*args):
    return subprocess.check_output(args, text=True, timeout=3).strip()


def exercise(binary, artifacts, wm_close=False):
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE",
                 "RUNE_PROBE_CLOSE_READY", "RUNE_PROBE_REPAINT_FILE"):
        env.pop(name, None)
    if wm_close:
        env["RUNE_PROBE_CLOSE"] = "mounted"
    stdout = artifacts / "runtime.stdout"
    expected = []

    def trace():
        complete = stdout.read_text().rpartition("\n")[0]
        return [line.removeprefix("lifecycle ") for line in lifecycle_trace(complete)]

    def wait_for(probe, reason):
        deadline = time.monotonic() + 5
        while app.poll() is None and time.monotonic() < deadline:
            value = probe()
            if value:
                return value
            time.sleep(0.06)
        raise RuntimeError(f"{reason}; exit={app.poll()}, trace={trace()!r}")

    def seen(*events):
        expected.extend(events)

        def exact():
            actual = trace()
            if actual != expected[:len(actual)]:
                raise RuntimeError(f"trace mismatch: expected {expected!r}, got {actual!r}")
            return actual == expected

        wait_for(exact, f"missing trace events {events!r}")

    with stdout.open("w") as out, (artifacts / "runtime.stderr").open("w") as err:
        with subprocess.Popen([str(binary)], cwd=ROOT, env=env, stdout=out, stderr=err) as app:
            try:
                def find_window():
                    windows = subprocess.run(
                        ["xdotool", "search", "--onlyvisible", "--all", "--pid", str(app.pid),
                         "--name", f"^{re.escape(WINDOW_TITLE)}$"],
                        capture_output=True, text=True, timeout=3,
                    ).stdout.split()
                    if len(windows) > 1:
                        raise RuntimeError(f"multiple fixture windows: {windows!r}")
                    return windows[0] if windows else None

                window = wait_for(find_window, "no visible Rune window")
                geometry = command("xdotool", "getwindowgeometry", "--shell", window)
                fields = dict(line.split("=", 1) for line in geometry.splitlines() if "=" in line)
                width, height = int(fields["WIDTH"]), int(fields["HEIGHT"])
                command("xdotool", "windowfocus", window)
                centers = [height // 2 + offset for offset in (-48, 0, 48)]

                def frame(name, *colors):
                    path = artifacts / f"{name}.png"

                    def painted():
                        command("scrot", "-w", window, "-o", str(path))
                        if png_dimensions(path) != (width, height):
                            raise RuntimeError("screenshot geometry mismatch")
                        pixels = png_pixels(path)
                        for y, color in zip(centers, colors, strict=True):
                            for dy in range(-4, 4):
                                start = ((y + dy) * width + width // 2 - 90) * 3
                                patch = pixels[start:start + 24]
                                if color is None:
                                    if patch != patch[:3] * 8 or patch[:3] in (MAGENTA, GREEN):
                                        return False
                                elif patch != color * 8:
                                    return False
                        return True

                    wait_for(painted, f"wrong Rune pixels in {name}")
                    seen()  # Presentation must not add lifecycle events.

                def click(slot, *events):
                    command("xdotool", "mousemove", "--window", window, str(width // 2),
                            str(centers[slot]), "click", "1")
                    if events:
                        seen(*events)

                seen("submit 0", "commit 0", "attach A@0", "effect A@0", "attach B@0", "effect B@0")
                frame("initial", MAGENTA, GREEN, MAGENTA)
                click(0, "hit 0 1 A@0")
                click(1, "hit 0 1 B@0")
                click(1, "hit 0 2 B@0")
                click(2, "submit 99", "submit 1", "release 99", "commit 1")
                frame("reordered", GREEN, MAGENTA, GREEN)
                click(0, "hit 1 3 B@0")
                click(1, "hit 1 2 A@0")
                click(2, "submit 2", "commit 2", "detach A@0", "cleanup A@0")
                frame("removed", GREEN, None, MAGENTA)
                click(1)  # The old A position cannot dispatch any row handler.
                time.sleep(0.15)
                seen()
                click(0, "hit 2 4 B@0")
                click(2, "submit 3", "commit 3", "attach A@3", "effect A@3")
                frame("remounted", MAGENTA, GREEN, GREEN)
                click(0, "hit 3 1 A@3")
                click(1, "hit 3 5 B@0")
                if wm_close:
                    frame("before-wm-close", MAGENTA, GREEN, GREEN)
                    if "WM_DELETE_WINDOW" not in command("xprop", "-id", window, "WM_PROTOCOLS"):
                        raise RuntimeError("fixture does not advertise WM_DELETE_WINDOW")
                    sent = command(sys.executable, str(ROOT / "x11_wm_close.py"), window)
                    (artifacts / "wm-close.txt").write_text(sent + "\n")
                    expected.extend(["shutdown 3", "detach A@3", "cleanup A@3",
                                     "detach B@0", "cleanup B@0"])
                else:
                    click(2, "submit 4", "commit 4", "detach A@3", "cleanup A@3", "detach B@0", "cleanup B@0")
                    frame("empty", None, None, MAGENTA)
                    click(2, "empty 1")
                    click(2, "empty 2")
                if app.wait(timeout=5 if wm_close else 20) != 0:
                    raise RuntimeError(f"fixture exited with status {app.returncode}")
            finally:
                if app.poll() is None:
                    app.kill()
                    app.wait()
    if trace() != expected + ["passed"] or (artifacts / "runtime.stderr").stat().st_size != 0:
        raise RuntimeError(f"expected final trace {expected + ['passed']!r}; got {trace()!r}; check runtime.stderr")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--neojac", default="neojac")
    parser.add_argument("--xkb-lib-dir", type=Path, default=os.environ.get("RUNE_PROBE_XKB_LIB_DIR"))
    parser.add_argument("--build-timeout", type=int, default=900)
    parser.add_argument("--rune-source", type=Path, default=os.environ.get("RUNE_SOURCE"),
                        help="local Rune git checkout containing the pinned revision")
    parser.add_argument("--binary", type=Path, help="exercise a previously built fixture")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--build-only", action="store_true", help="build the release window for a separate X11 session")
    modes.add_argument("--headless", action="store_true", help="also build and compare the C ABI fixture")
    modes.add_argument("--headless-only", action="store_true", help="build and run just the C ABI fixture without X11")
    parser.add_argument("--wm-close", action="store_true", help="test shutdown with mounted rows (EWMH required for desktop)")
    args = parser.parse_args()
    if (args.headless_only or args.build_only) and args.binary:
        parser.error("--binary is only used for the desktop fixture")
    if not args.headless_only and not args.build_only and (not os.environ.get("DISPLAY") or
                                  any(not shutil.which(tool) for tool in ("xdotool", "scrot"))):
        parser.error("run under xvfb-run; xdotool and scrot are required")
    base = ROOT / "artifacts"
    base.mkdir(exist_ok=True)
    artifacts = Path(tempfile.mkdtemp(prefix="live-lifecycle-", dir=base))
    print(f"Artifacts: {artifacts}", flush=True)
    try:
        if args.wm_close and not args.headless_only and not args.build_only and "_NET_CLOSE_WINDOW" not in command("xprop", "-root", "_NET_SUPPORTED"):
            raise RuntimeError("--wm-close requires an EWMH window manager supporting _NET_CLOSE_WINDOW")
        if not args.binary or args.headless:
            generate_component(artifacts, args.neojac)
            (artifacts / "compiler.txt").write_text(command(args.neojac, "--version") + "\n")
        if args.binary:
            binary = args.binary.resolve(strict=True)
        elif not args.headless_only:
            if not args.xkb_lib_dir or not (args.xkb_lib_dir / "libxkbcommon.a").is_file():
                raise RuntimeError("point --xkb-lib-dir at the directory containing libxkbcommon.a")
            source = args.rune_source
            if source is None:
                cargo = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo"))
                source = next((cargo / "git/checkouts").glob(f"rune-*/{REV[:7]}"), None)
            if source is None:
                raise RuntimeError("supply --rune-source with a local Rune git checkout")
            cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "rune-frames"
            binary = artifacts / "live-lifecycle"
            with tempfile.TemporaryDirectory(dir=artifacts) as scratch, (artifacts / "build.log").open("w") as log:
                staged = prepare(source.resolve(), cache.resolve(), Path(scratch))
                (artifacts / "engine.txt").write_text(
                    f"rune {REV}\npatch sha256 {hashlib.sha256(PATCH.read_bytes()).hexdigest()}\n"
                )
                for name in ("live_lifecycle.jac", "lifecycle.jac"):
                    shutil.copyfile(ROOT / name, staged / name)
                shutil.copyfile(artifacts / "lifecycle_component_generated.jac", staged / "lifecycle_component_generated.jac")
                env = dict(os.environ, TMPDIR=scratch, RUNE_PROBE_XKB_LIB_DIR=str(args.xkb_lib_dir.resolve()))
                subprocess.run([args.neojac, "build", "--release", "live_lifecycle.jac", "-o", str(binary)],
                               cwd=staged, env=env, stdout=log, stderr=subprocess.STDOUT,
                               check=True, timeout=args.build_timeout)
        if not args.headless_only:
            with binary.open("rb") as stream:
                digest = hashlib.file_digest(stream, "sha256").hexdigest()
            (artifacts / "binary.sha256").write_text(f"{digest}  {binary}\n")
            provenance = binary.with_name("engine.txt")
            recorded = binary.with_name("binary.sha256")
            if args.binary and provenance.exists() and recorded.exists() and recorded.read_text().startswith(digest + "  "):
                shutil.copyfile(provenance, artifacts / "engine.txt")
        if args.build_only:
            print(f"Built {binary}")
            return 0
        if not args.headless_only:
            exercise(binary, artifacts, args.wm_close)
        if args.headless or args.headless_only:
            headless = artifacts / "headless-lifecycle"
            with tempfile.TemporaryDirectory(dir=artifacts) as scratch, (artifacts / "headless-build.log").open("w") as log:
                subprocess.run([args.neojac, "build", "headless_lifecycle.jac", "-o", str(headless)],
                               cwd=ROOT, env=dict(os.environ, TMPDIR=scratch), stdout=log,
                               stderr=subprocess.STDOUT, check=True, timeout=args.build_timeout)
            validation = subprocess.run(
                [args.neojac, "run", "lifecycle_validation.jac"], cwd=ROOT,
                capture_output=True, text=True, timeout=args.build_timeout,
            )
            (artifacts / "validation.stdout").write_text(validation.stdout)
            (artifacts / "validation.stderr").write_text(validation.stderr)
            if validation.returncode or validation.stderr or not validation.stdout.rstrip().endswith(
                "lifecycle_validation_passed duplicate=1 invalid_revisions=3 recovery=1"
            ):
                raise RuntimeError("candidate validation failed; see validation.stdout and validation.stderr")
            if args.headless_only:
                run_headless(headless, artifacts, args.wm_close)
            else:
                compare_headless(headless, artifacts, args.wm_close)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"FAIL: {error}; see {artifacts}")
        return 1
    ending = "WM close with exactly-once shutdown cleanup" if args.wm_close else "explicit unmount"
    if args.headless_only:
        print(f"PASS: headless C ABI lifecycle assertions for {ending}")
    else:
        print(f"PASS: adapter acknowledgments, Rune frames and hits, queued supersession and release, {ending}")
    if args.headless:
        print(f"PASS: identical headless C ABI lifecycle trace for {ending}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
