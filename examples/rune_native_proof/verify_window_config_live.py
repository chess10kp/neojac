"""Verify a window-config release on an isolated X11 server with a real WM."""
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
import time

from verify_component_window import command
from verify_exports import GENERATED, LOCK, REPO, REV, check_prepared, digest, sources, stage_exports
from verify_window import png_dimensions, png_pixels
from verify_window_config import STAGED_LOCK

ROOT = Path(__file__).resolve().parent
ENTRY = ROOT / "window_config_live.jac"
ADAPTERS = (ROOT / "window_config.rs", ROOT / "window_config_live.rs")
TRACE = ["created", "window bound", "ready", "clicked", "display closed", "loop returned"]
SIZE = (360, 240)
MINIMUM = (240, 160)
MAXIMUM = (500, 360)
POSITION = (110, 75)
RUNNER_INPUTS = ("verify_window_config_live.py", "verify_component_window.py",
                 "verify_window.py", "x11_wm_close.py")
MANIFEST = Path("desktop/Cargo.toml")
HOST = Path("desktop/src/lib.rs")


def fixture_inputs():
    return [ENTRY, *ADAPTERS, *(ROOT / name for name in RUNNER_INPUTS)]


def wait_for(probe, reason, process):
    deadline = time.monotonic() + 10
    while process.poll() is None and time.monotonic() < deadline:
        value = probe()
        if value:
            return value
        time.sleep(0.05)
    raise RuntimeError(f"{reason}, exit status {process.poll()}")


def exercise(binary, temporary):
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET"):
        env.pop(name, None)
    stdout = temporary / "stdout"
    stderr = temporary / "stderr"

    def trace():
        return stdout.read_text().splitlines()

    with subprocess.Popen(["xfwm4", "--compositor=off"], env=env, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL) as manager:
        try:
            wait_for(lambda: "window id #" in command("xprop", "-root", "_NET_SUPPORTING_WM_CHECK"),
                     "window manager did not start", manager)
            with stdout.open("w") as out, stderr.open("w") as err:
                with subprocess.Popen([binary], env=env, stdout=out, stderr=err) as app:
                    try:
                        def window():
                            windows = subprocess.run(
                                ["xdotool", "search", "--onlyvisible", "--all", "--pid", str(app.pid),
                                 "--name", "^Jac/Rune$"], capture_output=True, text=True, timeout=3,
                            ).stdout.split()
                            if len(windows) > 1:
                                raise RuntimeError(f"multiple windows {windows!r}")
                            return windows[0] if windows else None

                        target = wait_for(window, "no visible Rune window", app)
                        wait_for(lambda: trace() == TRACE[:3], "missing creation or ready callback", app)
                        geometry = command("xdotool", "getwindowgeometry", "--shell", target)
                        fields = dict(line.split("=", 1) for line in geometry.splitlines() if "=" in line)
                        dimensions = int(fields["WIDTH"]), int(fields["HEIGHT"])
                        hints = command("xprop", "-id", target, "WM_NORMAL_HINTS")
                        if dimensions != SIZE:
                            raise RuntimeError(f"unexpected geometry {geometry!r}")
                        facts = command("xwininfo", "-id", target)
                        absolute = tuple(int(re.search(rf"Absolute upper-left {axis}:\s+(-?\d+)", facts)[1])
                                         for axis in ("X", "Y"))
                        if absolute != POSITION:
                            raise RuntimeError(f"unexpected position {absolute!r}")
                        for hint, expected in (("minimum", MINIMUM), ("maximum", MAXIMUM)):
                            pair = re.search(rf"{hint} size: (\d+) by (\d+)", hints)
                            if not pair or tuple(map(int, pair.groups())) != expected:
                                raise RuntimeError(f"unexpected {hint} size in {hints!r}")
                        screenshot = temporary / "client.png"
                        def painted_center():
                            command("scrot", "-w", target, "-o", str(screenshot))
                            if png_dimensions(screenshot) != SIZE:
                                raise RuntimeError("painted client size mismatch")
                            pixels = png_pixels(screenshot)
                            crop = b"".join(pixels[(y * SIZE[0] + 130) * 3:(y * SIZE[0] + 230) * 3]
                                            for y in range(110, 131))
                            return crop if len(set(crop)) >= 3 else None

                        center = wait_for(painted_center, "no text pixels in the painted button", app)
                        command("xdotool", "windowfocus", target)
                        command("xdotool", "mousemove", "--window", target, "2", "2", "click", "1")
                        if trace() != TRACE[:3]:
                            raise RuntimeError("click outside the button was delivered")
                        command("xdotool", "mousemove", "--window", target, "180", "120", "click", "1")
                        wait_for(lambda: trace() == TRACE[:4], "Jac button did not receive X11 input", app)
                        if "WM_DELETE_WINDOW" not in command("xprop", "-id", target, "WM_PROTOCOLS"):
                            raise RuntimeError("fixture does not advertise WM_DELETE_WINDOW")
                        command(sys.executable, str(ROOT / "x11_wm_close.py"), target)
                        if app.wait(timeout=8):
                            raise RuntimeError(f"window process failed with status {app.returncode}")
                    finally:
                        if app.poll() is None:
                            app.kill()
                            app.wait(timeout=5)
        finally:
            if manager.poll() is None:
                manager.terminate()
                try:
                    manager.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    manager.kill()
    if trace() != TRACE or stderr.read_text():
        raise RuntimeError(f"unexpected execution trace {trace()!r}, stderr {stderr.read_text()!r}")
    return {
        "binary_sha256": hashlib.sha256(binary.read_bytes()).hexdigest(),
        "geometry": {"position": list(absolute), "client_size": list(dimensions), "minimum_size": list(MINIMUM),
                     "maximum_size": list(MAXIMUM)},
        "painted_center_sha256": hashlib.sha256(center).hexdigest(),
        "stdout": trace(),
        "sources": {name: digest(ROOT / name) for name in RUNNER_INPUTS},
        "scope": "X11 on a private Xvfb display with xfwm4, first frame, pointer input and EWMH close.",
    }


