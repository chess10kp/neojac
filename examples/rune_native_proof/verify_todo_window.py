"""Drive the todo app with real X11 clicks and check order, state and effects."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

from verify_window import png_dimensions, png_pixels

ROW, GAP = 40, 12
EXPECTED = ["+a:0", "+b:0", "-a:0", "+a:1", "+c:0", "-b:0", "-a:1", "-c:0"]


def command(*args):
    return subprocess.check_output(args, timeout=5, text=True).strip()


def centre(index, count, w, h):
    """Centre of child `index` in a vertically centred column of `count` fixed-height boxes."""
    top = h / 2 - (count * ROW + (count - 1) * GAP) / 2
    return w // 2, int(top + ROW / 2 + index * (ROW + GAP))


def band(path, index, count):
    w, h = png_dimensions(path)
    pixels = png_pixels(path)
    top = int(h / 2 - (count * ROW + (count - 1) * GAP) / 2 + index * (ROW + GAP))
    return hashlib.sha256(b"".join(pixels[(y * w + w // 2 - 60) * 3:(y * w + w // 2 + 60) * 3]
                                   for y in range(top + 4, top + ROW - 4))).hexdigest()


def exercise(binary, out):
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE"):
        env.pop(name, None)
    app = subprocess.Popen([binary, "--window"], env=env, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE, text=True)
    shots = []
    try:
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline and app.poll() is None:
            found = subprocess.run(["xdotool", "search", "--onlyvisible", "--pid", str(app.pid)],
                                   capture_output=True, text=True, timeout=3).stdout.split()
            if found:
                window = found[-1]
                break
            time.sleep(.05)
        else:
            raise RuntimeError("no todo window")
        command("xdotool", "windowfocus", window)

        def snap(name):
            time.sleep(.4)
            path = out / f"{name}.png"
            command("scrot", "-w", window, "-o", str(path))
            shots.append(path)
            return path

        def click(index, count):
            path = snap("probe")
            w, h = png_dimensions(path)
            x, y = centre(index, count, w, h)
            command("xdotool", "mousemove", "--window", window, str(x), str(y))
            time.sleep(.3)  # let the window see the pointer before the press
            command("xdotool", "click", "1")

        # Children: 0 Add, 1 Reverse, 2 Drop first, then one row per item.
        start = snap("start")
        a0, b0 = band(start, 3, 5), band(start, 4, 5)
        assert a0 != b0, "rows must look different"
        click(3, 5)                       # toggle a
        toggled = snap("toggled")
        a1 = band(toggled, 3, 5)
        assert a1 != a0, "toggle did not repaint row a"
        click(1, 5)                       # reverse -> b, a
        flipped = snap("flipped")
        assert band(flipped, 3, 5) == b0 and band(flipped, 4, 5) == a1, "reverse lost row state"
        click(0, 5)                       # add c -> b, a, c
        added = snap("added")
        assert band(added, 3, 6) == b0 and band(added, 4, 6) == a1, "add disturbed rows"
        click(2, 6)                       # drop first (b) -> a, c
        # The app exits once the drop's cleanup lands, so the history proves it.
        app.wait(timeout=10)
    finally:
        if app.poll() is None:
            app.kill()
        stdout, stderr = app.communicate()
        (out / "stdout").write_text(stdout)
        (out / "stderr").write_text(stderr)
    if app.returncode or stdout.splitlines() != [str(EXPECTED)] or stderr:
        raise RuntimeError((app.returncode, stdout, stderr))
    return {"binary": hashlib.sha256(binary.read_bytes()).hexdigest(), "history": EXPECTED, "clicks": 4}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    args = parser.parse_args()
    base = Path(__file__).parent / "artifacts"
    base.mkdir(exist_ok=True)
    print(json.dumps(exercise(args.binary.resolve(), Path(tempfile.mkdtemp(dir=base, prefix="todo-"))), indent=2))
