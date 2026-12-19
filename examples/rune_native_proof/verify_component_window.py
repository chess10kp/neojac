"""Check paint and actual pointer input on a private X11 display."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

from verify_window import WINDOW_TITLE, png_dimensions, png_pixels


def command(*args):
    return subprocess.check_output(args, timeout=5, text=True).strip()


def exercise(binary, out):
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE"):
        env.pop(name, None)
    app = subprocess.Popen([binary, "--window"], env=env, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE, text=True)
    hashes = []
    try:
        deadline = time.monotonic() + 15
        while time.monotonic() < deadline and app.poll() is None:
            result = subprocess.run(["xdotool", "search", "--onlyvisible", "--all", "--pid",
                                     str(app.pid), "--name", WINDOW_TITLE], capture_output=True,
                                    text=True, timeout=3)
            if result.stdout.strip():
                window, = result.stdout.split()
                break
            time.sleep(.05)
        else:
            raise RuntimeError("no component window")
        command("xdotool", "windowfocus", window)
        for turn in range(4):
            path = out / f"turn-{turn}.png"
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline and app.poll() is None:
                command("scrot", "-w", window, "-o", str(path))
                w, h = png_dimensions(path)
                pixels = png_pixels(path)
                crop = b"".join(pixels[(y*w+w//2-14)*3:(y*w+w//2+14)*3]
                                for y in range(h//2-12, h//2+12))
                digest = hashlib.sha256(crop).hexdigest()
                if len(set(crop)) > 2 and digest not in hashes:
                    hashes.append(digest)
                    break
                time.sleep(.08)
            else:
                raise RuntimeError(f"no distinct caption at turn {turn}")
            command("xdotool", "mousemove", "--window", window, str(w//2), str(h//2), "click", "1")
        app.wait(timeout=8)
    finally:
        if app.poll() is None:
            app.kill()
        stdout, stderr = app.communicate()
        (out / "stdout").write_text(stdout)
        (out / "stderr").write_text(stderr)
    expected = [sign + str(i) for i in range(5) for sign in "+-"]
    if app.returncode or stdout.splitlines() != [str(expected)] or stderr:
        raise RuntimeError((app.returncode, stdout, stderr))
    return {"binary": hashlib.sha256(binary.read_bytes()).hexdigest(),
            "caption_sha256": hashes, "history": expected, "clicks": 4}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    args = parser.parse_args()
    base = Path(__file__).parent / "artifacts"
    base.mkdir(exist_ok=True)
    directory = Path(tempfile.mkdtemp(dir=base, prefix="component-window-"))
    print(json.dumps(exercise(args.binary.resolve(), directory), indent=2))