def build(source, rustdoc, stage, binary):
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    record = stage_exports(source.resolve(), cache, stage, rustdoc)
    with (stage / HOST).open("ab") as host:
        for path in ADAPTERS:
            host.write(b"\n" + path.read_bytes())
    entry = stage / ENTRY.name
    shutil.copyfile(ENTRY, entry)
    record["sha256"].update({str(path.relative_to(REPO)): digest(path) for path in fixture_inputs()})
    staged = sources(stage)
    record["staged_sha256"] = staged | {ENTRY.name: digest(entry)}
    for when in ("before", "after"):
        check_prepared(staged, stage, record["allowed_locks"])
        if digest(entry) != record["sha256"][str(ENTRY.relative_to(REPO))]:
            raise ValueError("unexpected staged Jac fixture")
        record[f"lock_{when}_sha256"] = digest(stage / LOCK)
        if when == "before":
            subprocess.run(["neojac", "build", "--release", ENTRY.name, "-o", binary],
                           cwd=stage, check=True, stdout=sys.stderr, timeout=1800)
    record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
    return record


def validate_record(record, compiler):
    build_inputs = [ROOT / name for name in ("verify_exports.py", "generate_exports.py",
                    "prepare_view_engine.py", "rune-view-outcomes.patch")]
    generated = [GENERATED / name for name in ("exports.rs", "inventory.json", "import_smoke.jac",
                 "rust_only.rs")]
    desktop = [path for path in (ROOT / "desktop").rglob("*")
               if path.is_file() and "target" not in path.relative_to(ROOT).parts]
    required = {str(path.relative_to(REPO)): digest(path)
                for path in fixture_inputs() + build_inputs + generated + desktop}
    if record["sha256"] != required:
        raise ValueError("unexpected live configuration inputs")
    staged = dict(record["staged_sha256"])
    manifest = staged.pop(str(MANIFEST), "")
    expected = {str(path.relative_to(ROOT)): digest(path) for path in desktop
                if path.relative_to(ROOT) not in {MANIFEST, LOCK}}
    host = ((ROOT / HOST).read_bytes() + (GENERATED / "exports.rs").read_bytes()
            + b"".join(b"\n" + path.read_bytes() for path in ADAPTERS))
    expected[str(HOST)] = hashlib.sha256(host).hexdigest()
    expected["import_smoke.jac"] = digest(GENERATED / "import_smoke.jac")
    expected[ENTRY.name] = digest(ENTRY)
    if not re.fullmatch("[a-f0-9]{64}", manifest) or staged != expected:
        raise ValueError("unexpected live configuration stage")
    locks = [digest(ROOT / LOCK), STAGED_LOCK]
    inventory = json.loads((GENERATED / "inventory.json").read_text())
    if (record["revision"] != REV or record["compiler"] != compiler
            or record["allowed_locks"] != locks
            or any(record[f"lock_{when}_sha256"] not in locks for when in ("before", "after"))
            or record["rustdoc_sha256"] != inventory["rustdoc_sha256"]
            or record["counts"] != inventory["counts"]
            or record["inventory_target"] != inventory["target"]):
        raise ValueError("unexpected live configuration release")
    live = record["live"]
    geometry = {"position": list(POSITION), "client_size": list(SIZE),
                "minimum_size": list(MINIMUM), "maximum_size": list(MAXIMUM)}
    if (live["stdout"] != TRACE or live["geometry"] != geometry
            or live["sources"] != {name: digest(ROOT / name) for name in RUNNER_INPUTS}
            or any(not re.fullmatch("[a-f0-9]{64}", live[key])
                   for key in ("binary_sha256", "painted_center_sha256"))):
        raise ValueError("unexpected live configuration trace")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path, nargs="?", help="replay an existing executable")
    parser.add_argument("--rune-source", type=Path)
    parser.add_argument("--rustdoc", type=Path)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    if args.binary and (args.rune_source or args.rustdoc or args.binary_out):
        parser.error("choose either an existing binary or release build arguments")
    if not args.binary and (not args.rune_source or not args.rustdoc):
        parser.error("a release build requires --rune-source and --rustdoc")
    with tempfile.TemporaryDirectory(prefix="rune-window-config-live-") as directory:
        work = Path(directory)
        binary = args.binary.resolve() if args.binary else work / "window-config-live"
        try:
            record = {} if args.binary else build(args.rune_source, args.rustdoc, work / "stage", binary)
            if args.binary_out:
                shutil.copy2(binary, args.binary_out)
            trace = exercise(binary, work)
            result = trace if args.binary else record | {"live": trace}
            if not args.binary:
                validate_record(result, record["compiler"])
            print(json.dumps(result, indent=2, sort_keys=True))
        except Exception:
            for name in ("stdout", "stderr"):
                if (work / name).is_file():
                    print(f"{name}: {(work / name).read_text()}", file=sys.stderr)
            raise


if __name__ == "__main__":
    main()
