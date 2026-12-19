"""Run native host tests against explicitly selected neojac release libraries.

This fast Linux test compiles only the host. The caller supplies the dependency
artifacts from a prior release build. It records their hashes and does not
independently establish which upstream revision produced those artifacts.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
EXTENSIONS = ("reactor.rs", "async_window.rs", "multiple_interests.rs", "context_adapter.rs", "event_adapter.rs", "event_adapter_tests.rs", "bench_host.rs",
              "generated_exports/exports.rs", "window_config.rs", "window_config_tests.rs",
              "runtime_controls.rs", "controls_test.rs", "window_services.rs",
              "window_services_tests.rs", "editor_adapter.rs", "chord_adapter.rs",
              "chord_adapter_tests.rs")


def digest(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("rune", "rune-kit", "store", "sysroot", "xkb"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--window", action="store_true", help="also open a native Rust window on Xvfb")
    args = parser.parse_args()
    base = args.store.resolve() / "content"
    paths = sorted({p.parent for p in base.glob("*/*/*") if p.suffix in {".rlib", ".rmeta", ".so"}})
    libs = {"rune": args.rune.resolve(), "rune_kit": args.rune_kit.resolve()}
    for name, file in libs.items():
        if file.parent not in paths or not file.match(f"lib{name}-*.rlib"):
            raise ValueError(f"expected a cached {name} rlib")
    inputs = [ROOT / f for f in EXTENSIONS] + sorted((ROOT / "desktop/src").glob("*.rs"))
    inputs.append(Path(__file__).resolve())
    smoke = ROOT / "native_window_smoke.rs"
    if args.window:
        inputs.append(smoke)
    report = {"compiler": subprocess.check_output(["neojac", "rustc", "--version"], text=True).strip(),
              "sha256": {str(src.relative_to(ROOT)): digest(src) for src in inputs},
              "dependencies": {lib.name: digest(lib) for lib in libs.values()},
              "scope": "Native host tests with existing Linux dependencies. No Jac code generation."}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp)
        shutil.copytree(ROOT / "desktop/src", stage / "src")
        source = stage / "src/lib.rs"
        with source.open("ab") as host:
            for name in EXTENSIONS:
                host.write(b"\n" + (ROOT / name).read_bytes())
        report["combined_sha256"] = digest(source)
        binary = stage / "tests"
        command = ["neojac", "rustc", "--target", "x86_64-unknown-linux-gnu", "--edition", "2024",
                   "--sysroot", args.sysroot.resolve(), "--crate-name", "native_suite", "--test",
                   "-C", "debuginfo=0", "-C", "linker=cc", f"-Lnative={args.xkb.resolve()}",
                   "--cfg", 'feature="proof-counters"', "--cfg", 'feature="view-outcomes"']
        for name, file in libs.items():
            command.extend(["--extern", f"{name}={file}"])
        command.extend(f"-Ldependency={path}" for path in paths)
        subprocess.run([*command, source, "-o", binary], check=True, timeout=180)
        report["binary"] = digest(binary)
        run = subprocess.run([binary, "--test-threads=1"], text=True, capture_output=True,
                             timeout=60, check=True)
        passed = re.findall(r"^test (\S+) \.\.\. ok$", run.stdout, re.M)
        names = [name.split("::")[-1] for name in passed]
        expected = [name for path in inputs if path.suffix == ".rs"
                    for name in re.findall(r"#\[test\]\s*fn (\w+)\(", path.read_text())]
        if sorted(names) != sorted(expected) or not expected or run.stderr:
            raise RuntimeError((run.stdout, run.stderr))
        report["passed"] = sorted(passed)
        if args.window:
            command[command.index("--test")] = "--crate-type=bin"
            with source.open("ab") as host:
                host.write(b"\n" + smoke.read_bytes())
            program = stage / "window"
            subprocess.run([*command, source, "-o", program], check=True, timeout=180)
            observations = []
            for _ in range(3):
                run = subprocess.run(["xvfb-run", "-a", program], text=True, capture_output=True,
                                     timeout=20, check=True)
                match = re.fullmatch(r"commits=3 polls=(\d+)\n", run.stdout)
                # This private display has no external input. Continuous 16 ms ticks
                # would add at least fifteen polls during the socket wait alone.
                if (not match or not 4 <= int(match[1]) <= 14
                        or "panic" in run.stderr.lower() or "shutdown failed" in run.stderr):
                    raise RuntimeError((run.stdout, run.stderr))
                observations.append({"commits": 3, "polls": int(match[1]), "stderr": run.stderr})
            report["window"] = {"binary": digest(program), "source": digest(source), "runs": observations,
                                "scope": "Rust X11, 80 ms timer, Unix socket readiness after 250 ms"}
    print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
