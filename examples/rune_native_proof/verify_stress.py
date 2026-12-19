"""Run from the repo root with python3 examples/rune_native_proof/verify_stress.py.

Linux, Python 3.11+, GNU time and neojac. Builds a standalone debug executable
from the repository's native_ui sources in /tmp. Each workload starts a fresh
process with 64 nested keyed rows, eight retained handler generations at most,
and one candidate still pending at close. Checks are deterministic. Wall time
includes process startup and teardown, excluding compilation. GNU time reports
the program's peak resident memory in KiB. These are VM observations, with no
timing or memory thresholds. This does not measure Rune rendering or prove
that the allocator reclaimed every object.
"""
import hashlib
import json
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[1]
SOURCES = [ROOT / "component_stress.jac", REPO / "stdjac/native_ui.jac",
           REPO / "stdjac/impl/native_ui.impl.jac"]


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def measure(binary, turns):
    rss = binary.parent / "rss.txt"
    start = time.perf_counter()
    run = subprocess.run(["/usr/bin/time", "-f", "%M", "-o", rss, binary, str(turns)],
                         cwd=binary.parent, timeout=30, text=True, capture_output=True)
    elapsed = time.perf_counter() - start
    discards = (turns + 4) // 5
    entries = 64 + 16 * ((turns - 1) // 3)
    presses = 8 * turns + discards - 1
    # Reject both sides of each discard, every pending and previous generation,
    # older retained callbacks, then the pending, shown and retained set at close.
    delayed = max(0, turns - 20)
    stale = 2 * discards + turns + turns - 1 + delayed + 2 + min(8, (turns + 19) // 20)
    # Bypass dispatch after each abort, on every retained rejection and at close.
    rejected_writes = discards + delayed + 1
    retired_rows = min(64, (turns - 1) // 20)
    expected = [turns, discards, entries, entries, presses, stale, rejected_writes, retired_rows]
    if run.returncode or run.stderr or run.stdout.splitlines() != [str(expected)]:
        raise RuntimeError(f"expected {expected}, got {run}")
    return {"commits": turns, "explicit_discards": discards, "pending_at_close": 1,
            "effect_entries": entries, "effect_cleanups": entries,
            "presses": presses, "rejected_dispatches": stale,
            "rejected_writes": rejected_writes, "distinct_retired_rows_checked": retired_rows,
            "elapsed_seconds": round(elapsed, 6), "peak_rss_kib": int(rss.read_text())}


def main():
    report = {"compiler": subprocess.check_output(["neojac", "--version"], text=True, timeout=10).strip(),
              "platform": platform.platform(), "profile": "debug", "rows": 64,
              "sha256": {str(src.relative_to(REPO)): sha(src)
                         for src in [*SOURCES, Path(__file__).resolve()]}}
    with tempfile.TemporaryDirectory(dir="/tmp", prefix="rune-stress-") as directory:
        stage = Path(directory)
        (stage / "impl").mkdir()
        for src in SOURCES:
            destination = stage / ("impl" if ".impl." in src.name else "") / src.name
            shutil.copyfile(src, destination)
            if sha(destination) != report["sha256"][str(src.relative_to(REPO))]:
                raise RuntimeError(f"source changed during staging: {src}")
        binary = stage / "stress"
        subprocess.run(["neojac", "build", "component_stress.jac", "-o", binary],
                       cwd=stage, timeout=120, check=True)
        report["binary_sha256"] = sha(binary)
        report["runs"] = [measure(binary, turns) for turns in (200, 2000, 6000)]
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
