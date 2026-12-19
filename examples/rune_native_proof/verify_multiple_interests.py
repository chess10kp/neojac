"""Run two independent TCP readers through one native Jac X11 window.

The parent exercises both arrival orders. It sends a stray byte to the
retired socket before making the remaining reader ready. The UI task must
advance exactly twice and consume only the live descriptor's input.
"""
import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time

from prepare_view_engine import ROOT, REV, PATCH, prepare
from verify_events import REPO, sources, check_stage, digest

ENTRY = "multiple_interests.jac"
ADAPTERS = [ROOT / name for name in ("reactor.rs", "async_window.rs", "multiple_interests.rs")]
MODULES = {ENTRY: ROOT / ENTRY, "native_ui.jac": REPO / "stdjac/native_ui.jac",
           "impl/native_ui.impl.jac": REPO / "stdjac/impl/native_ui.impl.jac"}


def exercise(binary, first):
    if first not in (0, 1):
        raise ValueError("invalid first reader")
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE"):
        env.pop(name, None)
    with ExitStack() as stack:
        listener = stack.enter_context(socket.socket())
        listener.bind(("127.0.0.1", 0))
        listener.listen(2)
        peers = []
        clients = []
        for _ in range(2):
            peers.append(stack.enter_context(socket.create_connection(listener.getsockname(), timeout=20)))
            client = stack.enter_context(listener.accept()[0])
            client.setblocking(False)
            clients.append(client)
        fds = tuple(client.fileno() for client in clients)
        app = subprocess.Popen([binary, *map(str, fds)], env=env, pass_fds=fds,
                               text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            for client in clients:
                client.close()
            order = [first, 1 - first]
            for i, index in enumerate(order):
                if peers[0].recv(1) != b"W":
                    raise RuntimeError("no watch acknowledgement")
                if i == 1:
                    peers[first].sendall(b"!")
                time.sleep(.25)
                windows = subprocess.check_output(
                    ["xdotool", "search", "--onlyvisible", "--all", "--pid", str(app.pid),
                     "--name", "Jac/Rune async window"], timeout=5).splitlines()
                if len(windows) != 1:
                    raise RuntimeError("expected one visible window")
                peers[index].sendall([b"A", b"B"][index])
            out, err = app.communicate(timeout=10)
        except BaseException as exc:
            if app.poll() is None:
                app.kill()
            out, err = app.communicate()
            raise RuntimeError((str(exc), out, err)) from exc
        return validate(app.returncode, out, err, first)


def validate(code, out, err, first):
    trace = [str([first, 1 - first]), str([0, first + 1, 3])]
    lines = out.splitlines()
    # Two waits of 250 ms would produce about 30 idle turns on a 16 ms tick.
    if (code or lines[:-1] != trace or not lines[-1].isdigit() or int(lines[-1]) > 14 or err):
        raise RuntimeError((code, out, err))
    return {"first": first, "stdout": lines[:-1], "polls_while_waiting": int(lines[-1]),
            "visible_windows": 1, "stderr": err}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="multi-reader-") as tmp:
        stage = Path(tmp) / "stage"
        stage.mkdir()
        prepare(args.rune_source.resolve(), cache, stage)
        with (stage / "desktop/src/lib.rs").open("ab") as host:
            for src in ADAPTERS:
                host.write(b"\n" + src.read_bytes())
        for name, src in MODULES.items():
            dest = stage / name
            dest.parent.mkdir(exist_ok=True)
            dest.write_bytes(src.read_bytes())
        subprocess.run(["cargo", "metadata", "--format-version", "1",
                        "--filter-platform", "x86_64-unknown-linux-gnu"],
                       cwd=stage / "desktop", stdout=subprocess.DEVNULL, check=True, timeout=120)
        expected = sources(stage)
        inputs = [*ADAPTERS, *MODULES.values(), PATCH, Path(__file__).resolve(),
                  ROOT / "prepare_view_engine.py", ROOT / "verify_events.py"]
        inputs.extend(ROOT / name for name in expected if name.startswith("desktop/"))
        record = {"revision": REV, "staged_sha256": expected,
                  "compiler": subprocess.check_output(["neojac", "--version"], text=True).strip(),
                  "sha256": {str(src.relative_to(REPO)): digest(src) for src in inputs}}
        binary = Path(tmp) / "multi-reader"
        subprocess.run(["neojac", "build", "--release", ENTRY, "-o", binary],
                       cwd=stage, stdout=sys.stderr, timeout=1800, check=True)
        check_stage(stage, expected)
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        record.update(binary=digest(binary), runs=[exercise(binary, i) for i in (0, 1)],
                      scope="Linux X11 with two explicit TCP interests and one retirement")
        for name, original in record["sha256"].items():
            if digest(REPO / name) != original:
                raise ValueError(f"source changed during verification: {name}")
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
