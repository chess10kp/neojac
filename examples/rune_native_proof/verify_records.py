"""Build and run the standalone Jac record state proof."""
import json
from pathlib import Path
import subprocess
import tempfile

from standalone_sources import stage_sources

TRACE = ["record snapshots, reducers and lifetime passed"]


def main():
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip()}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp)
        checked_hashes = stage_sources(stage, "component_records.jac",
                                       ["native_ui", "native_records"], __file__)
        binary = stage / "records"
        subprocess.run(["neojac", "build", "component_records.jac", "-o", binary],
                       cwd=stage, timeout=180, check=True)
        result = subprocess.run([binary], cwd=stage, timeout=10, text=True, capture_output=True)
        if result.returncode or result.stderr or result.stdout.splitlines() != TRACE:
            raise RuntimeError((result.returncode, result.stdout, result.stderr))
        report["debug"] = result.stdout.splitlines()
        report["sha256"] = checked_hashes()
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
