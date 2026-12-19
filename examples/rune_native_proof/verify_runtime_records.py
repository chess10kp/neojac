"""Audit saved Linux runtime gates without rebuilding or invoking a compiler.

The records are source fingerprints and deterministic checks. Binary hashes
identify historical artifacts. Re-run the gates to verify execution anew.
"""
import argparse
import json
import math
from pathlib import Path
import re

from standalone_sources import ROOT, REPO, digest
from verify_collections import TRACE as COLLECTION_TRACE
from verify_records import TRACE as RECORD_TRACE
from verify_scheduler import EXPECTED as SCHEDULER_TRACE
from verify_jobs import EXPECTED as JOBS_TRACE
from verify_sockets import EXPECTED as SOCKETS_TRACE
from verify_asyncio import EXPECTED as ASYNCIO_TRACE
from verify_async_effects import EXPECTED as ASYNC_EFFECTS_TRACE
from verify_driver import EXPECTED as DRIVER_TRACE
from verify_reactor import EXPECTED as REACTOR_TESTS

MODULES = {
    "task": ("native_ui", "native_tasks"),
    "driver": ("native_ui", "native_tasks", "native_driver"),
    "collections": ("native_ui", "native_collections"),
    "records": ("native_ui", "native_records"),
    "scheduler": ("native_scheduler",),
    "asyncio": ("native_asyncio",),
    "async_effects": ("native_ui", "native_asyncio", "native_async_effects"),
    "sockets": ("native_scheduler", "native_sockets"),
    "jobs": ("native_ui", "native_scheduler", "native_jobs"),
    "stress": ("native_ui",),
}
REPEATED_DEBUG = {"scheduler": SCHEDULER_TRACE, "jobs": JOBS_TRACE,
                  "sockets": SOCKETS_TRACE, "asyncio": ASYNCIO_TRACE,
                  "async_effects": ASYNC_EFFECTS_TRACE}
TASK_TRACE = ["['start A', 'update A', 'stop A', 'start B', 'stop B', 'start C', 'stop C']"]
# Independently checked expectations for 64 keyed rows and four changing parents.
# Every discarded candidate, pending handler, retired row and final close counts.
COUNTERS = ("commits", "explicit_discards", "pending_at_close", "effect_entries", "effect_cleanups",
            "presses", "rejected_dispatches", "rejected_writes", "distinct_retired_rows_checked")
WORKLOADS = (
    (200, 40, 1, 1120, 1120, 1639, 669, 221, 9),
    (2000, 400, 1, 10720, 10720, 16399, 6789, 2381, 64),
    (6000, 1200, 1, 32048, 32048, 49199, 20389, 7181, 64),
)


def source_hashes(name):
    fixture = "tasks" if name == "task" else name
    paths = [ROOT / f"component_{fixture}.jac", ROOT / f"verify_{fixture}.py"]
    if name != "stress":
        paths.extend((ROOT / "standalone_sources.py", REPO / "stdjac/archwire.jac"))
    for module in MODULES[name]:
        paths.extend((REPO / f"stdjac/{module}.jac", REPO / f"stdjac/impl/{module}.impl.jac"))
    return {str(p.relative_to(REPO)): digest(p) for p in paths}


def check_record(name, record):
    if not isinstance(record, dict):
        raise ValueError(f"{name} must be a JSON object")
    if name in MODULES:
        if record.get("sha256") != source_hashes(name):
            raise ValueError(f"{name} source fingerprints missing, stale or unexpected")
        if not re.fullmatch(r"neojac [^ ]+ \(linux-[\w-]+, [0-9a-f]+\)", str(record.get("compiler"))):
            raise ValueError(f"invalid {name} compiler")
    if name in {"stress", "reactor"}:
        if not re.fullmatch(r"[a-f0-9]{64}", str(record.get("binary_sha256"))):
            raise ValueError(f"invalid {name} binary fingerprint")
        if not str(record.get("platform")).startswith("Linux-"):
            raise ValueError(f"invalid {name} platform")
    if name in {"task", "driver"}:
        trace = TASK_TRACE if name == "task" else DRIVER_TRACE + ["TCP loopback passed"]
        if record.get("debug") != trace or record.get("release") != trace:
            raise ValueError(f"missing or incorrect {name} trace")
        if name == "driver" and (record.get("tcp") is not True
                                 or type(record.get("runs_per_profile")) is not int
                                 or record["runs_per_profile"] != 3):
            raise ValueError("driver needs three TCP runs per profile")
    elif name in REPEATED_DEBUG:
        trace = REPEATED_DEBUG[name]
        if ("release" in record or record.get("debug") != trace or type(record.get("runs")) is not int
                or record["runs"] != 3 or not re.fullmatch("[a-f0-9]{64}", str(record.get("binary")))):
            raise ValueError(f"incomplete {name} gate")
    elif name == "records":
        if record.get("debug") != RECORD_TRACE or "release" in record:
            raise ValueError("expected debug structured state trace only")
    elif name == "collections":
        if record.get("debug") != COLLECTION_TRACE or "release" in record:
            raise ValueError("expected debug collection trace only")
    elif name == "reactor":
        if (record.get("source_sha256") != digest(ROOT / "reactor.rs")
                or record.get("verifier_sha256") != digest(ROOT / "verify_reactor.py")):
            raise ValueError("stale reactor sources")
        if (not str(record.get("compiler")).startswith("rustc ")
                or type(record.get("runs")) is not int or record["runs"] != 3
                or record.get("tests") != sorted(REACTOR_TESTS)):
            raise ValueError("incomplete reactor gate")
    elif name == "stress":
        runs = record.get("runs")
        if (record.get("profile") != "debug" or type(record.get("rows")) is not int or record["rows"] != 64
                or not isinstance(runs, list) or len(runs) != len(WORKLOADS)):
            raise ValueError("incomplete stress workloads")
        for run, workload in zip(runs, WORKLOADS):
            if not isinstance(run, dict):
                raise ValueError("invalid stress workload")
            for key, value in zip(COUNTERS, workload):
                if type(run.get(key)) is not int or run[key] != value:
                    raise ValueError(f"incorrect stress {key} for {workload[0]} commits")
            elapsed, peak = run.get("elapsed_seconds"), run.get("peak_rss_kib")
            if (type(elapsed) not in (int, float) or not math.isfinite(elapsed) or elapsed <= 0
                    or type(peak) is not int or peak <= 0):
                raise ValueError("invalid stress measurements")
    else:
        raise ValueError(f"unknown runtime record {name}")


def audit(directory):
    errors = []
    compilers = set()
    for name in (*MODULES, "reactor"):
        try:
            record = json.loads((directory / f"{name}-evidence.json").read_text())
            check_record(name, record)
            if name in MODULES:
                compilers.add(record["compiler"])
        except (ValueError, OSError) as exc:
            errors.append(str(exc))
    if len(compilers) > 1:
        errors.append("runtime gates use different Jac compilers")
    if errors:
        raise ValueError("\n".join(errors))
    return {"compiler": compilers.pop(), "records": [*MODULES, "reactor"],
            "stress_commits": sum(run[0] for run in WORKLOADS)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", type=Path, default=ROOT)
    try:
        print(json.dumps(audit(parser.parse_args().evidence), indent=2))
    except ValueError as exc:
        parser.error(str(exc))
