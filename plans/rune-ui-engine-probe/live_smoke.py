#!/usr/bin/env python3
"""Drive the live Jac probe from inside a private xvfb-run display."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


TURN = "window turn: retired callback released"
MARKERS = [
    "window invoke 42",
    TURN,
    "window invoke 43",
    "window shutdown: released 1 registered callback(s)",
    "window shutdown: callback registry empty",
    "Live Rune verified both held Jac closures and exactly-once releases",
]


def xdo(*args, check=True):
    return subprocess.run(["xdotool", *args], text=True, stdout=subprocess.PIPE,
                          timeout=5, check=check).stdout.strip()


def wait_for(process, description, predicate):
    end = time.monotonic() + 20
    while time.monotonic() < end:
        if process.poll() is not None:
            raise RuntimeError(f"Jac exited ({process.returncode}) waiting for {description}")
        result = predicate()
        if result:
            return result
        time.sleep(0.05)
    raise RuntimeError(f"Timed out waiting for {description}")


def smoke(executable, library):
    env = os.environ.copy()
    env.pop("WAYLAND_DISPLAY", None)
    env.pop("WAYLAND_SOCKET", None)
    with tempfile.TemporaryDirectory(prefix="rune-live-") as tmp:
        log = Path(tmp) / "window.log"
        with log.open("w") as output:
            process = subprocess.Popen([executable, library, "--live"], env=env,
                                       stdout=output, stderr=subprocess.STDOUT)
        read_log = lambda: log.read_text(errors="replace")
        try:
            window = wait_for(process, "visible Rune window", lambda: xdo(
                "search", "--onlyvisible", "--name", "^Rune callback lifecycle$", check=False))
            xdo("windowfocus", window)
            # Center of the 120x40 Toggle in the fixture's 320x240 window.
            xdo("mousemove", "--window", window, "60", "50", "click", "1")
            wait_for(process, TURN, lambda: TURN in read_log().splitlines())
            xdo("mousemove", "--window", window, "60", "50", "click", "1")
            wait_for(process, "replacement dispatch", lambda: MARKERS[2] in read_log().splitlines())
            xdo("key", "Escape")
            if process.wait(timeout=20) != 0:
                raise RuntimeError(f"Jac exited with status {process.returncode}")
            observed = [line for line in read_log().splitlines()
                        if line.startswith(("window invoke ", "window turn:", "window shutdown:"))
                        or line == MARKERS[-1]]
            if observed != MARKERS:
                raise RuntimeError(f"Unexpected callback lifecycle: {observed!r}")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            print(read_log(), end="", flush=True)


if __name__ == "__main__":
    smoke(*sys.argv[1:])
