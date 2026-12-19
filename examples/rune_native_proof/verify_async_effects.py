"""Verify component-owned async effects with the native asyncio event loop."""
import json
from pathlib import Path
import subprocess
import tempfile

from standalone_sources import stage_sources, digest

EXPECTED = ["['start a', 'stop a', 'start b', 'stop b', 'start done', 'start final', 'stop final']"] * 2
EXPECTED.append("socket retirement and failed job passed")


def main():
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip()}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp)
        checked_hashes = stage_sources(stage, "component_async_effects.jac",
                                       ["native_ui", "native_asyncio", "native_async_effects"], __file__)
        binary = stage / "async_effects"
        subprocess.run(["neojac", "build", "component_async_effects.jac", "-o", binary],
                       cwd=stage, timeout=180, check=True)
        for _ in range(3):
            run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=10)
            if run.returncode or run.stderr or run.stdout.splitlines() != EXPECTED:
                raise RuntimeError((run.returncode, run.stdout, run.stderr))
        report.update(debug=EXPECTED, runs=3, binary=digest(binary), sha256=checked_hashes())
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
