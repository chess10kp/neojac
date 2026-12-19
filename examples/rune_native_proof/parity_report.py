"""Audit source fingerprints and render reproducible per-family coverage from gate outputs."""
import argparse
from collections import Counter
import hashlib
from importlib import import_module
import json
from pathlib import Path
import re
import subprocess
from typing import NamedTuple
from window_record import SOURCES, expected_tests
import sys

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[1]


def verify_sources(record, required=()):
    if not record["sha256"] or not set(required).issubset(record["sha256"]):
        raise ValueError("missing source fingerprints")
    for name, fingerprint in record["sha256"].items():
        source = (REPO / name).resolve()
        if not source.is_relative_to(REPO) or hashlib.sha256(source.read_bytes()).hexdigest() != fingerprint:
            raise ValueError(f"source changed since verification: {name}")


def verify_run(component, window, tasks):
    if not re.fullmatch("[a-f0-9]{64}", component["binary"]) or component["binary"] != window["binary"]:
        raise ValueError("desktop and headless executable hashes differ")
    captions = window["caption_sha256"]
    if (window["clicks"] != 4 or len(captions) != 4 or len(set(captions)) != 4
            or any(not re.fullmatch("[a-f0-9]{64}", value) for value in captions)):
        raise ValueError("incomplete caption updates")
    expected = [sign + str(i) for i in range(5) for sign in "+-"]
    trace = ["1", "2", "3", "4", str(expected), "center=(160, 120)", "279", "abc日"]
    if window["history"] != expected or trace != component["rune"]:
        raise ValueError("desktop and headless lifecycle mismatch")
    task_trace = ["['start A', 'update A', 'stop A', 'start B', 'stop B', 'start C', 'stop C']"]
    if component["compiler"] != tasks["compiler"] or tasks["debug"] != task_trace or tasks["release"] != task_trace:
        raise ValueError("task compiler or trace mismatch")
    if component["headless"] != ["['+A0', '+B0', '-A0', '+A4', '-B0', '-A4', '+A0', '-A0']",
                                 "component runtime passed"]:
        raise ValueError("headless conformance failed")
    if not window["rust_tests"] or sorted(window["rust_tests"]) != sorted(expected_tests()):
        raise ValueError("incomplete Rust tests")


def read_run(directory):
    component, window, tasks = [
        json.loads((directory / f"{name}-evidence.json").read_text())
        for name in ("component", "component-window", "task")
    ]
    ui = ["stdjac/native_ui.jac", "stdjac/impl/native_ui.impl.jac"]
    local = lambda files: [str((ROOT / f).relative_to(REPO)) for f in files]
    verify_sources(window, local(SOURCES))
    verify_sources(component, ui + ["plans/rune-ui-inventory.py"] + local([
        "component_runtime.jac", "component_rune.jac", "desktop/src/lib.rs", "desktop/Cargo.toml",
        "desktop/Cargo.lock", "builder_cases.py", "builder_matrix.jac", "rune-view-outcomes.patch",
        "verify_components.py", "prepare_view_engine.py", "headless/cmodule.toml",
        "headless/headless.c", "headless/headless.h"]))
    verify_sources(tasks, ui + ["stdjac/native_tasks.jac", "stdjac/impl/native_tasks.impl.jac"]
                   + local(["component_tasks.jac", "verify_tasks.py", "standalone_sources.py"]))
    verify_run(component, window, tasks)
    return component


def inventory(directory, docs, component):
    coverage = component["coverage"]
    return json.loads(subprocess.check_output([
        sys.executable, REPO / "plans/rune-ui-inventory.py",
        "--revision", component["revision"], "--target", coverage["target"],
        "--profile", coverage["profile"], "--evidence", directory / "component-evidence.json",
        docs / "rune.json", docs / "rune_kit.json",
    ]))


class Matrix(NamedTuple):
    verifier: str
    trace: str = "TRACE"
    adapter: bool = True


