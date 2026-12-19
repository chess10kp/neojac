"""Compile the standalone Linux readiness tests and record repeated runs."""
import hashlib
import json
from pathlib import Path
import platform
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
EXPECTED = {
    "idle_then_one_shot_until_rearmed_without_reading_data",
    "tcp_write_then_read_and_hangup",
    "invalid_replacements_preserve_armed_snapshot",
    "replacing_ready_and_idle_generations_retires_old_notifications",
    "duplicates_are_owned_until_retirement",
    "cancel_during_readiness_repeatedly",
    "shutdown_and_drop_join_worker_and_release_callback",
}


def main():
    source = (ROOT / "reactor.rs").read_bytes()
    report = {
        "compiler": subprocess.check_output(["rustc", "--version"], text=True).strip(),
        "platform": platform.platform(),
        "source_sha256": hashlib.sha256(source).hexdigest(),
        "verifier_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "runs": 3,
        "tests": sorted(EXPECTED),
    }
    with tempfile.TemporaryDirectory() as temp:
        stage = Path(temp)
        (stage / "reactor.rs").write_bytes(source)
        subprocess.run(["rustc", "--edition", "2024", "-D", "warnings", "--test",
                        "reactor.rs", "-o", "reactor"], cwd=stage, timeout=60, check=True)
        report["binary_sha256"] = hashlib.sha256((stage / "reactor").read_bytes()).hexdigest()
        for _ in range(report["runs"]):
            result = subprocess.run([stage / "reactor", "--test-threads=1"], cwd=stage,
                                    capture_output=True, timeout=20, text=True, check=True)
            passed = re.findall(r"^test reactor::reactor_tests::(\w+) \.\.\. ok$", result.stdout, re.M)
            if result.stderr or sorted(passed) != sorted(EXPECTED):
                raise RuntimeError(f"unexpected readiness trace {result}")
    print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
