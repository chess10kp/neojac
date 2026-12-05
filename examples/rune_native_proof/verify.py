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
    report = {"scope": "bounded native linking and retained callback proof", "status": "failed", "commands": []}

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
        env = {"CARGO_HOME": str(cargo_home_with_patches(root, artifacts))}
        rust = run("rust-reference", [neojac, "cargo", "run", "--locked", "--manifest-path", "native/Cargo.toml"], env)
        executable = artifacts / "jac-rune-baseline"
        run("jac-build", [neojac, "build", "main.jac", "-o", str(executable)], env)
        jac = run("jac-reference", [str(executable)])
        if rust != jac or "native_baseline_passed callback=42" not in jac:
            raise RuntimeError("Jac/Rust layout or callback evidence differs")
        dependencies = run("elf-dependencies", ["readelf", "-d", str(executable)])
        if "librune_actual_probe" in dependencies:
            raise RuntimeError("Executable depends on the historical shared-library probe")
        ownership_exe = artifacts / "jac-rune-ownership"
        run("ownership-build", [neojac, "build", "ownership.jac", "-o", str(ownership_exe)], env)
        ownership = run("ownership", [str(ownership_exe)])
        if ownership.strip() != "ownership_baseline_passed registrations=8 releases=8 late_rejected=8":
            raise RuntimeError("Retained ownership trace did not match")

        facade_exe = artifacts / "jac-rune-tree"
        run("tree-build", [neojac, "build", "tree.jac", "-o", str(facade_exe)], env)
        facade_tree = run("tree", [str(facade_exe)])
        direct_exe = artifacts / "jac-rune-direct-tree"
        run("direct-build", [neojac, "build", "direct_tree.jac", "-o", str(direct_exe)], env)
        direct_tree = run("direct-tree", [str(direct_exe)])
        if direct_tree != facade_tree or direct_tree.strip() != "center=(60, 48.25)":
            raise RuntimeError(
                f"Direct El builders differ from the facade tree: {direct_tree!r} vs {facade_tree!r}"
            )
        report["direct_tree"] = direct_tree.strip()

        foreign_exe = artifacts / "jac-rune-foreign-wait"
        run("foreign-build", [neojac, "build", "foreign_wait.jac", "-o", str(foreign_exe)], env)
        foreign = run("foreign-wait", [str(foreign_exe)])
        match = re.search(r"^foreign_wait_passed frames=(\d+) ticks_during=(\d+)$", foreign.strip(), re.M)
        if match is None or int(match.group(2)) <= 0:
            raise RuntimeError(f"Worker did not progress during the Rune wait: {foreign!r}")
        report["foreign_wait"] = {
            "frames": int(match.group(1)),
            "ticks_during": int(match.group(2)),
        }

        release_exe = artifacts / "jac-rune-release"
        run("release-build", [neojac, "build", "main.jac", "-o", str(release_exe), "--release"], env)
        release = run("release-reference", [str(release_exe)])
        if release != jac:
            raise RuntimeError("Release executable differs from the development build")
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
