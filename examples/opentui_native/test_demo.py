"""PTY tests for demo.jac: what is on screen, and what was re-run and rebuilt."""
import os
import pty
import re
import select
import subprocess
import termios
import time
from pathlib import Path

BINARY = Path(__file__).resolve().parent / "demo"
TOKEN = re.compile(r"\x1b\[([0-?]*)[ -/]*([@-~])|\x1b.|([^\x1b])", re.S)


class Screen:
    """Just enough of a terminal: cursor moves, clear, and printable text."""

    def __init__(self, cols, rows):
        self.cols, self.rows = cols, rows
        self.clear()
        self.row = self.col = 0

    def clear(self):
        self.cells = [[" "] * self.cols for _ in range(self.rows)]

    def feed(self, data):
        for params, final, char in TOKEN.findall(data.decode("utf-8", "replace")):
            if final in ("H", "f"):
                parts = [int(p or 1) for p in params.split(";")] + [1, 1] if params else [1, 1]
                self.row, self.col = parts[0] - 1, parts[1] - 1
            elif final == "J" and params == "2":
                self.clear()
            elif char == "\n":
                self.row += 1
            elif char == "\r":
                self.col = 0
            elif char and char >= " ":
                if 0 <= self.row < self.rows and 0 <= self.col < self.cols:
                    self.cells[self.row][self.col] = char
                self.col += 1

    def text(self):
        return "\n".join("".join(row).rstrip() for row in self.cells)


class Demo:
    def __init__(self, cols=100, rows=24, tick="1000"):
        self.master, self.slave = pty.openpty()
        termios.tcsetwinsize(self.slave, (rows, cols))
        self.screen = Screen(cols, rows)
        env = dict(os.environ, DEMO_STATS="1", DEMO_TICK=tick)
        self.proc = subprocess.Popen(
            [BINARY], stdin=self.slave, stdout=self.slave, stderr=subprocess.PIPE, env=env
        )
        self.until("New:")

    def pump(self, seconds):
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            if select.select([self.master], [], [], 0.02)[0]:
                self.screen.feed(os.read(self.master, 65536))

    def until(self, needle):
        deadline = time.monotonic() + 3
        while time.monotonic() < deadline:
            self.pump(0.05)
            if needle in self.screen.text():
                return
        raise AssertionError(f"{needle!r} not on screen:\n{self.screen.text()}")

    def send(self, data):
        os.write(self.master, data)
        self.pump(0.15)
        return self.screen.text()

    def resize(self, cols, rows):
        self.screen = Screen(cols, rows)
        termios.tcsetwinsize(self.slave, (rows, cols))
        self.pump(0.6)
        return self.screen.text()

    def close(self):
        os.write(self.master, b"\x03")
        deadline = time.monotonic() + 3
        while self.proc.poll() is None and time.monotonic() < deadline:
            self.pump(0.05)
        assert self.proc.returncode == 0, (self.proc.returncode, self.proc.stderr.read())
        report = self.proc.stderr.read().decode()
        os.close(self.master)
        os.close(self.slave)
        return dict(item.split("=", 1) for item in report.split())


def items(text):
    return re.findall(r"(\d+)\. (\w+)", text)


def test_editing_and_keyed_rows():
    demo = Demo()
    for word in ("alpha", "beta", "gamma"):
        text = demo.send(word.encode() + b"\r")
    assert items(text) == [("1", "alpha"), ("2", "beta"), ("3", "gamma")], text
    assert "3 items" in text, text

    # Cursor movement, mid-string insert, delete and non-ASCII input.
    text = demo.send(b"cf\x1b[D" + "a\u00e9".encode())
    assert "> ca\u00e9|f" in text, text
    text = demo.send(b"\x7f\x1b[3~")
    assert "> ca|" in text and "caf" not in text, text
    demo.send(b"\x7f\x7f")

    assert items(demo.send(b"\x12")) == [("3", "gamma"), ("2", "beta"), ("1", "alpha")]
    assert items(demo.send(b"\x18")) == [("2", "beta"), ("1", "alpha")]

    report = demo.close()
    # Page: the first render only. The list re-ran alone: 3 adds, reverse, drop.
    assert report["page"] == "1" and report["list"] == "6", report
    # Only the dropped row died before exit; reversing reused every node.
    total = int(report["created"])
    assert total == int(report["destroyed"]), report
    # 11 fixed nodes and 3 rows: typing, reversing and dropping built nothing else.
    assert total == 14, report


def test_focus_button_and_lifecycle():
    demo = Demo()
    demo.send(b"one\r")
    text = demo.send(b"\x0f")
    assert "ctrl+r: reverse" in text, text
    text = demo.send(b"\x0f")
    assert "ctrl+r: reverse" not in text, text
    text = demo.send(b"\t")
    assert "> [clear]" in text, text
    text = demo.send(b"\r")
    assert "0 items" in text and not items(text), text
    text = demo.send(b"\x1b[Zq")
    assert "> q|" in text, text
    report = demo.close()
    assert report["events"] == "mount,cleanup", report


def test_timer_and_resize():
    demo = Demo(tick="0.1")
    demo.send(b"keep\r")
    demo.until("Up 8s")
    text = demo.resize(60, 14)
    assert "1. keep" in text and "New:" in text, text
    border = next(line for line in text.splitlines() if line.startswith("\u250c"))
    assert len(border) == 60, text
    report = demo.close()
    assert int(report["clock"]) > 8 and report["page"] == "1", report
    assert report["list"] == "2", report


if __name__ == "__main__":
    for test in (test_editing_and_keyed_rows, test_focus_button_and_lifecycle, test_timer_and_resize):
        test()
        print("PASS:", test.__name__)
