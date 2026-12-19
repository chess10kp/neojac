#!/usr/bin/env python3
"""Verify the native Jac/Rune proof, one gate group at a time.

Modes: `headless` (tree parity, one Rune graph, release build, pixels with
`--reference`, implied by `all`; the structural report always runs), `ownership` (retained callbacks, foreign-thread requests, late work, the pointer-press
handler), `worker-progress` (worker progress during foreign waits, nested
waits), `window` (the interactive window, `verify_window.py`) and `all`. Every
mode first builds the Rust reference and the baseline Jac executable and checks
that they match. Exit 0 passed, 1 failed, 2 blocked (no desktop for `window`);
a blocked gate is never reported as passed.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import struct
import sys
import tomllib
import zlib

MODES = ("all", "headless", "ownership", "worker-progress", "window")
# Layout centres are compared as numbers within this many points.
TOLERANCE = 0.01


def cargo_home_with_patches(root: Path, artifacts: Path) -> Path:
    """A Cargo home whose config carries the module's Rune patches.

    neojac builds a Rust module under a generated root crate, and cargo reads
    `[patch]` only at a workspace root, so the table in desktop/Cargo.toml is
    ignored (neojac #174). The same table in $CARGO_HOME/config.toml is read.
    """
    home = artifacts / "cargo-home"
    home.mkdir(parents=True, exist_ok=True)
    real = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")).resolve()
    for name in ("registry", "git"):
        link = home / name
        if not link.exists() and (real / name).exists():
            link.symlink_to(real / name, target_is_directory=True)
    manifest = tomllib.loads((root / "desktop/Cargo.toml").read_text())
    lines = ["[patch.crates-io]"]
    for name, spec in manifest.get("patch", {}).get("crates-io", {}).items():
        if "git" in spec:
            lines.append(f'{name} = {{ git = "{spec["git"]}", rev = "{spec["rev"]}" }}')
        elif "path" in spec:
            lines.append(f'{name} = {{ path = "{spec["path"]}" }}')
    (home / "config.toml").write_text("\n".join(lines) + "\n")
    return home


def png_dimensions(data):
    """Validates a PNG's chunks and returns (width, height)."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise RuntimeError("Snapshot is not a PNG")
    offset, dimensions, ended = 8, None, False
    while offset + 12 <= len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + length]
        end = offset + 12 + length
        if end > len(data):
            raise RuntimeError("Truncated PNG chunk")
        if zlib.crc32(kind + payload) != struct.unpack(">I", data[end - 4:end])[0]:
            raise RuntimeError("PNG chunk checksum mismatch")
        if kind == b"IHDR":
            dimensions = struct.unpack(">II", payload[:8])
        if kind == b"IEND":
            ended = True
            break
        offset = end
    if not ended or dimensions is None:
        raise RuntimeError("Incomplete PNG")
    return dimensions


def line_with(lines, prefix):
    return next((line for line in lines if line.startswith(prefix)), None)


