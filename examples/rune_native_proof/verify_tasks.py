"""Run native structured task effects with a bounded shutdown deadline."""
import json
from pathlib import Path
import subprocess
import tempfile

from standalone_sources import stage_sources


def main():
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip()}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp)
        checked_hashes = stage_sources(stage, "component_tasks.jac",
                                       ["native_ui", "native_tasks"], __file__)
        for profile in ("debug", "release"):
            flags = ["--release"] if profile == "release" else []
            subprocess.run(["neojac", "build", *flags, "component_tasks.jac", "-o", profile],
                           cwd=stage, timeout=180, check=True)
            result = subprocess.run([stage / profile], cwd=stage, capture_output=True,
                                    text=True, timeout=10, check=True)
            if result.stderr or result.stdout.splitlines() != [
                "['start A', 'update A', 'stop A', 'start B', 'stop B', 'start C', 'stop C']"
            ]:
                raise RuntimeError((result.stdout, result.stderr))
            report[profile] = result.stdout.splitlines()
        report["sha256"] = checked_hashes()
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
