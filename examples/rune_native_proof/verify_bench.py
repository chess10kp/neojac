"""Measure paired headless Rune counters in independent Linux processes."""
import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile

from prepare_view_engine import ROOT, REV, PATCH, prepare
from verify_events import REPO, sources, check_stage, digest

ENTRY = "bench_host.jac"
ADAPTER = ROOT / "bench_host.rs"
MODULES = {ENTRY: ROOT / ENTRY, "native_ui.jac": REPO / "stdjac/native_ui.jac",
           "impl/native_ui.impl.jac": REPO / "stdjac/impl/native_ui.impl.jac"}


def summarize(output, turns):
    samples = [list(map(int, line.split())) for line in output.splitlines()]
    if turns < 2 or len(samples) != turns + 1 or any(
            len(row) != 4 or min(row) < 0 for row in samples):
        raise ValueError("invalid timing data")
    if samples[0][3] < sum(samples[0][:2]) or any(
            b[3] - a[3] < a[2] + b[0] + b[1] or not a[2]
            for a, b in zip(samples, samples[1:])):
        raise ValueError("missing click or inconsistent commit timing")
    # Exclude first layout and the final installation with no subsequent click.
    result = {"first_commit_ns": samples[0][3]}
    for column, name in enumerate(("build", "install", "dispatch")):
        result[name + "_ns"] = statistics.median(row[column] for row in samples[1:-1])
    result["click_to_commit_ns"] = statistics.median(
        b[3] - a[3] for a, b in zip(samples[1:], samples[2:]))
    return result


def benchmark(binary, mode, turns, rows):
    with tempfile.TemporaryDirectory() as tmp:
        rss = Path(tmp) / "rss"
        run = subprocess.run(["/usr/bin/time", "-f", "%M", "-o", rss, binary,
                              mode, str(turns), str(rows)], cwd=tmp, text=True, timeout=90,
                             capture_output=True, check=True)
        if run.stderr:
            raise RuntimeError(run.stderr)
        return {**summarize(run.stdout, turns), "peak_rss_kib": int(rss.read_text())}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="benchmark-") as tmp:
        stage = Path(tmp) / "stage"
        stage.mkdir()
        prepare(args.rune_source.resolve(), cache, stage)
        with (stage / "desktop/src/lib.rs").open("ab") as host:
            host.write(b"\n" + ADAPTER.read_bytes())
        for name, src in MODULES.items():
            dest = stage / name
            dest.parent.mkdir(exist_ok=True)
            shutil.copyfile(src, dest)
        subprocess.run(["cargo", "metadata", "--format-version", "1",
                        "--filter-platform", "x86_64-unknown-linux-gnu"],
                       cwd=stage / "desktop", stdout=subprocess.DEVNULL, check=True, timeout=120)
        expected = sources(stage)
        inputs = [ADAPTER, *MODULES.values(), PATCH, Path(__file__).resolve(),
                  ROOT / "prepare_view_engine.py", ROOT / "verify_events.py"]
        inputs.extend(ROOT / name for name in expected if name.startswith("desktop/"))
        info = Path("/proc/cpuinfo").read_text().splitlines()
        record = {"revision": REV, "staged_sha256": expected,
                  "compiler": subprocess.check_output(["neojac", "--version"], text=True).strip(),
                  "cpu": next(line.split(":", 1)[1].strip() for line in info if line.startswith("model name")),
                  "affinity": sorted(os.sched_getaffinity(0)), "platform": platform.platform(),
                  "profile": "release, headless Rune with embedded fonts and view outcomes",
                  "sha256": {str(src.relative_to(REPO)): digest(src) for src in inputs}}
        binary = Path(tmp) / "bench-host"
        subprocess.run(["neojac", "build", "--release", ENTRY, "-o", binary],
                       cwd=stage, stdout=sys.stderr, timeout=1800, check=True)
        check_stage(stage, expected)
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        record.update(binary=digest(binary), cases=[])
        for turns, rows in ((200, 0), (50, 250)):
            case = {"turns": turns, "rows": rows, "rust": [], "jac": []}
            for repeat in range(4):
                for mode in (("rust", "jac") if repeat % 2 == 0 else ("jac", "rust")):
                    case[mode].append(benchmark(binary, mode, turns, rows))
            record["cases"].append(case)
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
