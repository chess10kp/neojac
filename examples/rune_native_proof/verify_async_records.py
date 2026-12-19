"""Audit saved Linux timer and TCP window runs without rebuilding.

The staged Cargo manifest embeds a machine-local checkout path and cargo
metadata rewrites the lock. Check the original files from this repository
and consistency of the staged lock across runs. Reconstruct the appended
Rust library and all staged Jac sources directly.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re

from prepare_view_engine import ROOT, REV
from verify_events import REPO, digest, sources

GATES = ("multiple-interests", "scheduler-window", "asyncio-window")
HASH = re.compile("[0-9a-f]{64}")


def expected_sources(gate):
    if gate not in GATES:
        raise ValueError(f"unknown window gate {gate}")
    stem = gate.replace("-", "_")
    stages = {f"{stem}.jac": ROOT / f"{stem}.jac"}
    modules = ["native_ui"]
    adapters = [ROOT / "reactor.rs", ROOT / "async_window.rs", ROOT / "multiple_interests.rs"]
    scripts = [ROOT / "verify_multiple_interests.py", ROOT / "prepare_view_engine.py",
               ROOT / "verify_events.py", ROOT / "rune-view-outcomes.patch"]
    if gate != "multiple-interests":
        family = gate.split("-")[0]
        modules.append(f"native_{family}")
        scripts.append(ROOT / "verify_scheduler_window.py")
        bridge = f"desktop_{family}.jac"
        stages[bridge] = ROOT / bridge
    for module in modules:
        for path in (f"{module}.jac", f"impl/{module}.impl.jac"):
            stages[path] = REPO / "stdjac" / path
    for name in sources(ROOT / "desktop"):
        stages[f"desktop/{name}"] = ROOT / "desktop" / name
    inputs = {str(path.relative_to(REPO)): digest(path)
              for path in [*stages.values(), *scripts, *adapters]}
    staged = {name: inputs[str(path.relative_to(REPO))] for name, path in stages.items()}
    library = "desktop/src/lib.rs"
    host = stages[library].read_bytes() + b"".join(b"\n" + path.read_bytes() for path in adapters)
    staged[library] = hashlib.sha256(host).hexdigest()
    return inputs, staged


def check_record(gate, record):
    inputs, expected = expected_sources(gate)
    if not isinstance(record, dict) or record.get("revision") != REV or record.get("sha256") != inputs:
        raise ValueError(f"{gate} input fingerprints changed")
    staged = record.get("staged_sha256")
    if not isinstance(staged, dict):
        raise ValueError(f"{gate} missing staged files")
    for path in ("desktop/Cargo.toml", "desktop/Cargo.lock"):
        value = staged.get(path)
        if not isinstance(value, str) or not HASH.fullmatch(value) or value == expected[path]:
            raise ValueError(f"{gate} missing patched {path}")
        expected[path] = value
    if staged != expected:
        raise ValueError(f"{gate} staged fingerprints changed")
    if (not isinstance(record.get("binary"), str) or not HASH.fullmatch(record["binary"])
            or not re.fullmatch(r"neojac [^ ]+ \(linux-[\w-]+, [0-9a-f]+\)", str(record.get("compiler", "")))):
        raise ValueError(f"{gate} invalid executable or compiler")
    runs = record.get("runs")
    if not isinstance(runs, list) or len(runs) != 2:
        raise ValueError(f"{gate} requires two runs")
    for index, run in enumerate(runs):
        if not isinstance(run, dict) or type(run.get("first")) is not int or run["first"] != index:
            raise ValueError(f"{gate} missing reader order {index}")
        trace = [str([index, 1-index]), str([0, index+1, 3])]
        polls = run.get("polls_while_waiting")
        if (type(polls) is not int or not 0 <= polls <= 14 or run.get("stderr") != ""
                or run.get("stdout") != trace or type(run.get("visible_windows")) is not int
                or run["visible_windows"] != 1):
            raise ValueError(f"{gate} invalid window trace {index}")


def audit(directory):
    records = {gate: json.loads((directory / f"{gate}-evidence.json").read_text()) for gate in GATES}
    for gate, record in records.items():
        check_record(gate, record)
    if len({r["binary"] for r in records.values()}) != len(records):
        raise ValueError("distinct window programs require distinct binaries")
    if len({(r["compiler"], r["staged_sha256"]["desktop/Cargo.lock"]) for r in records.values()}) != 1:
        raise ValueError("window programs disagree on compiler or staged dependencies")
    return {gate: [run["polls_while_waiting"] for run in record["runs"]]
            for gate, record in records.items()}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", type=Path, default=ROOT)
    print(json.dumps({"polls_while_waiting": audit(parser.parse_args().directory)}, indent=2))
