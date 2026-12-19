"""Verify that a running Jac app opens, closes and reopens a second Rune window."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from verify_component_window import command
from verify_exports import LOCK, REPO, check_prepared, digest, sources, stage_exports
from verify_window import png_dimensions, png_pixels
from verify_window_config_live import ADAPTERS, HOST, ROOT, wait_for

ENTRY = ROOT / "secondary_window.jac"
INPUTS = (ENTRY, *ADAPTERS, Path(__file__).resolve(), ROOT / "verify_window_config_live.py",
          ROOT / "verify_component_window.py", ROOT / "verify_window.py", ROOT / "x11_wm_close.py")
PRIMARY_REQUESTED = (320, 220)
SECONDARY_REQUESTED = (260, 160)
# Rune enforces its default minimum client size when no override is supplied.
DEFAULT_MINIMUM = (420, 400)
TRACE = ["primary ready", "primary 1", "secondary pending", "secondary ready", "secondary 1",
         "secondary 2", "primary 2", "primary 3", "secondary pending", "secondary ready",
         "secondary 1", "secondary 2", "display closed", "loop returned"]


def prepare_fixture(source, rustdoc, stage):
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    record = stage_exports(source.resolve(), cache, stage, rustdoc)
    with (stage / HOST).open("ab") as host:
        for path in ADAPTERS:
            host.write(b"\n" + path.read_bytes())
    entry = stage / ENTRY.name
    shutil.copyfile(ENTRY, entry)
    record["sha256"].update({str(path.relative_to(REPO)): digest(path) for path in INPUTS})
    staged = sources(stage)
    record["staged_sha256"] = staged | {ENTRY.name: digest(entry)}
    record["compiler"] = command("neojac", "--version")
    return record


def build(source, rustdoc, stage, binary):
    record = prepare_fixture(source, rustdoc, stage)
    entry = stage / ENTRY.name
    staged = {name: value for name, value in record["staged_sha256"].items()
              if name != ENTRY.name}
    for when in ("before", "after"):
        check_prepared(staged, stage, record["allowed_locks"])
        if digest(entry) != record["sha256"][str(ENTRY.relative_to(REPO))]:
            raise ValueError("unexpected staged Jac source")
        record[f"lock_{when}_sha256"] = digest(stage / LOCK)
        if when == "before":
            subprocess.run(["neojac", "build", "--release", ENTRY.name, "-o", binary],
                           cwd=stage, check=True, stdout=sys.stderr, timeout=1800)
    return record


def exercise(binary, temporary):
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE"):
        env.pop(name, None)
    stdout = temporary / "stdout"
    stderr = temporary / "stderr"

    def trace():
        return stdout.read_text().splitlines()

    def stop(process):
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=3)

    with subprocess.Popen(["xfwm4", "--compositor=off"], env=env, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL) as manager:
        try:
            wait_for(lambda: "window id #" in command("xprop", "-root", "_NET_SUPPORTING_WM_CHECK"),
                     "window manager did not start", manager)
            with stdout.open("w") as out, stderr.open("w") as err:
                with subprocess.Popen([binary], env=env, stdout=out, stderr=err) as app:
                    try:
                        result = exercise_windows(app, trace, temporary)
                    finally:
                        stop(app)
        finally:
            stop(manager)
    if trace() != TRACE or stderr.read_text():
        raise RuntimeError(f"unexpected window trace {trace()!r}, stderr {stderr.read_text()!r}")
    return {"binary_sha256": digest(binary), "stdout": trace(), **result,
            "scope": "Native X11 windows on Xvfb with xfwm4, pointer dispatch and EWMH close."}


def exercise_windows(app, trace, temporary):
    def windows():
        return set(subprocess.run(
            ["xdotool", "search", "--onlyvisible", "--all", "--pid", str(app.pid),
             "--name", "^Jac/Rune$"], text=True, capture_output=True, timeout=3).stdout.split())

    def named_window(existing):
        def find():
            difference = windows() - existing
            if len(difference) > 1:
                raise RuntimeError(f"unexpected windows {difference!r}")
            return next(iter(difference), None)
        return wait_for(find, "new window not visible", app)

    def observed(length):
        wait_for(lambda: trace() == TRACE[:length], f"expected event {TRACE[length - 1]!r}", app)

    def painted(target, requested_size, expected_position):
        expected_size = tuple(map(max, requested_size, DEFAULT_MINIMUM))
        facts = command("xwininfo", "-id", target)
        position = tuple(int(re.search(rf"Absolute upper-left {axis}:\s+(-?\d+)", facts)[1])
                         for axis in ("X", "Y"))
        if position != expected_position:
            raise RuntimeError(f"unexpected position {position!r}")
        image = temporary / "caption.png"

        def capture():
            command("scrot", "-w", target, "-o", str(image))
            if png_dimensions(image) != expected_size:
                raise RuntimeError(f"unexpected client geometry {png_dimensions(image)!r}")
            pixels = png_pixels(image)
            w, h = expected_size
            center = b"".join(pixels[(y*w+w//2-65)*3:(y*w+w//2+65)*3]
                              for y in range(h//2-12, h//2+12))
            return hashlib.sha256(center).hexdigest() if len(set(center)) > 2 else None

        return {"position": list(position), "size": list(expected_size),
                "requested_size": list(requested_size),
                "caption_sha256": wait_for(capture, "caption not painted", app)}

    def click(target, window, length):
        w, h = window["size"]
        command("xdotool", "windowfocus", target)
        command("xdotool", "mousemove", "--window", target, str(w//2), str(h//2), "click", "1")
        observed(length)

    def close(target, survivor=None):
        command(sys.executable, str(ROOT / "x11_wm_close.py"), target)
        if survivor is not None:
            wait_for(lambda: windows() == {survivor}, "close did not retain the other window", app)
        elif app.wait(timeout=8):
            raise RuntimeError(f"window process failed with status {app.returncode}")

    primary = named_window(set())
    observed(1)
    first = painted(primary, PRIMARY_REQUESTED, (90, 90))
    click(primary, first, 4)
    child = named_window({primary})
    second = painted(child, SECONDARY_REQUESTED, (460, 110))
    if first["caption_sha256"] == second["caption_sha256"]:
        raise RuntimeError("both windows painted the same caption")
    click(child, second, 5)
    click(child, second, 6)
    click(primary, first, 7)
    close(child, primary)
    click(primary, first, 10)
    reopened = named_window({primary})
    if painted(reopened, SECONDARY_REQUESTED, (460, 110)) != second:
        raise RuntimeError("reopened window changed geometry or caption")
    click(reopened, second, 11)
    close(primary, reopened)
    click(reopened, second, 12)
    close(reopened)
    return {"primary": first, "secondary": second, "secondary_openings": 2, "clicks": 7,
            "close_protocol": "_NET_CLOSE_WINDOW"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", nargs="?", type=Path, help="replay an existing executable")
    parser.add_argument("--rune-source", type=Path)
    parser.add_argument("--rustdoc", type=Path)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    if args.binary and (args.rune_source or args.rustdoc or args.binary_out):
        parser.error("choose either an existing binary or release build arguments")
    if not args.binary and (not args.rune_source or not args.rustdoc):
        parser.error("a release build requires --rune-source and --rustdoc")
    with tempfile.TemporaryDirectory(prefix="rune-secondary-window-") as directory:
        work = Path(directory)
        binary = args.binary.resolve() if args.binary else work / "secondary-window"
        try:
            if args.binary:
                result = exercise(binary, work)
            else:
                stage = work / "stage"
                stage.mkdir()
                result = build(args.rune_source, args.rustdoc, stage, binary)
                if args.binary_out:
                    shutil.copy2(binary, args.binary_out)
                result["live"] = exercise(binary, work)
            print(json.dumps(result, indent=2, sort_keys=True))
        except Exception:
            for name in ("stdout", "stderr"):
                if (work / name).is_file():
                    print(f"{name}: {(work / name).read_text()}", file=sys.stderr)
            raise


if __name__ == "__main__":
    main()
