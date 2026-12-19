"""Measure allocation requests in the exact benchmark binary on glibc Linux."""
import argparse
import json
import os
from pathlib import Path
import platform
import re
import statistics
import subprocess
import tempfile

from verify_bench import ROOT, digest, summarize

PROBE = ROOT / "allocation_probe.c"
COLUMNS = ["malloc", "calloc", "realloc", "posix_memalign", "bytes"]


def run(binary, probe, mode, turns, rows):
    result = subprocess.run([binary, mode, str(turns), str(rows)],
                            env=dict(os.environ, LD_PRELOAD=str(probe)),
                            cwd=probe.parent, text=True, capture_output=True,
                            timeout=60, check=True)
    summarize(result.stdout, turns)
    hits = re.fullmatch(r"allocations (\d+) (\d+) (\d+) (\d+) (\d+)\n", result.stderr)
    if not hits or not int(hits[1]) or not int(hits[5]):
        raise ValueError(f"invalid allocation counters: {result.stderr!r}")
    counts = dict(zip(COLUMNS, map(int, hits.groups())))
    counts["requests"] = sum(counts[name] for name in COLUMNS[:-1])
    return counts


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("--benchmark", type=Path, default=ROOT / "bench-evidence.json")
    args = parser.parse_args()
    binary = args.binary.resolve()
    evidence = json.loads(args.benchmark.read_text())
    if platform.libc_ver()[0] != "glibc" or platform.machine() != "x86_64":
        parser.error("requires x86_64 glibc")
    if digest(binary) != evidence["binary"]:
        parser.error("binary differs from benchmark evidence")
    record = {"binary": evidence["binary"], "benchmark": digest(args.benchmark),
              "libc": platform.libc_ver(), "cases": [],
              "sha256": {p.name: digest(p) for p in (PROBE, Path(__file__), ROOT / "verify_bench.py")}}
    with tempfile.TemporaryDirectory() as tmp:
        probe = Path(tmp) / "counts.so"
        subprocess.run(["cc", "-std=c11", "-O2", "-fPIC", "-shared", "-Wall", "-Werror",
                        PROBE, "-o", probe], check=True, timeout=30)
        record["probe"] = digest(probe)
        for case in evidence["cases"]:
            turns, rows = case["turns"], case["rows"]
            for mode in ("rust", "jac"):
                samples = {}
                for n in (2, turns):
                    samples[str(n)] = [run(binary, probe, mode, n, rows) for _ in range(3)]
                change = {}
                for key in ("requests", "bytes"):
                    short, long = [statistics.median(s[key] for s in group)
                                   for group in samples.values()]
                    if long <= short:
                        raise ValueError("expected additional allocation requests")
                    change[key] = (long - short) / (turns - 2)
                record["cases"].append(dict(mode=mode, rows=rows, samples=samples,
                                            estimated_per_update=change))
    print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
