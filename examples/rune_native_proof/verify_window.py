#!/usr/bin/env python3
"""Prove an interactive window: Jac builds the tree, Rune's event loop shows it,
a real X pointer press reaches a retained Jac closure, and the app quits itself.

Needs an X display (the sandbox's :1 works), xdotool, xwininfo and scrot. The
headless baseline in verify.py stays the compiler check; this script adds the
window that a person could see and click.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import time
import zlib
from pathlib import Path

from verify import cargo_home_with_patches

WINDOW_TITLE = "Jac/Rune native window"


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


def png_colors(path):
    """Distinct 8-bit RGB colours in a non-interlaced PNG, as scrot writes."""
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
    colors = set()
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
        colors.update(bytes(row[i:i + 3]) for i in range(0, stride, 3))
        previous = row
    return colors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--neojac", default="neojac")
    parser.add_argument("--xkb-lib-dir", help="directory holding the neojac-built libxkbcommon.a")
    parser.add_argument("--timeout", type=int, default=900)
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    artifacts = root / "artifacts"
    artifacts.mkdir(exist_ok=True)
    report = {
        "scope": "interactive Jac window on Rune's own event loop",
        "status": "failed",
        "display": os.environ.get("DISPLAY"),
        "commands": [],
    }

    def run(name, argv, env=None):
        result = subprocess.run(
            argv, cwd=root, capture_output=True, text=True,
            timeout=args.timeout, env={**os.environ, **(env or {})},
        )
        (artifacts / (name + ".stdout")).write_text(result.stdout)
        (artifacts / (name + ".stderr")).write_text(result.stderr)
        report["commands"].append({"name": name, "argv": argv, "exit_code": result.returncode})
        if result.returncode:
            raise RuntimeError(f"{name} failed ({result.returncode}); see artifacts/{name}.stderr")
        return result.stdout

    proc = None
    try:
        # No desktop means the gate could not run: blocked, never passed.
        if not os.environ.get("DISPLAY"):
            report["status"] = "blocked"
            raise RuntimeError("DISPLAY is required for the interactive window gate")
        for tool in ("xdotool", "xwininfo", "scrot"):
            if shutil.which(tool) is None:
                report["status"] = "blocked"
                raise RuntimeError(f"{tool} is required for the interactive window gate")
        neojac = shutil.which(args.neojac)
        if neojac is None:
            raise RuntimeError(f"neojac not found: {args.neojac}")
        env = {"CARGO_HOME": str(cargo_home_with_patches(root, artifacts))}
        if args.xkb_lib_dir:
            env["RUNE_PROBE_XKB_LIB_DIR"] = str(Path(args.xkb_lib_dir).resolve())
        elif not os.environ.get("RUNE_PROBE_XKB_LIB_DIR"):
            raise RuntimeError("pass --xkb-lib-dir or export RUNE_PROBE_XKB_LIB_DIR")
        binary = artifacts / "jac-rune-window"
        run("window-build", [neojac, "build", "window.jac", "-o", str(binary)], env)
        report["binary_sha256"] = hashlib.sha256(binary.read_bytes()).hexdigest()

        started = time.monotonic()
        proc = subprocess.Popen(
            [str(binary)], cwd=root, text=True,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env={**os.environ, "RUNE_GPU_LOG": "1"},
        )
        window = None
        deadline = started + 20
        while time.monotonic() < deadline:
            found = subprocess.run(
                ["xdotool", "search", "--onlyvisible", "--name", WINDOW_TITLE],
                capture_output=True, text=True,
            )
            ids = found.stdout.split()
            if ids:
                window = ids[-1]
                break
            if proc.poll() is not None:
                break
            time.sleep(0.2)
        if window is None:
            out, err = proc.communicate(timeout=10)
            raise RuntimeError(
                f"window did not appear (exit={proc.returncode}); "
                f"stdout={out!r} stderr={err[-500:]!r}"
            )
        report["window_id"] = window
        # The window must belong to the process this script launched, not to any
        # other window that happens to carry the title.
        owner = subprocess.run(
            ["xdotool", "getwindowpid", window], capture_output=True, text=True,
        ).stdout.strip()
        report["window_pid"] = {"launched": proc.pid, "reported": owner or None}
        if not owner:
            raise RuntimeError(f"window {window} reports no owner pid (_NET_WM_PID); it cannot be tied to the launched process")
        if owner != str(proc.pid):
            raise RuntimeError(f"window {window} belongs to pid {owner}, not the launched {proc.pid}")
        report["window_pid"]["checked"] = True

        info = run("window-info", ["xwininfo", "-id", window])
        if "Map State: IsViewable" not in info:
            raise RuntimeError("window is not viewable")
        size = re.search(r"Width: (\d+)\n\s*Height: (\d+)", info)
        if size is None:
            raise RuntimeError("xwininfo did not report a window size")
        width, height = (int(value) for value in size.groups())
        # AppSpec::size is (320, 240); Rune enforces a 420x400 minimum window.
        if width < 320 or height < 240:
            raise RuntimeError(f"window is too small for the tree: {width}x{height}")
        report["window_size"] = [width, height]

        run("window-focus", ["xdotool", "windowfocus", window])
        image = artifacts / "window.png"
        image.unlink(missing_ok=True)
        run("window-screen", ["scrot", "-u", "-o", str(image)])
        if not image.is_file():
            raise RuntimeError("scrot produced no screenshot")
        dimensions = png_dimensions(image)
        if dimensions != (width, height):
            raise RuntimeError(f"screenshot is {dimensions}, expected the {width}x{height} window")
        colors = png_colors(image)
        if len(colors) < 8 or max(max(pixel) for pixel in colors) < 200:
            raise RuntimeError(f"window screenshot looks blank ({len(colors)} colours)")
        report["screenshot"] = {
            "sha256": hashlib.sha256(image.read_bytes()).hexdigest(),
            "dimensions": list(dimensions),
            "distinct_colors": len(colors),
        }

        geometry = run("window-geometry", ["xdotool", "getwindowgeometry", "--shell", window])
        fields = dict(line.split("=", 1) for line in geometry.splitlines() if "=" in line)
        x, y, width, height = (int(fields[name]) for name in ("X", "Y", "WIDTH", "HEIGHT"))
        center = (width // 2, height // 2)
        report["click"] = {"window_origin": [x, y], "window_point": list(center)}
        # `xdotool ... --sync` stalls for seconds on this Xvnc display; the
        # relative move below lands before the next event anyway.
        subprocess.run(
            ["xdotool", "mousemove", "--window", window, str(center[0]), str(center[1])],
            check=True,
        )
        time.sleep(0.3)
        subprocess.run(["xdotool", "click", "1"], check=True)

        out, err = proc.communicate(timeout=30)
        elapsed = time.monotonic() - started
        (artifacts / "window-runtime.stdout").write_text(out)
        (artifacts / "window-runtime.stderr").write_text(err)
        report["commands"].append({"name": "window-run", "argv": [str(binary)], "exit_code": proc.returncode})
        report["runtime_seconds"] = round(elapsed, 2)
        # Rune prints its adapter choice under RUNE_GPU_LOG; record what it said
        # rather than infer a driver. Window backend is X11 here (xwininfo/scrot).
        gpu_lines = [line for line in err.splitlines() if line.startswith("rune: GPU") or line.startswith("rune: no GPU")]
        report["graphics"] = {
            "window_backend": "x11" if not os.environ.get("WAYLAND_DISPLAY") else "wayland-or-xwayland",
            "display": os.environ.get("DISPLAY"),
            "wayland_display": os.environ.get("WAYLAND_DISPLAY"),
            "rune_gpu_log": gpu_lines,
            "vulkan_icds": sorted(p.name for p in Path("/usr/share/vulkan/icd.d").glob("*.json")),
            "dri_devices": sorted(p.name for p in Path("/dev/dri").glob("*")) if Path("/dev/dri").is_dir() else [],
        }
        if not gpu_lines:
            raise RuntimeError("Rune did not report a GPU adapter (or its absence) under RUNE_GPU_LOG")
        if proc.returncode != 0:
            raise RuntimeError(f"window program exited {proc.returncode}: {err[-500:]}")
        lines = out.splitlines()
        if not any(line.startswith("window_open baseline=") for line in lines):
            raise RuntimeError(f"missing window_open in window stdout: {lines}")
        press = next((line for line in lines if line.startswith("jac_press=1 ")), None)
        if press is None:
            raise RuntimeError(f"missing jac_press=1 in window stdout: {lines}")
        closed = next((line for line in lines if line.startswith("window_closed hits=1 ")), None)
        if closed is None:
            raise RuntimeError(f"missing window_closed hits=1 in window stdout: {lines}")
        during = int(re.search(r"during=(\d+)", press).group(1))
        if during <= 0:
            raise RuntimeError("worker did not progress during Rune's event loop")
        report["foreign_wait"] = {"press_during": during, "closed": closed}
        turns = re.search(r"window_turns enters=(\d+) leaves=(\d+) depth=(\d+)", out)
        if turns is None or int(turns.group(1)) <= 0 or turns.group(1) != turns.group(2) or turns.group(3) != "0":
            raise RuntimeError(f"Rune's turn_scope hook did not balance: {turns and turns.group(0)}")
        drain = re.search(r"window_turn_drain result=77 turn_drained=1 poll_drained=0 run=1 on_owner=1\n", out)
        if drain is None:
            raise RuntimeError(f"turn-hook drain marker missing in window stdout: {lines}")
        report["turn_drain"] = drain.group(0).strip()
        report["turn_scope"] = {"enters": int(turns.group(1)), "leaves": int(turns.group(2))}
        if elapsed > 15:
            raise RuntimeError(f"window did not quit itself promptly ({elapsed:.1f} s)")
        report["runtime_stdout"] = lines
        report["status"] = "passed"
    except (RuntimeError, OSError, ValueError, subprocess.TimeoutExpired) as error:
        report["error"] = str(error)
        if proc is not None and proc.poll() is None:
            proc.kill()
            proc.communicate()
    finally:
        (artifacts / "window-report.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))
    return {"passed": 0, "blocked": 2}.get(report["status"], 1)


if __name__ == "__main__":
    raise SystemExit(main())
