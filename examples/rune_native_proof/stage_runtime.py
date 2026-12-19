"""Stage a Linux Jac application with the component runtime and Rune adapters."""
import argparse
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from standalone_sources import module_imports
from stage_rune_api import populate
from verify_gallery import source_hashes, check_stage
from verify_package import ROOT, REPO, PACKAGE, digest
from verify_component_window import exercise

DEFAULT = REPO / "examples/rune_live"
MODULES = ("native_ui", "native_tasks", "native_driver", "native_collections", "native_records", "native_scheduler",
           "native_jobs", "native_sockets", "native_asyncio", "native_async_effects")
EXTENSIONS = ("reactor.rs", "async_window.rs", "multiple_interests.rs", "event_adapter.rs", "context_adapter.rs",
              "window_config.rs", "window_services.rs", "runtime_controls.rs", "editor_adapter.rs",
              "chord_adapter.rs", "window_lifecycle.rs")


def package_wires(module, data, wires):
    """Move local fixture imports into the staged library's architecture."""
    def wire(match):
        source, names = match.groups()
        if source not in (*MODULES, "native", "desktop_asyncio", "desktop_scheduler"):
            return match.group()
        members = [x.strip() for x in names.rstrip().removesuffix(",").split(",")]
        if not all(name.isidentifier() for name in members):
            raise ValueError(f"review imports from {source} in {module}")
        wires.append(f"    {source} ++> {module} {{ {', '.join(members)} }}")
        return ""

    return re.sub(r"^import from (\w+) \{([^{}]*)\}\n", wire, data.decode(), flags=re.M).encode()


