"""Exercise the audit independently of native rebuilds."""
import copy
import json
from pathlib import Path
import tempfile
import unittest

from verify_async_records import GATES, ROOT, audit, check_record, expected_sources


class AsyncRecordsTest(unittest.TestCase):
    def setUp(self):
        first = json.loads((ROOT / "async-window-evidence.json").read_text())
        self.records = {}
        for index, gate in enumerate(GATES, 1):
            sources, stage = expected_sources(gate)
            for path in ("desktop/Cargo.toml", "desktop/Cargo.lock"):
                stage[path] = first["staged_sha256"][path]
            self.records[gate] = dict(
                first, binary=str(index)*64, sha256=sources, staged_sha256=stage,
                runs=[dict(first["runs"][0], first=i,
                           stdout=[str([i, 1-i]), str([0, i+1, 3])]) for i in [0, 1]])

    def test_run_guards(self):
        for gate in GATES:
            check_record(gate, self.records[gate])
            for key, value in (("visible_windows", True), ("polls_while_waiting", 15),
                               ("polls_while_waiting", -1), ("polls_while_waiting", False),
                               ("stderr", "shutdown failed"), ("stdout", [])):
                record = copy.deepcopy(self.records[gate])
                record["runs"][1][key] = value
                with self.subTest(gate=gate, field=key), self.assertRaises(ValueError):
                    check_record(gate, record)

    def test_input_host_and_order(self):
        gate = "scheduler-window"
        for field in ("runs", "sha256", "staged_sha256"):
            record = copy.deepcopy(self.records[gate])
            if field == "runs":
                record[field][1] = record[field][0]
            elif field == "sha256":
                record[field].pop("stdjac/native_scheduler.jac")
            else:
                record[field]["desktop/src/lib.rs"] = "a"*64
            with self.subTest(field=field), self.assertRaises(ValueError):
                check_record(gate, record)

    def test_cross_gate(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            for gate, data in self.records.items():
                (directory / f"{gate}-evidence.json").write_text(json.dumps(data))
            self.assertEqual(len(audit(directory)), 3)
            for key in ("binary", "lock"):
                record = copy.deepcopy(self.records["scheduler-window"])
                if key == "binary":
                    record[key] = self.records["multiple-interests"][key]
                else:
                    record["staged_sha256"]["desktop/Cargo.lock"] = "a"*64
                (directory / "scheduler-window-evidence.json").write_text(json.dumps(record))
                with self.subTest(field=key), self.assertRaises(ValueError):
                    audit(directory)


if __name__ == "__main__":
    unittest.main()
