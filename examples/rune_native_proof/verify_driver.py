"""Check the Jac asyncio driver with a Linux selector and a real pipe.

The standalone driver runs once per root, on its owning asyncio thread.
A publisher builds and submits a candidate synchronously. Install it inline
or later deliver the host decision with resolve_view. Use the driver's task
group exclusively for task_effect. Do not schedule independent work there,
as the group joins its children on exit and the driver cancels only effects.
Use publish_update after awaits, dispatch_input for events
and notify_view after any other writes. The driver coalesces notifications
and sleeps on an Event when idle. A lease admits only cells of its component
and the driver checks its root. Raw write_cell bypasses these checks.
stop_views wakes the driver and its caller must await completion to
join cooperative effects. Host-side pending resources
remain the adapter's responsibility.

This checks component scheduling under asyncio. Rune window embedding,
cross-thread wakeups and control of the selector from Rust remain separate.
"""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

from standalone_sources import stage_sources

EXPECTED = [
    "driver shutdown passed", "timer and root isolation passed",
    "[0, 2, 3, 3, 4]", "['timer', 'pipe', 'retired']", "live reader cancellation passed",
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tcp", action="store_true", help="also open an IPv4 loopback connection")
    args = parser.parse_args()
    flags = ["--tcp"] if args.tcp else []
    expected = EXPECTED + (["TCP loopback passed"] if args.tcp else [])
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip()}
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp)
        checked_hashes = stage_sources(stage, "component_driver.jac",
                                       ["native_ui", "native_tasks", "native_driver"], __file__)
        for profile in ("debug", "release"):
            build_flags = ["--release"] if profile == "release" else []
            binary = stage / profile
            subprocess.run(["neojac", "build", *build_flags, "component_driver.jac", "-o", binary],
                           cwd=stage, timeout=180, check=True)
            for _ in range(3):
                result = subprocess.run([binary, *flags], cwd=stage, capture_output=True,
                                        text=True, timeout=10)
                if result.returncode or result.stderr or result.stdout.splitlines() != expected:
                    raise RuntimeError((profile, result.returncode, result.stdout, result.stderr))
            report[profile] = result.stdout.splitlines()
        report.update(runs_per_profile=3, tcp=args.tcp)
        report["sha256"] = checked_hashes()
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
