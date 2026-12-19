"""Verification of both arrival orders and the no-spin guard."""
import unittest

from verify_multiple_interests import validate


class MultipleInterestsTests(unittest.TestCase):
    def test_orders(self):
        for first in (0, 1):
            output = f"{[first, 1-first]}\n{[0, first+1, 3]}\n2\n"
            self.assertEqual(validate(0, output, "", first)["polls_while_waiting"], 2)
            with self.assertRaises(RuntimeError):
                validate(0, output, "", 1-first)

    def test_bad_trace_and_idle_spin(self):
        for output in ("", "[0, 0]\n[0, 1, 3]\n2\n", "[0, 1]\n[0, 1, 2]\n2\n",
                       "[0, 1]\n[0, 1, 3]\n15\n", "[0, 1]\n[0, 1, 3]\n-1\n"):
            with self.subTest(trace=output), self.assertRaises(RuntimeError):
                validate(0, output, "", 0)

    def test_process_errors(self):
        for code, error in ((1, ""), (0, "shutdown failure")):
            with self.assertRaises(RuntimeError):
                validate(code, "[0, 1]\n[0, 1, 3]\n2\n", error, 0)


if __name__ == "__main__":
    unittest.main()
