"""Check phase boundaries independently of compiler and display availability."""
import unittest

from verify_bench import summarize


class SampleTests(unittest.TestCase):
    def test_excludes_setup_and_terminal_click(self):
        stats = summarize("100 200 300 800\n10 20 30 1130\n40 50 0 1250", 2)
        self.assertEqual(stats, {"first_commit_ns": 800, "build_ns": 10, "install_ns": 20,
                                 "dispatch_ns": 30, "click_to_commit_ns": 120})

    def test_rejects_bad_samples(self):
        for text in ("", "1 2 3 4\n1 2 3 5", "1 2 3 4\n1 2 3 4\n1 2 3 6",
                     "1 2 3 4\n1 2 0 7\n1 2 0 8", "1 2 3 4\n1 2 3 5\n-1 2 3 7"):
            with self.subTest(data=text), self.assertRaises(ValueError):
                summarize(text, 2)


if __name__ == "__main__":
    unittest.main()
