"""Optional Linux PTY integration test. No Python dependency in the application."""
import os
import pty
import re
import select
import subprocess
import termios
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
binary = HERE / "counter"
ansi = re.compile(rb"\x1b\[[0-?]*[ -/]*[@-~]")

def read_until(fd, needle):
    observed = b""
    deadline = time.monotonic() + 3
    while time.monotonic() < deadline:
        if select.select([fd], [], [], 0.1)[0]:
            observed += os.read(fd, 65536)
            if needle in observed:
                return observed
    raise AssertionError((needle, observed))

def test_terminal(quit_key):
    master, slave = pty.openpty()
    termios.tcsetwinsize(slave, (12, 60))
    before = termios.tcgetattr(slave)
    end = b"\x1b[?2026l"
    proc = subprocess.Popen([binary], stdin=slave, stdout=slave)
    try:
        assert b"Count: 0" in read_until(master, end)
        for key, expected in zip(b"kkjr", b"1210"):
            os.write(master, bytes([key]))
            delta = ansi.sub(b"", read_until(master, end))
            assert delta == bytes([expected]), delta
        os.write(master, quit_key)
        assert proc.wait(timeout=3) == 0
        output = read_until(master, b"\x1b[?25h")
        assert b"\x1b[?1049l" in output
        assert termios.tcgetattr(slave) == before
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        termios.tcsetattr(slave, termios.TCSANOW, before)
        os.close(master)
        os.close(slave)

def test_reactive_tree():
    # Ignore an unrelated key and two equal writes. Toggle a derived text node
    # on and off. Verify stable trees emit only the changed digits.
    result = subprocess.run([binary], input=b"xrrkdkkjdkq", capture_output=True,
                            timeout=5, check=True)
    frames = [ansi.sub(b"", frame) for frame in result.stdout.split(b"\x1b[?2026l") if frame]
    assert len(frames) == 8, frames
    assert b"Count: 0" in frames[0] and b"Double:" not in frames[0]
    assert frames[1] == b"1"
    assert b"Double: 2" in frames[2]
    assert frames[3:6] == [b"24", b"36", b"24"], frames
    assert frames[-1] == b"3"
    subprocess.run([binary], input=b"d" * 200 + b"q", capture_output=True,
                   timeout=10, check=True)

if __name__ == "__main__":
    test_reactive_tree()
    print("PASS: no-op writes, derived values, conditional children, 200 tree changes")
    for key in (b"q", b"\x03"):
        test_terminal(key)
    print("PASS: initial frame, four single-digit diffs, q, Ctrl+C and terminal restoration")
