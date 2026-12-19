"""Keep generated host and conformance calls synchronized."""
from pathlib import Path
import unittest
from runtime_controls import bindings
from runtime_checks import generate


class ControlsTests(unittest.TestCase):
    def test_bindings(self):
        self.assertEqual(Path(__file__).with_name("runtime_controls.rs").read_text(), bindings())

    def test_replays(self):
        for name, body in generate().items():
            self.assertEqual(Path(__file__).with_name(name).read_text(), body)
