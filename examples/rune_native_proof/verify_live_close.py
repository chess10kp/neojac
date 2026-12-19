"""Check the ordinary interactive counter through its window manager."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from verify_component_window import WINDOW_TITLE, command, png_dimensions, png_pixels
from x11_caption import measure
from verify_events import digest, ROOT


def exercise(binary, out):
    saved = json.loads((ROOT / "live-evidence.json").read_text())["window"]
    if digest(binary) != saved["binary"]:
        raise ValueError("use the executable from the recorded live test")
    if "_NET_CLOSE_WINDOW" not in command("xprop", "-root", "_NET_SUPPORTED"):
        raise RuntimeError("an EWMH window manager is required")
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("RUNE_PROBE_CLOSE", "WAYLAND_DISPLAY", "WAYLAND_SOCKET"):
        env.pop(name, None)
    start = time.monotonic_ns()
    app = subprocess.Popen([binary], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    hashes = []
    samples = []
    try:
        window, = subprocess.check_output(
            ["xdotool", "search", "--sync", "--onlyvisible", "--all", "--pid", str(app.pid),
             "--name", WINDOW_TITLE], timeout=15, text=True).split()
        visible = time.monotonic_ns() - start
        command("xdotool", "windowactivate", "--sync", window)
        path = out / "caption.png"
        for turn in range(7):
            deadline = time.monotonic() + 6
            while time.monotonic() < deadline:
                command("scrot", "-w", window, "-o", str(path))
                w, h = png_dimensions(path)
                pixels = png_pixels(path)
                area = b"".join(pixels[(y*w+w//2-14)*3:(y*w+w//2+14)*3]
                                for y in range(h//2-12, h//2+12))
                caption = hashlib.sha256(area).hexdigest()
                if len(set(area)) > 2 and caption not in hashes:
                    if turn and samples[-1]["caption_sha256"] != caption:
                        raise RuntimeError("timed client pixels differ from screenshot")
                    if not turn:
                        first_caption = time.monotonic_ns() - start
                    hashes.append(caption)
                    break
                time.sleep(.05)
            else:
                raise RuntimeError(f"caption stalled at {turn}")
            if turn < 6:
                command("xdotool", "mousemove", "--window", window, str(w//2), str(h//2))
                samples.append(measure(int(window), w, h, caption))
        if hashes[:4] != saved["caption_sha256"]:
            raise RuntimeError("ordinary and test captions differ")
        command(sys.executable, str(ROOT / "x11_wm_close.py"), window)
        stdout, stderr = app.communicate(timeout=10)
        if app.returncode or stdout or stderr:
            raise RuntimeError((app.returncode, stdout, stderr))
        return {"clicks": 6, "caption_sha256": hashes, "launch_to_visible_ns": visible,
                "launch_to_caption_ns": first_caption, "click_to_caption": samples,
                "sampler": digest(ROOT / "x11_caption.py"),
                "binary": saved["binary"], "exit": app.returncode, "close": "_NET_CLOSE_WINDOW",
                "verifier": digest(Path(__file__)), "close_script": digest(ROOT / "x11_wm_close.py")}
    finally:
        if app.poll() is None:
            app.kill()
            app.wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        print(json.dumps(exercise(args.binary.resolve(), Path(tmp)), indent=2))
