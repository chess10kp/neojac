"""Verify owned Rune window-close hooks with X11 window-manager requests."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from verify_component_window import command
from verify_exports import GENERATED, LOCK, REPO, REV, check_prepared, digest, sources, stage_exports
from verify_window_config import STAGED_LOCK
from verify_window_config_live import wait_for

ROOT = Path(__file__).resolve().parent
ENTRY = ROOT / "window_lifecycle.jac"
ADAPTER = ROOT / "window_lifecycle.rs"
HOST = Path("desktop/src/lib.rs")
MANIFEST = Path("desktop/Cargo.toml")
TOOLS = ("verify_window_lifecycle.py", "verify_window_config_live.py",
         "verify_component_window.py", "x11_wm_close.py")
END = ["closed", "quitting", "display closed", "loop returned"]
TRACES = {"allow": ["ready", "close allowed", *END],
          "defer": ["ready", "close deferred", "confirmed", *END]}
TITLES = {mode: f"Jac/Rune guard {mode}" for mode in TRACES}


def fixture_inputs():
    return [ENTRY, ADAPTER, *(ROOT / name for name in TOOLS)]


def exercise_case(binary, work, env, mode):
    out = work / f"{mode}.out"
    err = work / f"{mode}.err"
    args = [binary, "--allow"] if mode == "allow" else [binary]
    with out.open("w") as stdout, err.open("w") as stderr:
        with subprocess.Popen(args, env=env, stdout=stdout, stderr=stderr) as app:
            try:
                def find_client():
                    result = subprocess.run(
                        ["xdotool", "search", "--onlyvisible", "--all", "--pid", str(app.pid),
                         "--name", f"^{TITLES[mode]}$"], capture_output=True, text=True, timeout=3)
                    clients = result.stdout.split()
                    if len(clients) > 1:
                        raise RuntimeError(f"multiple lifecycle clients {clients!r}")
                    return clients[0] if clients else None

                window = wait_for(find_client, "no visible Rune window", app)
                wait_for(lambda: out.read_text().splitlines() == ["ready"], "missing readiness", app)
                if "WM_DELETE_WINDOW" not in command("xprop", "-id", window, "WM_PROTOCOLS"):
                    raise RuntimeError("window does not advertise WM_DELETE_WINDOW")
                command(sys.executable, str(ROOT / "x11_wm_close.py"), window)
                if mode == "defer":
                    wait_for(lambda: out.read_text().splitlines() == TRACES[mode][:2],
                             "deferred close did not leave the window active", app)
                    if find_client() != window:
                        raise RuntimeError("deferred close did not preserve the mapped client")
                    geometry = command("xdotool", "getwindowgeometry", "--shell", window)
                    fields = dict(line.split("=", 1) for line in geometry.splitlines() if "=" in line)
                    x = str(int(fields["WIDTH"]) // 2)
                    y = str(int(fields["HEIGHT"]) // 2)
                    command("xdotool", "windowfocus", window)
                    command("xdotool", "mousemove", "--window", window, x, y, "click", "1")
                if app.wait(timeout=8):
                    raise RuntimeError(f"{mode} process failed with status {app.returncode}")
            finally:
                if app.poll() is None:
                    app.kill()
                    app.wait(timeout=5)
    trace = out.read_text().splitlines()
    if trace != TRACES[mode] or err.read_text():
        raise RuntimeError(f"unexpected {mode} trace {trace!r}, stderr {err.read_text()!r}")
    return {"stdout": trace, "title": TITLES[mode], "wm_close_requests": 1, "same_client_after_defer": mode == "defer",
            "confirmation_clicks": int(mode == "defer"), "exit_status": 0}


def exercise(binary, work):
    env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
    for name in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET"):
        env.pop(name, None)
    with subprocess.Popen(["xfwm4", "--compositor=off"], env=env, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL) as manager:
        try:
            wait_for(lambda: "window id #" in command("xprop", "-root", "_NET_SUPPORTING_WM_CHECK"),
                     "window manager did not start", manager)
            cases = {mode: exercise_case(binary, work, env, mode) for mode in TRACES}
        finally:
            if manager.poll() is None:
                manager.terminate()
                try:
                    manager.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    manager.kill()
    return {"binary_sha256": digest(binary), "cases": cases,
            "scope": "Native X11 close requests, deferred confirmation and lifecycle callbacks."}


def build(source, rustdoc, stage, binary):
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    record = stage_exports(source.resolve(), cache, stage, rustdoc)
    with (stage / HOST).open("ab") as host:
        host.write(b"\n" + ADAPTER.read_bytes())
    entry = stage / ENTRY.name
    shutil.copyfile(ENTRY, entry)
    record["sha256"].update({str(path.relative_to(REPO)): digest(path) for path in fixture_inputs()})
    staged = sources(stage)
    record["staged_sha256"] = staged | {ENTRY.name: digest(entry)}
    for when in ("before", "after"):
        check_prepared(staged, stage, record["allowed_locks"])
        if digest(entry) != record["sha256"][str(ENTRY.relative_to(REPO))]:
            raise ValueError("unexpected staged lifecycle fixture")
        record[f"lock_{when}_sha256"] = digest(stage / LOCK)
        if when == "before":
            subprocess.run(["neojac", "build", "--release", ENTRY.name, "-o", binary],
                           cwd=stage, check=True, stdout=sys.stderr, timeout=1800)
    record["compiler"] = subprocess.check_output(["neojac", "--version"], text=True, timeout=30).strip()
    return record


def validate_record(record, compiler):
    build_inputs = [ROOT / name for name in ("verify_exports.py", "generate_exports.py",
                    "prepare_view_engine.py", "rune-view-outcomes.patch")]
    generated = [GENERATED / name for name in ("exports.rs", "inventory.json", "import_smoke.jac",
                 "rust_only.rs")]
    desktop = [path for path in (ROOT / "desktop").rglob("*")
               if path.is_file() and "target" not in path.relative_to(ROOT).parts]
    required = {str(path.relative_to(REPO)): digest(path)
                for path in fixture_inputs() + build_inputs + generated + desktop}
    if record["sha256"] != required:
        raise ValueError("unexpected window lifecycle inputs")
    staged = dict(record["staged_sha256"])
    manifest = staged.pop(str(MANIFEST), "")
    expected = {str(path.relative_to(ROOT)): digest(path) for path in desktop
                if path.relative_to(ROOT) not in {MANIFEST, LOCK}}
    host = ((ROOT / HOST).read_bytes() + (GENERATED / "exports.rs").read_bytes()
            + b"\n" + ADAPTER.read_bytes())
    expected[str(HOST)] = hashlib.sha256(host).hexdigest()
    expected["import_smoke.jac"] = digest(GENERATED / "import_smoke.jac")
    expected[ENTRY.name] = digest(ENTRY)
    if not re.fullmatch("[a-f0-9]{64}", manifest) or staged != expected:
        raise ValueError("unexpected window lifecycle stage")
    locks = [digest(ROOT / LOCK), STAGED_LOCK]
    inventory = json.loads((GENERATED / "inventory.json").read_text())
    if (record["revision"] != REV or record["compiler"] != compiler
            or record["allowed_locks"] != locks
            or any(record[f"lock_{when}_sha256"] not in locks for when in ("before", "after"))
            or record["rustdoc_sha256"] != inventory["rustdoc_sha256"]
            or record["counts"] != inventory["counts"]
            or record["inventory_target"] != inventory["target"]):
        raise ValueError("unexpected window lifecycle release")
    live = record["live"]
    cases = {mode: {"stdout": trace, "title": TITLES[mode], "wm_close_requests": 1, "same_client_after_defer": mode == "defer",
                    "confirmation_clicks": int(mode == "defer"), "exit_status": 0}
             for mode, trace in TRACES.items()}
    if not re.fullmatch("[a-f0-9]{64}", live["binary_sha256"]) or live["cases"] != cases:
        raise ValueError("unexpected window lifecycle execution")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path, nargs="?", help="replay an existing executable")
    parser.add_argument("--rune-source", type=Path)
    parser.add_argument("--rustdoc", type=Path)
    parser.add_argument("--binary-out", type=Path)
    args = parser.parse_args()
    if args.binary and (args.rune_source or args.rustdoc or args.binary_out):
        parser.error("choose either an existing binary or release build arguments")
    if not args.binary and (not args.rune_source or not args.rustdoc):
        parser.error("a release build requires --rune-source and --rustdoc")
    with tempfile.TemporaryDirectory(prefix="rune-window-lifecycle-") as directory:
        work = Path(directory)
        binary = args.binary.resolve() if args.binary else work / "window-lifecycle"
        try:
            record = {} if args.binary else build(args.rune_source, args.rustdoc, work / "stage", binary)
            if args.binary_out:
                shutil.copy2(binary, args.binary_out)
            live = exercise(binary, work)
            result = live if args.binary else record | {"live": live}
            if not args.binary:
                validate_record(result, record["compiler"])
            print(json.dumps(result, indent=2, sort_keys=True))
        except Exception:
            for path in sorted((*work.glob("*.out"), *work.glob("*.err"))):
                print(f"{path.name}: {path.read_text()}", file=sys.stderr)
            raise


if __name__ == "__main__":
    main()