MATRICES = {
    "kit": Matrix("verify_kit", adapter=False),
    "variant": Matrix("verify_variants", adapter=False),
    "model": Matrix("verify_models"),
    "editor": Matrix("verify_models", "EDITOR_TRACE"),
    "runtime": Matrix("verify_models", "RUNTIME_TRACE"),
    "el": Matrix("verify_el"),
    "app": Matrix("verify_app"),
    "tx": Matrix("verify_app", "TX_TRACE"),
    "overlays": Matrix("verify_overlays"),
    "workspace": Matrix("verify_workspace"),
    "window_api": Matrix("verify_window_api"),
    "functions": Matrix("verify_functions"),
    "scalar": Matrix("verify_scalar", adapter=False),
}


def validate_matrix_record(component, record, name):
    """Check release inputs and execution independently of Rustdoc availability."""
    from verify_exports import digest
    from verify_window_config import STAGED_LOCK
    if name not in MATRICES:
        raise ValueError(f"unknown matrix {name}")
    spec = MATRICES[name]
    trace = getattr(import_module(spec.verifier), spec.trace)
    matrix = f"{name}_matrix.jac"
    generated = ROOT / "generated_exports"
    lock = digest(ROOT / "desktop/Cargo.lock")
    staged_host = (ROOT / "desktop/src/lib.rs").read_bytes() + (generated / "exports.rs").read_bytes()
    required = [spec.verifier + ".py", f"{name}_cases.py", matrix, "generate_exports.py",
                "verify_exports.py", "prepare_view_engine.py", "rune-view-outcomes.patch",
                "kit_cases.py", "verify_components.py", "desktop/Cargo.lock",
                "generated_exports/exports.rs", "generated_exports/import_smoke.jac",
                "generated_exports/inventory.json", "generated_exports/rust_only.rs"]
    if spec.adapter:
        staged_host += (ROOT / f"{name}_adapter.rs").read_bytes()
        required += [f"{name}_adapter.rs", "model_cases.py", "verify_models.py"]
    else:
        required.append("builder_cases.py")

    # The staged Cargo manifest contains a machine-specific checkout path.
    # Require its fingerprint, then compare every location-independent file.
    staged = dict(record["staged_sha256"])
    manifest = staged.pop("desktop/Cargo.toml", "")
    expected = {str(p.relative_to(ROOT)): digest(p) for p in (ROOT / "desktop").rglob("*")
                if p.is_file() and "target" not in p.relative_to(ROOT).parts
                and p.relative_to(ROOT) != Path("desktop/Cargo.lock")}
    required.extend(expected)
    expected.pop("desktop/Cargo.toml")
    expected["desktop/src/lib.rs"] = hashlib.sha256(staged_host).hexdigest()
    expected["import_smoke.jac"] = digest(generated / "import_smoke.jac")
    if (record["allowed_locks"] != [lock, STAGED_LOCK] or not re.fullmatch("[a-f0-9]{64}", manifest)
            or staged != expected):
        raise ValueError("unexpected staged bindings or Cargo lock")
    verify_sources(record, ["plans/rune-ui-inventory.py"] +
                   [str((ROOT / path).relative_to(REPO)) for path in required])
    inventory_data = json.loads((generated / "inventory.json").read_text())
    if (record["inventory_target"] != inventory_data["target"]
            or record["rustdoc_sha256"] != inventory_data["rustdoc_sha256"]
            or record["counts"] != inventory_data["counts"]):
        raise ValueError("unexpected export inventory")
    if (record["stdout"] != trace or not re.fullmatch("[a-f0-9]{64}", record["binary"])
            or any(component[k] != record[k] for k in ("compiler", "revision"))
            or record["matrix_sha256"] != record["sha256"][str((ROOT / matrix).relative_to(REPO))]
            or record["lock_before_sha256"] not in record["allowed_locks"]
            or record["lock_after_sha256"] not in record["allowed_locks"]):
        raise ValueError("unverified matrix release or mismatched metadata")


