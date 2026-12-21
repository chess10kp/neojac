"""Drive the todo app with real X11 clicks and check order, state and effects."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import time
import zlib


def png_dimensions(path):
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise RuntimeError("screenshot is not a PNG")
    offset = 8
    while offset + 12 <= len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + length]
        end = offset + 12 + length
        if end > len(data):
            raise RuntimeError("truncated PNG chunk")
        crc = struct.unpack(">I", data[end - 4:end])[0]
        if zlib.crc32(kind + payload) != crc:
            raise RuntimeError("PNG chunk checksum mismatch")
        if kind == b"IHDR":
            return struct.unpack(">II", payload[:8])
        offset = end
    raise RuntimeError("screenshot has no IHDR")


def png_pixels(path):
    """Decode the 8-bit RGB pixels of a non-interlaced scrot PNG."""
    data = path.read_bytes()
    offset, idat = 8, []
    width = height = 0
    while offset + 12 <= len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + length]
        if kind == b"IHDR":
            width, height, depth, color = struct.unpack(">IIBB", payload[:10])
            if (depth, color) != (8, 2):
                raise RuntimeError(f"unexpected screenshot PNG format: depth={depth} colour={color}")
        elif kind == b"IDAT":
            idat.append(payload)
        offset += 12 + length
    raw = zlib.decompress(b"".join(idat))
    stride, previous, position = width * 3, bytearray(width * 3), 0
    pixels = bytearray()
    for _ in range(height):
        filter_type = raw[position]
        row = bytearray(raw[position + 1:position + 1 + stride])
        position += 1 + stride
        for i in range(stride):
            left = row[i - 3] if i >= 3 else 0
            above = previous[i]
            if filter_type == 1:
                row[i] = (row[i] + left) & 0xFF
            elif filter_type == 2:
                row[i] = (row[i] + above) & 0xFF
            elif filter_type == 3:
                row[i] = (row[i] + (left + above) // 2) & 0xFF
            elif filter_type == 4:
                upper_left = previous[i - 3] if i >= 3 else 0
                p = left + above - upper_left
                pa, pb, pc = abs(p - left), abs(p - above), abs(p - upper_left)
                row[i] = (row[i] + (left if pa <= pb and pa <= pc else above if pb <= pc else upper_left)) & 0xFF
            elif filter_type != 0:
                raise RuntimeError(f"unknown PNG filter {filter_type}")
        pixels.extend(row)
        previous = row
    return pixels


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
            # Buttons highlight under the pointer, so park it clear of them before comparing pixels.
            command("xdotool", "mousemove", "--window", window, "4", "4")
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
    parser.add_argument("--keep", type=Path, help="write the screenshots and the app's output here")
    args = parser.parse_args()
    if args.keep:
        args.keep.mkdir(parents=True, exist_ok=True)
        print(json.dumps(exercise(args.binary.resolve(), args.keep.resolve()), indent=2))
    else:
        with tempfile.TemporaryDirectory(prefix="todo-") as out:
            print(json.dumps(exercise(args.binary.resolve(), Path(out)), indent=2))
