#!/usr/bin/env python3
"""Verify the native linking baseline; does not certify all #90 gates."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import struct
import tomllib
import zlib


def cargo_home_with_patches(root: Path, artifacts: Path) -> Path:
    """A Cargo home whose config carries the module's Rune patches.

    neojac builds a Rust module under a generated root crate, and cargo reads
    `[patch]` only at a workspace root, so the table in native/Cargo.toml is
    ignored (neojac #174). The same table in $CARGO_HOME/config.toml is read.
    """
    home = artifacts / "cargo-home"
    home.mkdir(parents=True, exist_ok=True)
    real = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")).resolve()
    for name in ("registry", "git"):
        link = home / name
        if not link.exists() and (real / name).exists():
            link.symlink_to(real / name, target_is_directory=True)
    manifest = tomllib.loads((root / "native/Cargo.toml").read_text())
    lines = ["[patch.crates-io]"]
    for name, spec in manifest.get("patch", {}).get("crates-io", {}).items():
        if "git" in spec:
            lines.append(f'{name} = {{ git = "{spec["git"]}", rev = "{spec["rev"]}" }}')
        elif "path" in spec:
            lines.append(f'{name} = {{ path = "{spec["path"]}" }}')
    (home / "config.toml").write_text("\n".join(lines) + "\n")
    return home


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--neojac", default="neojac")
    parser.add_argument("--snapshot", action="store_true")
    parser.add_argument("--timeout", type=int, default=1800)
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    artifacts = root / "artifacts"
    artifacts.mkdir(exist_ok=True)
    report = {"scope": "native linking, direct builders, foreign wait, retained ownership and release proof", "status": "failed", "commands": []}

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

    try:
        neojac = shutil.which(args.neojac)
        if neojac is None:
            raise RuntimeError(f"neojac not found: {args.neojac}")
        if not Path(os.environ.get("RUNE_PROBE_XKB_LIB_DIR", "") , "libxkbcommon.a").is_file():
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
        rust = run("rust-reference", [neojac, "cargo", "run", "--locked", "--manifest-path", "native/Cargo.toml"], env)
        executable = artifacts / "jac-rune-baseline"
        # A build that exits 0 without writing its output must not reuse an old binary.
        executable.unlink(missing_ok=True)
        run("jac-build", [neojac, "build", "main.jac", "-o", str(executable)], env)
        if not executable.is_file():
            raise RuntimeError("jac-build produced no executable")
        jac = run("jac-reference", [str(executable)])
        if rust != jac or "native_baseline_passed callback=42" not in jac:
            raise RuntimeError("Jac/Rust layout or callback evidence differs")
        dependencies = run("elf-dependencies", ["readelf", "-d", str(executable)])
        if "librune_actual_probe" in dependencies:
            raise RuntimeError("Executable depends on the historical shared-library probe")
        gates_exe = artifacts / "jac-rune-all-gates"
        gates_exe.unlink(missing_ok=True)
        run("gates-build", [neojac, "build", "all_gates.jac", "-o", str(gates_exe)], env)
        if not gates_exe.is_file():
            raise RuntimeError("gates-build produced no executable")
        gates = run("gates", [str(gates_exe)])
        lines = gates.strip().splitlines()
        facade = next((line for line in lines if line.startswith("facade_")), None)
        direct = next((line for line in lines if line.startswith("direct_")), None)
        if facade != "facade_center=(60, 48.25)" or direct != "direct_center=(60, 48.25)":
            raise RuntimeError(f"Facade/direct tree layout differs: {lines}")
        report["direct_tree"] = direct.removeprefix("direct_")
        switch = next((line for line in lines if line.startswith("switch_")), None)
        if switch != "switch_center=(160, 120)":
            raise RuntimeError(f"Jac-built rune-kit Switch center differs: {lines}")
        report["switch_tree"] = switch.removeprefix("switch_")
        themed = next((line for line in lines if line.startswith("themed_tree_parity_passed ")), None)
        themed_match = None if themed is None else re.fullmatch(
            r"themed_tree_parity_passed json_bytes=(\d+) (bg=#[0-9a-f]{8} text=#[0-9a-f]{8} accent=#[0-9a-f]{8})",
            themed,
        )
        if themed_match is None or int(themed_match.group(1)) <= 0:
            raise RuntimeError(f"Jac/Rust themed tree parity marker missing or malformed: {lines}")
        report["themed_tree"] = {"json_bytes": int(themed_match.group(1)), "tokens": themed_match.group(2)}
        for expected in (
            "ownership_baseline_passed registrations=8 releases=8 late_rejected=8",
            "ownership_replacement_passed replacement=1 exception=1 late=1",
            "ownership_reentry_passed self_close_rejected=1 releases=1 roots=0 registrations=0 in_flight=0",
            "ownership_nested_passed depth=2 callbacks=2 releases=2 roots=0 registrations=0 in_flight=0",
            "ownership_tokens_passed clones=14 final_drops=14",
        ):
            if expected not in lines:
                raise RuntimeError(f"Retained ownership trace did not match: {lines}")
        foreign = next((line for line in lines if line.startswith("foreign_wait_passed ")), None)
        match = None if foreign is None else re.search(r"frames=(\d+) ticks_during=(\d+)$", foreign)
        if match is None or int(match.group(2)) <= 0:
            raise RuntimeError(f"Worker did not progress during the Rune wait: {lines}")
        report["foreign_wait"] = {
            "frames": int(match.group(1)),
            "ticks_during": int(match.group(2)),
        }

        nested_exe = artifacts / "jac-rune-nested-wait"
        nested_exe.unlink(missing_ok=True)
        run("nested-wait-build", [neojac, "build", "nested_wait.jac", "-o", str(nested_exe)], env)
        if not nested_exe.is_file():
            raise RuntimeError("nested-wait-build produced no executable")
        nested = run("nested-wait", [str(nested_exe)]).splitlines()
        passed = next((line for line in nested if line.startswith("nested_wait_passed ")), "")
        if not re.fullmatch(
            r"nested_wait_passed depth=3 enters=3 leaves=3 pre_callback_ticks>0 inner_ticks>0 blocked_before=[0-2] blocked_after=[0-2]",
            passed,
        ):
            raise RuntimeError(f"Nested wait trace did not match: {nested}")
        errors = "nested_wait_errors_passed contained=1 later_wait_progress=1 closed_handle=-2 replace_closed_released=1 panic_closed=1 depth=0 roots=0 clones=3 final_drops=5"
        if errors not in nested:
            raise RuntimeError(f"Nested wait error trace did not match: {nested}")
        report["nested_wait"] = nested

        release_exe = artifacts / "jac-rune-release"
        release_exe.unlink(missing_ok=True)
        run("release-build", [neojac, "build", "main.jac", "-o", str(release_exe), "--release"], env)
        if not release_exe.is_file():
            raise RuntimeError("release-build produced no executable")
        release = run("release-reference", [str(release_exe)])
        if release != jac or release != rust:
            raise RuntimeError("Release executable differs from the development build or the Rust reference")
        release_dependencies = run("release-dependencies", ["readelf", "-d", str(release_exe)])
        if "libneojac-rust" in release_dependencies:
            raise RuntimeError("Release build still needs a companion neojac library")
        report["release"] = {
            "sha256": hashlib.sha256(release_exe.read_bytes()).hexdigest(),
            "self_contained": True,
        }
        report["executable_sha256"] = hashlib.sha256(executable.read_bytes()).hexdigest()
        report["snapshot"] = "not requested"
        if args.snapshot:
            image = artifacts / "reference.png"
            image.unlink(missing_ok=True)
            run("snapshot", [neojac, "cargo", "run", "--locked", "--manifest-path", "native/Cargo.toml", "--", "--snap", str(image)], env)
            if not image.is_file():
                raise RuntimeError("Snapshot command did not produce a PNG")
            data = image.read_bytes()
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
                crc = struct.unpack(">I", data[end - 4:end])[0]
                if zlib.crc32(kind + payload) != crc:
                    raise RuntimeError("PNG chunk checksum mismatch")
                if kind == b"IHDR":
                    dimensions = struct.unpack(">II", payload[:8])
                if kind == b"IEND":
                    ended = True
                    break
                offset = end
            if not ended or dimensions != (640, 480):
                raise RuntimeError(f"Unexpected snapshot dimensions or incomplete PNG: {dimensions}")
            report["snapshot"] = {"sha256": hashlib.sha256(data).hexdigest(), "dimensions": dimensions}
            # Pixel parity: Rune renders the Jac-built themed tree with the same
            # tooling flag, and the PNG (which contains the fill and text colours,
            # unlike the accessibility JSON) must equal the Rust view's byte for byte.
            snap_exe = artifacts / "jac-rune-snap-tree"
            snap_exe.unlink(missing_ok=True)
            run("snap-tree-build", [neojac, "build", "snap_tree.jac", "-o", str(snap_exe)], env)
            if not snap_exe.is_file():
                raise RuntimeError("snap-tree-build produced no executable")
            jac_image = artifacts / "jac-tree.png"
            jac_image.unlink(missing_ok=True)
            run("snap-tree", [str(snap_exe), "--snap", str(jac_image)])
            if not jac_image.is_file() or jac_image.read_bytes() != data:
                raise RuntimeError("Jac-built tree renders different pixels than the Rust view")
            report["pixel_parity"] = {"sha256": hashlib.sha256(data).hexdigest(), "identical": True}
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
    return int(report["status"] != "passed")


if __name__ == "__main__":
    raise SystemExit(main())
