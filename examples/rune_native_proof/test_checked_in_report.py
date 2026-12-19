"""Audit saved Linux records in CI without downloading the Rustdoc files.

The separate parity_report.py --rustdoc ... --check gate also regenerates
the dependency inventory and verifies individual method names against it.
"""
from collections import Counter
import json
import re
import unittest

from parity_report import (MATRICES, ROOT, merge_calls, read_run, render_report,
                           validate_matrix_record, verify_sources)


class CheckedInReport(unittest.TestCase):
    def test_release_fingerprints_and_per_family_counts(self):
        component = read_run(ROOT)
        api = {"callables": []}
        windows = json.loads((ROOT / "window-config-evidence.json").read_text())
        verify_sources(windows)
        self.assertEqual(windows["compiler"], component["compiler"])
        self.assertEqual(windows["revision"], component["revision"])
        merge_calls(component, api, windows["coverage"])
        for name in MATRICES:
            path = ROOT / f"{name}-evidence.json"
            if path.exists():
                record = json.loads(path.read_text())
                validate_matrix_record(component, record, name)
                merge_calls(component, api, record["coverage"])

        report = (ROOT / "API_GAPS.md").read_text()
        rows = re.findall(r"^\| `([^`]+)` \| \d+ \| \d+ \| (\d+) \|$", report, re.M)
        totals = Counter({family: int(count) for family, count in rows})
        self.assertEqual(len(totals), len(rows))
        self.assertEqual(sum(totals.values()), component["coverage"]["local_callables"])
        direct = Counter()
        for family, counts in component["coverage"]["families"].items():
            self.assertEqual(totals[family], counts["total"], family)
            methods = set(counts["direct"])
            self.assertLessEqual(len(methods), totals[family], family)
            if methods:
                direct[family] = len(methods)
        self.assertEqual(report, render_report(component, totals, direct))
