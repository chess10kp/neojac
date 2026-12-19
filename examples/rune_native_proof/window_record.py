"""Combine the private-display JSON and the successful Cargo view_tests log."""
import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[1]
SOURCES = ("desktop/src/lib.rs", "desktop/src/view_tests.rs",
           "window_record.py", "verify_component_window.py", "verify_window.py", "component_rune.jac")


def expected_tests():
    return re.findall(r"#\[test\]\s*fn (\w+)\(", (ROOT / "desktop/src/view_tests.rs").read_text())


def rust_tests(log):
    names = re.findall(r"^test view_tests::(\w+) \.\.\. ok$", log, re.M)
    expected = expected_tests()
    if not expected or sorted(names) != sorted(expected):
        raise ValueError("Rust log does not match the view tests")
    if f"test result: ok. {len(names)} passed; 0 failed;" not in log:
        raise ValueError("missing successful Rust test result")
    return sorted(names)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("window", type=Path)
    parser.add_argument("cargo_log", type=Path)
    args = parser.parse_args()
    record = json.loads(args.window.read_text())
    record["rust_tests"] = rust_tests(args.cargo_log.read_text())
    record["sha256"] = {str((ROOT / name).relative_to(REPO)):
                        hashlib.sha256((ROOT / name).read_bytes()).hexdigest() for name in SOURCES}
    print(json.dumps(record, indent=2))


if __name__ == "__main__":
    main()
