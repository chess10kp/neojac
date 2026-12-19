"""Drive a Jac timer and loopback TCP completion through a real Rune window."""
import argparse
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

ENTRY = "async_window.jac"
ADAPTERS = [ROOT / "reactor.rs", ROOT / "async_window.rs"]
MODULES = {ENTRY: ROOT / ENTRY, "native_ui.jac": REPO / "stdjac/native_ui.jac",
           "impl/native_ui.impl.jac": REPO / "stdjac/impl/native_ui.impl.jac"}
TRACE = ["[0, 1, 2]", "['timer', 'reader']"]


def exercise(binary):
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "RUNE_PROBE_CLOSE"):
        env.pop(name, None)
    with socket.socket() as server:
        server.bind(("127.0.0.1", 0))
        server.listen(1)
        with socket.create_connection(server.getsockname(), timeout=20) as peer:
            with server.accept()[0] as client:
                client.setblocking(False)
                fd = client.fileno()
                app = subprocess.Popen([binary, str(fd), str(fd)], env=env, pass_fds=(fd,),
                                       text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                try:
                    client.close()
                    if peer.recv(1) != b"W":
                        raise RuntimeError("no watch acknowledgement")
                    # Leave the window idle with no timer due before sending input.
                    time.sleep(.25)
                    windows = subprocess.check_output(
                        ["xdotool", "search", "--onlyvisible", "--all", "--pid", str(app.pid),
                         "--name", "Jac/Rune async window"], timeout=5).splitlines()
                    if len(windows) != 1:
                        raise RuntimeError("expected one visible window")
                    peer.sendall(b"R")
                    out, err = app.communicate(timeout=10)
                except BaseException as exc:
                    if app.poll() is None:
                        app.kill()
                    out, err = app.communicate()
                    raise RuntimeError((str(exc), out, err)) from exc
                lines = out.splitlines()
                if (app.returncode or lines[:-1] != TRACE or not lines[-1].isdigit() or int(lines[-1]) > 14
                        or "panic" in err.lower() or "shutdown failed" in err):
                    raise RuntimeError((app.returncode, out, err))
                return {"stdout": lines[:-1], "polls_while_waiting": int(lines[-1]), "stderr": err, "visible_windows": len(windows)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--binary-out", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--prepared", type=Path)
    mode.add_argument("--stage-only", type=Path)
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache, prefix="window-async-") as tmp:
        stage = args.stage_only.resolve() if args.stage_only else Path(tmp) / "stage"
        stage.mkdir()
        prepare(args.rune_source.resolve(), cache, stage)
        with (stage / "desktop/src/lib.rs").open("ab") as host:
            for src in ADAPTERS:
                host.write(b"\n" + src.read_bytes())
        for name, src in MODULES.items():
            dest = stage / name
            dest.parent.mkdir(exist_ok=True)
            shutil.copyfile(src, dest)
        subprocess.run(["cargo", "metadata", "--format-version", "1",
                        "--filter-platform", "x86_64-unknown-linux-gnu"],
                       cwd=stage / "desktop", stdout=subprocess.DEVNULL, check=True, timeout=120)
        if args.stage_only:
            return
        expected = sources(stage)
        inputs = [*ADAPTERS, *MODULES.values(), PATCH, Path(__file__).resolve(),
                  ROOT / "prepare_view_engine.py", ROOT / "verify_events.py"]
        inputs.extend(ROOT / name for name in expected if name.startswith("desktop/"))
        record = {"revision": REV, "staged_sha256": expected,
                  "compiler": subprocess.check_output(["neojac", "--version"], text=True).strip(),
                  "sha256": {str(src.relative_to(REPO)): digest(src) for src in inputs}}
        build = args.prepared.resolve() if args.prepared else stage
        check_stage(build, expected)
        binary = Path(tmp) / "async-window"
        subprocess.run(["neojac", "build", "--release", ENTRY, "-o", binary],
                       cwd=build, stdout=sys.stderr, timeout=1800, check=True)
        check_stage(build, expected)
        if args.binary_out:
            shutil.copy2(binary, args.binary_out)
        record.update(binary=digest(binary), runs=[exercise(binary) for _ in range(2)],
                      scope="Linux X11 with one explicit timer and one TCP reader")
        print(json.dumps(record, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
