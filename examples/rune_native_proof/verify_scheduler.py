"""Run native Jac scheduler checks against Linux pipes and a loopback socket."""
import json
from pathlib import Path
import subprocess
import tempfile

from standalone_sources import stage_sources, digest

EXPECTED = ["independent timers passed", "reader replacement passed", "duplex and shutdown passed",
            "job isolation and cancellation passed", "scheduler failure guards passed"]


def main():
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip()}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp)
        checked_hashes = stage_sources(stage, "component_scheduler.jac", ["native_scheduler"], __file__)
        binary = stage / "scheduler"
        subprocess.run(["neojac", "build", "component_scheduler.jac", "-o", binary],
                       cwd=stage, timeout=180, check=True)
        for _ in range(3):
            run = subprocess.run([binary], cwd=stage, text=True, capture_output=True, timeout=10)
            if run.returncode or run.stderr or run.stdout.splitlines() != EXPECTED:
                raise RuntimeError((run.returncode, run.stdout, run.stderr))
        report.update(debug=EXPECTED, runs=3, binary=digest(binary), sha256=checked_hashes())
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
