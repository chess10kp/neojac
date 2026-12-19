"""Offline checks for direct view and transaction calls."""
import json
import unittest

from model_cases import INVENTORY, analyze
from tx_cases import FACTORIES, FLUENT, MATRIX
from verify_app import TX_TRACE


class TxCases(unittest.TestCase):
    def setUp(self):
        names = {row["name"]: row["path"] for row in json.loads(INVENTORY.read_text())["types"]
                 if "name" in row}
        self.source = MATRIX.read_text()
        self.methods, self.layouts, self.checks = analyze(self.source, names, FACTORIES, FLUENT)

    def test_view_and_transaction(self):
        self.assertEqual({name: len(m) for name, m in self.methods.items()}, {
            "rune::ClipboardContent": 10, "rune::Cx": 37, "rune::HelpLook": 20,
            "rune::Titlebar": 1, "rune::Tx": 102,
        })
        self.assertIn("view_pass_id", self.methods["rune::Cx"])
        self.assertIn("commit_while_hidden", self.methods["rune::Tx"])
        self.assertFalse({"retype", "absorb"} & set(self.methods["rune::Cx"]))
        self.assertNotIn("rune::Runtime", self.methods)

    def test_trace_and_readback(self):
        self.assertEqual((self.layouts, self.checks), (0, 42))
        self.assertLess(self.source.index("txn.focus("), self.source.index("focus request deferred"))
        self.assertLess(self.source.index("clip.text()"), self.source.index("txn.copy_rich(clip)"))
        self.assertEqual([line.split('"')[1] for line in self.source.splitlines()
                          if line.startswith("    print(")], TX_TRACE)


if __name__ == "__main__":
    unittest.main()
