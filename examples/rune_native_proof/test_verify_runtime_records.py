"""Mutation tests for the saved runtime evidence auditor."""
import json
from pathlib import Path
import tempfile
import unittest

from verify_runtime_records import (
    COLLECTION_TRACE, RECORD_TRACE, COUNTERS, DRIVER_TRACE, MODULES, REACTOR_TESTS, ROOT, TASK_TRACE,
    REPEATED_DEBUG, WORKLOADS, audit, check_record, digest, source_hashes,
)


class RuntimeRecords(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.directory = Path(temp.name)
        self.records = {name: {"compiler": "neojac 0.6.7 (linux-x86_64, deadbeef)",
                               "sha256": source_hashes(name)} for name in MODULES}
        self.records["task"].update(debug=TASK_TRACE, release=TASK_TRACE)
        traces = DRIVER_TRACE + ["TCP loopback passed"]
        self.records["driver"].update(debug=traces, release=traces, tcp=True, runs_per_profile=3)
        self.records["collections"]["debug"] = COLLECTION_TRACE
        self.records["records"]["debug"] = RECORD_TRACE
        for name, trace in REPEATED_DEBUG.items():
            self.records[name].update(debug=trace, runs=3, binary="a" * 64)
        runs = [dict(zip(COUNTERS, values), peak_rss_kib=100, elapsed_seconds=0.1)
                for values in WORKLOADS]
        self.records["stress"].update(platform="Linux-test", binary_sha256="b" * 64,
                                      profile="debug", rows=64, runs=runs)
        self.records["reactor"] = dict(compiler="rustc 1.99.0", platform="Linux-test", runs=3,
                                      binary_sha256="c" * 64, tests=sorted(REACTOR_TESTS),
                                      source_sha256=digest(ROOT / "reactor.rs"),
                                      verifier_sha256=digest(ROOT / "verify_reactor.py"))

    def write(self):
        for name, value in self.records.items():
            (self.directory / f"{name}-evidence.json").write_text(json.dumps(value))

    def test_complete_records(self):
        self.write()
        result = audit(self.directory)
        self.assertEqual(result["records"], [*MODULES, "reactor"])
        self.assertEqual(result["stress_commits"], 8200)

    def test_missing_and_stale_hashes(self):
        for name in MODULES:
            record = self.records[name]
            for key in record["sha256"]:
                with self.subTest(name=name, key=key):
                    changed = dict(record["sha256"])
                    changed.pop(key)
                    with self.assertRaisesRegex(ValueError, "fingerprint"):
                        check_record(name, dict(record, sha256=changed))
                    changed[key] = "d" * 64
                    with self.assertRaisesRegex(ValueError, "fingerprint"):
                        check_record(name, dict(record, sha256=changed))

    def test_driver_requires_tcp_and_repetitions(self):
        for edit in (dict(tcp=False), dict(tcp=1), dict(runs_per_profile=2), dict(runs_per_profile=3.0),
                     dict(debug=DRIVER_TRACE), dict(release=[])):
            with self.subTest(edit=edit), self.assertRaises(ValueError):
                check_record("driver", dict(self.records["driver"], **edit))

    def test_other_trace_scope(self):
        with self.assertRaisesRegex(ValueError, "task trace"):
            check_record("task", dict(self.records["task"], release=[]))
        with self.assertRaisesRegex(ValueError, "debug collection"):
            check_record("collections", dict(self.records["collections"], release=COLLECTION_TRACE))

    def test_debug_scheduler_gates(self):
        for name in REPEATED_DEBUG:
            for change in (dict(runs=3.0), dict(runs=2), dict(debug=[]), dict(binary="bad"),
                           dict(release=self.records[name]["debug"])):
                with self.subTest(name=name, change=change), self.assertRaises(ValueError):
                    check_record(name, dict(self.records[name], **change))

    def test_reactor_identity(self):
        for edit in (dict(runs=1), dict(runs=3.0), dict(source_sha256="a" * 64), dict(verifier_sha256="a" * 64),
                     dict(tests=sorted(REACTOR_TESTS)[:-1]), dict(binary_sha256="corrupt")):
            with self.subTest(edit=edit), self.assertRaises(ValueError):
                check_record("reactor", dict(self.records["reactor"], **edit))

    def test_stress_counts_and_measurements(self):
        record = self.records["stress"]
        for field in (*COUNTERS, "elapsed_seconds", "peak_rss_kib"):
            runs = [dict(run) for run in record["runs"]]
            runs[-1][field] = 0
            with self.subTest(field=field), self.assertRaises(ValueError):
                check_record("stress", dict(record, runs=runs))
        record["runs"][0]["elapsed_seconds"] = float("nan")
        with self.assertRaisesRegex(ValueError, "measurements"):
            check_record("stress", record)

    def test_incomplete_workloads(self):
        record = self.records["stress"]
        with self.assertRaisesRegex(ValueError, "incomplete"):
            check_record("stress", dict(record, runs=record["runs"][:2]))

    def test_detect_mixed_compilers(self):
        self.records["driver"]["compiler"] = "neojac 0.6.7 (linux-x86_64, ffffffff)"
        self.write()
        with self.assertRaisesRegex(ValueError, "different Jac compilers"):
            audit(self.directory)

    def test_missing_files(self):
        self.write()
        (self.directory / "driver-evidence.json").unlink()
        with self.assertRaisesRegex(ValueError, "driver-evidence"):
            audit(self.directory)


if __name__ == "__main__":
    unittest.main()