def merge_matrix(component, api, record, docs, name):
    validate_matrix_record(component, record, name)
    coverage = import_module(f"{name}_cases").coverage
    if record["coverage"] != coverage(docs):
        raise ValueError("unverified matrix release or mismatched metadata")
    merge_calls(component, api, record["coverage"])


def merge_calls(component, api, coverage):
    combined = component["coverage"]
    for field in ("metadata", "target", "profile", "local_callables", "public_uses"):
        if combined[field] != coverage[field]:
            raise ValueError(f"mismatched matrix {field}")
    paths = set()
    for family, data in coverage["families"].items():
        current = combined["families"].setdefault(family, {"direct": [], "total": data["total"]})
        if current["total"] != data["total"]:
            raise ValueError(f"different totals for {family}")
        current["direct"] = sorted(set(current["direct"]) | set(data["direct"]))
        paths.update(f"{family}::{name}" for name in data["direct"])
    for call in api["callables"]:
        if call["path"] in paths:
            call["disposition"] = "direct"


def summarize(component, api):
    totals = Counter()
    direct = Counter()
    for call in api["callables"]:
        totals[call["family"]] += 1
        if call["disposition"] == "direct":
            direct[call["family"]] += 1
    for name, data in component["coverage"]["families"].items():
        if totals[name] != data["total"] or direct[name] != len(data["direct"]):
            raise ValueError(f"family count mismatch: {name}")
    return render_report(component, totals, direct)


def render_report(component, totals, direct):
    total, exercised = sum(totals.values()), sum(direct.values())
    lines = [
        "# Rune direct call coverage", "",
        f'Generated by `parity_report.py` for `{component["revision"]}`.',
        f'Profile `{component["coverage"]["profile"]}` on `{component["coverage"]["target"]}`.',
        "",
        f"The release fixtures exercise {exercised} of {total} local public callables "
        f"across {len(direct)} of {len(totals)} families. The other {total-exercised} "
        "lack direct-call evidence in these fixtures. A gap may have an adapter or "
        "a separate test. It does not imply a compiler failure.",
        "",
        "Families are ordered by the number of unverified calls. "
        "The inventory groups public aliases and excludes dependency APIs and trait implementations.",
        "", "| Family | Direct | Unverified | Total |", "| --- | ---: | ---: | ---: |",
    ]
    for name in sorted(totals, key=lambda n: (direct[n] - totals[n], n)):
        lines.append(f"| `{name}` | {direct[name]} | {totals[name]-direct[name]} | {totals[name]} |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", type=Path, default=ROOT)
    parser.add_argument("--rustdoc", type=Path, help="directory with the two recorded rustdoc files")
    output = parser.add_mutually_exclusive_group()
    output.add_argument("--check", action="store_true", help="compare regenerated report with API_GAPS.md")
    output.add_argument("--callables", action="store_true", help="emit the audited per-call inventory as JSON")
    args = parser.parse_args()
    if not args.rustdoc and (args.check or args.callables):
        parser.error("--check and --callables require --rustdoc")
    component = read_run(args.evidence)
    if not args.rustdoc:
        print("PASS source fingerprints, executable identity and lifecycle traces")
        return
    api = inventory(args.evidence, args.rustdoc, component)
    for name in MATRICES:
        path = args.evidence / f"{name}-evidence.json"
        if path.is_file():
            merge_matrix(component, api, json.loads(path.read_text()), args.rustdoc, name)
    window_config = args.evidence / "window-config-evidence.json"
    if window_config.is_file():
        from verify_window_config import validate_record
        coverage = validate_record(json.loads(window_config.read_text()), args.rustdoc,
                                   component["compiler"])
        merge_calls(component, api, coverage)
    report = summarize(component, api)
    if args.check:
        if report != (ROOT / "API_GAPS.md").read_text():
            raise SystemExit("API_GAPS.md is stale")
        print("PASS evidence and API_GAPS.md")
    elif args.callables:
        print(json.dumps(api["callables"], indent=2, sort_keys=True))
    else:
        print(report, end="")


if __name__ == "__main__":
    main()