def center_near(line, prefix, expected):
    """True when `<prefix>center=(x, y)` is within TOLERANCE of expected."""
    match = None if line is None else re.fullmatch(prefix + r"center=\(([-\d.]+), ([-\d.]+)\)", line)
    return match is not None and all(
        abs(float(got) - want) <= TOLERANCE for got, want in zip(match.groups(), expected)
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--neojac", default="neojac")
    parser.add_argument("--mode", choices=MODES, default="all")
    parser.add_argument("--reference", "--snapshot", dest="reference", action="store_true",
                        help="headless: also render and compare the reference PNGs (slow: a Rust render and a Jac render); implied by --mode all")
    parser.add_argument("--timeout", type=int, default=1800)
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    artifacts = root / "artifacts"
    artifacts.mkdir(exist_ok=True)
    report = {
        "scope": "native Jac/Rune proof",
        "mode": args.mode,
        "status": "failed",
        "gates": {},
        "commands": [],
    }

    def wants(group):
        return args.mode in ("all", group)

    def run(name, command, env=None):
        result = subprocess.run(
            command, cwd=root, capture_output=True, text=True, timeout=args.timeout,
            env={**os.environ, **(env or {})},
        )
        (artifacts / (name + ".stdout")).write_text(result.stdout)
        (artifacts / (name + ".stderr")).write_text(result.stderr)
        report["commands"].append({"name": name, "argv": command, "exit_code": result.returncode})
        if result.returncode:
            error_path = artifacts / (name + ".stderr")
            raise RuntimeError(f"{name} failed ({result.returncode}); see {error_path}")
        return result.stdout

    def program(name, source, release=False, extra=()):
        """Builds a Jac program from scratch and runs it; returns (executable, stdout)."""
        suffix = "-release" if release else ""
        exe = artifacts / f"jac-rune-{name}{suffix}"
        # A build that exits 0 without writing its output must not reuse an old binary.
        exe.unlink(missing_ok=True)
        flags = ["--release"] if release else []
        run(f"{name}{suffix}-build", [neojac, "build", source, "-o", str(exe), *flags], env)
        if not exe.is_file():
            raise RuntimeError(f"{name}{suffix}-build produced no executable")
        return exe, run(f"{name}{suffix}", [str(exe), *extra])

    def expect_lines(lines, expected, what):
        for line in expected:
            if line not in lines:
                raise RuntimeError(f"{what} trace did not match: missing {line!r} in {lines}")

    try:
        neojac = shutil.which(args.neojac)
        if neojac is None:
            raise RuntimeError(f"neojac not found: {args.neojac}")
        if not Path(os.environ.get("RUNE_PROBE_XKB_LIB_DIR", ""), "libxkbcommon.a").is_file():
            raise RuntimeError("RUNE_PROBE_XKB_LIB_DIR must contain neojac-built libxkbcommon.a")
        version = run("version", [neojac, "version"]).strip()
        report["compiler"] = version
        pins = json.loads((root / "inputs.json").read_text())["compiler"]
        if pins["version"] not in version or pins["build"] not in version:
            raise RuntimeError(f"Unexpected compiler: {version}; update pairing evidence explicitly")
        digest = hashlib.sha256(Path(neojac).resolve().read_bytes()).hexdigest()
        if digest != pins["linux_x86_64_sha256"]:
            raise RuntimeError(f"neojac binary digest {digest} differs from the pinned inputs.json digest")
        report["compiler_sha256"] = digest
        env = {"CARGO_HOME": str(cargo_home_with_patches(root, artifacts))}

        # Every mode: the Rust reference, and the Jac executable that must match it.
        rust = run("rust-reference", [neojac, "cargo", "run", "--locked", "--manifest-path", "desktop/Cargo.toml"], env)
        executable, jac = program("baseline", "main.jac")
        if rust != jac or "native_baseline_passed callback=42" not in jac:
            raise RuntimeError("Jac/Rust layout or callback evidence differs")
        if "librune_actual_probe" in run("baseline-elf", ["readelf", "-d", str(executable)]):
            raise RuntimeError("Executable depends on the historical shared-library probe")
        report["executable_sha256"] = hashlib.sha256(executable.read_bytes()).hexdigest()

        # One Rune: the lock may hold exactly one version of each Rune crate.
        locked = re.findall(r'name = "(rune(?:-kit)?)"\nversion = "([^"]+)"', (root / "desktop" / "Cargo.lock").read_text())
        if sorted(name for name, _ in locked) != ["rune", "rune-kit"]:
            raise RuntimeError(f"Cargo.lock holds duplicate or missing Rune crates: {locked}")
        report["rune_crates"] = dict(locked)

        gates_lines = []
        if wants("headless") or wants("worker-progress"):
            _, gates = program("gates", "all_gates.jac")
            gates_lines = gates.strip().splitlines()

        if wants("headless"):
            facade = line_with(gates_lines, "facade_")
            direct = line_with(gates_lines, "direct_")
            switch = line_with(gates_lines, "switch_")
            if not center_near(facade, "facade_", (60, 48.25)) or not center_near(direct, "direct_", (60, 48.25)):
                raise RuntimeError(f"Facade/direct tree layout differs: {gates_lines}")
            if not center_near(switch, "switch_", (160, 120)):
                raise RuntimeError(f"Jac-built rune-kit Switch center differs: {gates_lines}")
            report["direct_tree"] = direct.removeprefix("direct_")
            report["switch_tree"] = switch.removeprefix("switch_")
            themed = line_with(gates_lines, "themed_tree_parity_passed ")
            themed_match = None if themed is None else re.fullmatch(
                r"themed_tree_parity_passed json_bytes=(\d+) (bg=#[0-9a-f]{8} text=#[0-9a-f]{8} accent=#[0-9a-f]{8})",
                themed,
            )
            if themed_match is None or int(themed_match.group(1)) <= 0:
                raise RuntimeError(f"Jac/Rust themed tree parity marker missing or malformed: {gates_lines}")
            report["themed_tree"] = {"json_bytes": int(themed_match.group(1)), "tokens": themed_match.group(2)}

            # The release profile: the baseline must match the dev build and the Rust
            # reference, and the gates must match the development gates.
            release_exe, release = program("baseline", "main.jac", release=True)
            if release != jac or release != rust:
                raise RuntimeError("Release executable differs from the development build or the Rust reference")
            if "libneojac-rust" in run("release-elf", ["readelf", "-d", str(release_exe)]):
                raise RuntimeError("Release build still needs a companion neojac library")
            _, release_gates = program("gates", "all_gates.jac", release=True)
            timing = "foreign_wait_"  # the worker line varies with timing
            if [l for l in gates_lines if not l.startswith(timing)] != [
                l for l in release_gates.strip().splitlines() if not l.startswith(timing)
            ]:
                raise RuntimeError(f"Release gates differ from the development gates: {release_gates}")
            report["release"] = {"sha256": hashlib.sha256(release_exe.read_bytes()).hexdigest(), "self_contained": True}
            report["snapshot"] = "not requested (pass --reference, or use --mode all)"
            if args.reference or args.mode == "all":
                reference = artifacts / "reference.png"
                reference.unlink(missing_ok=True)
                run("snapshot", [neojac, "cargo", "run", "--locked", "--manifest-path", "desktop/Cargo.toml", "--", "--snap", str(reference)], env)
                if not reference.is_file():
                    raise RuntimeError("Snapshot command did not produce a PNG")
                data = reference.read_bytes()
                dimensions = png_dimensions(data)
                if dimensions != (640, 480):
                    raise RuntimeError(f"Unexpected snapshot dimensions: {dimensions}")
                report["snapshot"] = {"sha256": hashlib.sha256(data).hexdigest(), "dimensions": dimensions}
                # Pixel parity: Rune renders the Jac-built themed tree with the same flag,
                # and the PNG (which contains the fill and text colours, unlike the
                # accessibility JSON) must equal the Rust view's byte for byte.
                snap_exe = artifacts / "jac-rune-snap_tree"
                snap_exe.unlink(missing_ok=True)
                run("snap_tree-build", [neojac, "build", "snap_tree.jac", "-o", str(snap_exe)], env)
                jac_image = artifacts / "jac-tree.png"
                jac_image.unlink(missing_ok=True)
                run("snap_tree", [str(snap_exe), "--snap", str(jac_image)])
                if not jac_image.is_file() or jac_image.read_bytes() != data:
                    raise RuntimeError("Jac-built tree renders different pixels than the Rust view")
                report["pixel_parity"] = {"sha256": hashlib.sha256(data).hexdigest(), "identical": True}
            report["gates"]["headless"] = "passed"

        if wants("worker-progress"):
            foreign = line_with(gates_lines, "foreign_wait_passed ")
            match = None if foreign is None else re.search(r"frames=(\d+) ticks_during=(\d+)$", foreign)
            if match is None or int(match.group(2)) < 5:
                raise RuntimeError(f"Worker did not progress during the Rune wait: {gates_lines}")
            report["foreign_wait"] = {"frames": int(match.group(1)), "ticks_during": int(match.group(2))}
            _, nested = program("nested_wait", "nested_wait.jac")
            nested = nested.splitlines()
            passed = line_with(nested, "nested_wait_passed ")
            if passed is None or not re.fullmatch(
                r"nested_wait_passed depth=3 enters=3 leaves=3 pre_callback_ticks>0 inner_ticks>0 blocked_before=[0-2] blocked_after=[0-2]",
                passed,
            ):
                raise RuntimeError(f"Nested wait trace did not match: {nested}")
            expect_lines(nested, [
                "nested_wait_errors_passed contained=1 later_wait_progress=1 closed_handle=-2 replace_closed_released=1 panic_closed=1 depth=0 roots=0 clones=3 final_drops=5",
            ], "Nested wait error")
            report["nested_wait"] = nested
            _, timeout_out = program("pump_timeout", "pump_timeout.jac")
            expect_lines(timeout_out.splitlines(), [
                "pump_timeout_passed result=-1 bounded=1 reachable_frames>0",
            ], "Pump timeout")
            report["pump_timeout"] = "passed"
            report["gates"]["worker-progress"] = "passed"

        if wants("ownership"):
            _, owned = program("ownership", "ownership.jac")
            expect_lines(owned.splitlines(), [
                "ownership_baseline_passed registrations=8 releases=8 late_rejected=8",
                "ownership_replacement_passed replacement=1 exception=1 late=1",
                "ownership_reentry_passed self_close_deferred=1 releases=1 roots=0 registrations=0 in_flight=0",
                "ownership_nested_passed depth=2 callbacks=2 releases=2 roots=0 registrations=0 in_flight=0",
                "ownership_tokens_passed clones=14 final_drops=14",
            ], "Retained ownership")
            _, foreign = program("foreign_thread", "foreign_thread.jac")
            expect_lines(foreign.splitlines(), [
                "foreign_thread_marshalled_passed click=1 replace=1 close=1 on_owner_only=1",
                "foreign_thread_timeout_passed click=-5 close=-5 replace=-5 withdrawn=3 replacement_queued=1 registration_intact=1",
                "foreign_thread_exception_passed click_raised=1 drain_raised=1 foreign_result=0 close=0 registrations=0",
                "foreign_thread_shutdown_passed unowned=-2 queued=-3 late=-3 roots=0 registrations=0 pending=0 in_flight=0",
            ], "Foreign thread")
            _, flow = program("foreign_flow", "foreign_flow.jac")
            expect_lines(flow.splitlines(), [
                "foreign_flow_passed click=7 replace=new close=0 stale=-2 on_owner_only=1 submitted=3 run=3 released=2",
            ], "Foreign flow")
            _, second = program("second_panic", "second_panic.jac")
            expect_lines(second.splitlines(), [
                "second_panic_observed no_abort=1 panic_release_raised='release raised' panic_call_result=-99 two_exceptions_surfaced='handler raised' second_release_body_ran=0 roots=0 registrations=0 in_flight=0",
            ], "Second panic")
            # A second Rust panic inside a Rust Drop during unwinding: Rust aborts
            # (panic in cleanup) even inside catch_unwind. Run in a child process.
            child = subprocess.run(
                [neojac, "cargo", "run", "--locked", "--manifest-path", "desktop/Cargo.toml", "--", "--double-drop-panic"],
                cwd=root, capture_output=True, text=True, timeout=args.timeout, env={**os.environ, **env},
            )
            (artifacts / "double_drop_panic.stdout").write_text(child.stdout)
            (artifacts / "double_drop_panic.stderr").write_text(child.stderr)
            if (
                child.returncode not in (134, -6)
                or "double_drop_panic_start" not in child.stderr
                or "first panic, unwinding" not in child.stderr
                or "second panic, inside a Drop during unwinding" not in child.stderr
                or "panic in a destructor during cleanup" not in child.stderr
                or "thread caused non-unwinding panic. aborting." not in child.stderr
                or "double_drop_panic_returned" in child.stdout
            ):
                raise RuntimeError(f"Double-panic-in-Drop child did not abort as observed: rc={child.returncode} {child.stderr[-600:]}")
            print(f"double_drop_panic_observed abort=1 exit={child.returncode} contained_by_catch_unwind=0 first_panic_reported=1 destructor_panic_reported=1")
            _, late = program("late_work", "late_work.jac")
            expect_lines(late.splitlines(), [
                "late_work_passed stale_rejected=1 replace_in_handler=1 callback_errors=1 foreign_thread_queued=1 drained=1 roots=0 registrations=0 in_flight=0",
            ], "Late work")
            _, down = program("shutdown", "shutdown.jac")
            expect_lines(down.splitlines(), [
                "shutdown_passed refused_busy=1 released=3 late_click=-3 late_replace=-3 late_open=-3 late_close=-3 repeat=0 owned_elsewhere=-6 worker_stale_deferred=1 worker_late_deferred=1 late_submit_drained=1 closed_submit_queued=1 roots=0 registrations=0 pending=0 in_flight=0",
            ], "Shutdown")
            _, retained = program("retained", "retained.jac")
            if "center=(160, 120) first=42 second=43" not in retained:
                raise RuntimeError(f"Retained press trace did not match: {retained}")
            report["retained"] = retained.strip()
            report["gates"]["ownership"] = "passed"

        if wants("window"):
            window = subprocess.run(
                [sys.executable, str(root / "verify_window.py"), "--neojac", args.neojac, "--timeout", str(args.timeout)],
                cwd=root, capture_output=True, text=True, env={**os.environ, **env},
            )
            (artifacts / "window.stdout").write_text(window.stdout)
            (artifacts / "window.stderr").write_text(window.stderr)
            if window.returncode == 2:
                report["gates"]["window"] = "blocked"
                report["status"] = "blocked"
            elif window.returncode:
                raise RuntimeError(f"window gate failed; see {artifacts / 'window-report.json'}")
            else:
                report["gates"]["window"] = "passed"

        if report["status"] != "blocked":
            report["status"] = "passed"
        report["remaining_gates"] = [
            "module [patch.crates-io] carried by the compiler (#174)",
            "component runtime (after #90)",
        ]
    except (RuntimeError, OSError, ValueError, struct.error, subprocess.TimeoutExpired) as error:
        report["error"] = str(error)
    finally:
        (artifacts / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))
    return {"passed": 0, "blocked": 2}.get(report["status"], 1)


if __name__ == "__main__":
    raise SystemExit(main())