def attach(stage):
    library = stage / PACKAGE
    files = [ROOT / "desktop_driver.jac", ROOT / "event_handlers.jac", ROOT / "desktop_scheduler.jac",
             ROOT / "desktop_asyncio.jac"]
    files += [ROOT / "markup_tree.jac", ROOT / "markup.jac",
              ROOT / "impl/markup_tree.impl.jac", ROOT / "impl/markup.impl.jac"]
    for module in MODULES:
        files += [REPO / f"stdjac/{module}.jac", REPO / f"stdjac/impl/{module}.impl.jac"]
    imports = module_imports(MODULES)
    wires = []
    for src in files:
        dest = library / ("impl" if ".impl." in src.name else "") / src.name
        data = imports.get(src.name, b"") + src.read_bytes()
        if src.name in {"event_handlers.jac", "desktop_scheduler.jac", "desktop_asyncio.jac"}:
            if data.count(b"import from desktop {") != 1:
                raise ValueError("review native module imports")
            data = data.replace(b"import from desktop {", b"import from native {")
        if ".impl." not in src.name:
            data = package_wires(src.stem, data, wires)
        with dest.open("xb") as target:
            target.write(data)
    runtime = " | ".join(module for module in MODULES if module != "native_ui")
    layers = (
        "graph layers {\n"
        "    __init__ | native | desktop_driver | desktop_asyncio | desktop_scheduler | event_handlers;\n\n"
        '    """The native component runtime and its drivers, hooks and schedulers."""\n'
        f"    layer native_runtime {{ native_ui | {runtime}; }}\n\n"
        '    """JSX markup read into a tree and built into Rune elements."""\n'
        "    layer markup { markup_tree | markup; }\n"
        "}\n"
    )
    wires.insert(0, "    edge NativeRuntime: native_runtime --> desktop_driver | desktop_asyncio | desktop_scheduler | event_handlers;\n")
    wires.insert(1, "    edge MarkupInputs: native | native_runtime --> markup;\n")
    wires += ["    native ++> markup { El, tok_accent, col, el, text, on_press }",
              "    native_ui ++> markup { NativeRoot, dispatch }",
              "    markup_tree ++> markup { Node, parse_markup }"]
    # The library's own archwire already wires the native crate into the facade.
    graph_file = library / "archwire.jac"
    if "native ++> __init__ { El, col, el, text, on_press }" not in graph_file.read_text():
        raise ValueError("expected the facade wire in the library archwire")
    wires.append("    native ++> __init__ { El, col, el, text, on_press }")
    graph_file.write_text(layers + "\ngraph import {\n" + "\n".join(wires) + "\n}\n")
    # Convert the standalone fixtures to project layout inside the new copy.
    subprocess.run(["neojac", "fmt", "--fix", "archwire.jac", "desktop_driver.jac", "event_handlers.jac", "desktop_scheduler.jac",
                    "desktop_asyncio.jac", "markup.jac", "markup_tree.jac", *[f"{name}.jac" for name in MODULES]], cwd=library, stdout=sys.stderr, check=True, timeout=60)
    with (library / "native/src/lib.rs").open("ab") as host:
        for name in EXTENSIONS:
            files.append(ROOT / name)
            host.write(b"\n" + files[-1].read_bytes())
    return files + [REPO / "stdjac/archwire.jac", ROOT / "standalone_sources.py"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--consumer", type=Path, default=DEFAULT)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--output", type=Path, help="new directory for the standalone package and app")
    parser.add_argument("--test-live", action="store_true", help="build the example and run X11 clicks")
    parser.add_argument("--binary-out", type=Path, help="retain the tested executable")
    parser.add_argument("--prepared", type=Path, help="reuse a verified copy for --test-live")
    args = parser.parse_args()
    if args.binary_out and not args.test_live:
        parser.error("--binary-out requires --test-live")
    if args.test_live and args.consumer.resolve() != DEFAULT:
        parser.error("--test-live expects the example application")
    if args.prepared and (args.output or not args.test_live):
        parser.error("--prepared requires --test-live and is incompatible with --output")
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    if args.output:
        stage = args.output.resolve()
        stage.mkdir(parents=True, exist_ok=False)
    else:
        stage = Path(tempfile.mkdtemp(dir=cache, prefix="runtime-"))
    completed = False
    try:
        report = populate(args.rune_source.resolve(), args.rustdoc.resolve(),
                          args.consumer.resolve(), cache, stage)
        inputs = attach(stage)
        inputs.extend([Path(__file__).resolve(), ROOT / "verify_gallery.py",
                       ROOT / "verify_component_window.py", ROOT / "verify_window.py"])
        report.update(staged_sha256=source_hashes(stage),
                      compiler=subprocess.check_output(["neojac", "--version"], text=True).strip(),
                      runtime_sha256={str(p.relative_to(REPO)): digest(p) for p in inputs})
        if args.test_live:
            build = args.prepared.resolve() if args.prepared else stage
            check_stage(build, report["staged_sha256"])
            with tempfile.TemporaryDirectory(dir=cache) as output:
                out = Path(output)
                binary = out / "live"
                subprocess.run(["neojac", "build", "--release", "live", "-o", binary],
                               cwd=build / DEFAULT.relative_to(REPO), timeout=1800, check=True,
                               stdout=sys.stderr)
                check_stage(build, report["staged_sha256"])
                report["window"] = exercise(binary, out)
                env = dict(os.environ, XDG_SESSION_TYPE="x11", RUNE_PERF_WARN="0")
                for name in ("RUNE_PROBE_CLOSE", "WAYLAND_DISPLAY", "WAYLAND_SOCKET"):
                    env.pop(name, None)
                run = subprocess.run([binary, "--async-demo"], cwd=out, capture_output=True,
                                     env=env, text=True, timeout=20)
                if run.returncode or run.stderr or run.stdout.splitlines() != ["[0, 1, 2]", "cancelled"]:
                    raise RuntimeError((run.returncode, run.stdout, run.stderr))
                report["async_demo"] = run.stdout.splitlines()
                if args.binary_out:
                    shutil.copy2(binary, args.binary_out)
            for key in ("stage", "consumer", "package"):
                del report[key]
        print(json.dumps(report, indent=2, sort_keys=True))
        completed = True
    finally:
        if not completed or (args.test_live and not args.output):
            shutil.rmtree(stage)


if __name__ == "__main__":
    main()
