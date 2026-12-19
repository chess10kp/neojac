"""Stage the local stdjac module alongside plain Jac factories and run native gates."""
import argparse
from collections import Counter
import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from builder_cases import generate
from prepare_view_engine import PATCH, REV, ROOT, prepare

REPO = ROOT.parents[1]
PROFILE = "rune: no defaults + embedded-fonts + view patch; rune-kit: no defaults"
DIRECT = {
    "rune::El": """nowrap selectable truncate opacity key label size center child focusable
        disabled aria_disabled busy invalid read_only checked required radius clip_rounded
        pixel_snap instant_changes scale rotate offset scroll_margin w_full h_full items_center
        justify_center gap px py min_w min_h""".split(),
    "rune_kit::Kit": ["neutral"],
    "rune_kit::Switch": ["new", "label", "build"],
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def coverage(directory, target):
    metadata = [directory / name for name in ("rune.json", "rune_kit.json")]
    for path in metadata:
        doc = json.loads(path.read_text())
        if doc["target"]["triple"] != target or doc["index"][str(doc["root"])]["name"] != path.stem:
            raise ValueError(f"unexpected crate or target in {path}")
    report = json.loads(subprocess.check_output([
        sys.executable, REPO / "plans/rune-ui-inventory.py", "--revision", REV,
        "--target", target, "--profile", PROFILE, *metadata,
    ]))
    counts = Counter(call["path"] for call in report["callables"])
    for required in ("rune::Cx::view_pass_id", "rune::Cx::on_view_outcome",
                     "rune::Tx::commit_while_hidden"):
        if counts[required] != 1:
            raise ValueError(f"missing engine patch method {required}")
    # Restrict the check to the straight-line builders exercised by this fixture.
    source = (ROOT / "component_rune.jac").read_text()
    calls = {}
    for family, variables in [("rune::El", "title|button|panel"),
                              ("rune_kit::Kit", "kit"), ("rune_kit::Switch", "toggle")]:
        builders = re.findall(rf"^    (?:{variables}) = ([^;]+);", source, re.M)
        calls[family] = set(re.findall(r"\.(\w+)\(", " ".join(builders))) - {"key"}
    # Both the button and the built Switch use El.key.
    if "el().key(" in source:
        calls["rune::El"].add("key")
    code, matrix = generate(json.loads(metadata[0].read_text()))
    if (ROOT / "builder_matrix.jac").read_text() != code:
        raise ValueError("regenerate builder_matrix.jac from matching metadata")
    if "    print(run_builders());" not in source:
        raise ValueError("missing builder gate")
    for family, methods in DIRECT.items():
        if set(methods) != calls[family]:
            raise ValueError(f"review changed calls on {family}: {calls[family] ^ set(methods)}")
        matrix[family] = sorted(set(matrix.get(family, [])) | set(methods))
    for family, methods in matrix.items():
        for method in methods:
            if counts[f"{family}::{method}"] != 1:
                raise ValueError(f"missing or ambiguous public method {family}::{method}")
    return {
        "profile": PROFILE, "target": target,
        "metadata": {p.name: digest(p) for p in metadata},
        "local_callables": len(report["callables"]),
        "public_uses": len(report["public_uses"]),
        "families": {k: {"total": report["callable_counts"][k], "direct": v}
                     for k, v in matrix.items()},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path)
    parser.add_argument("--binary-out", type=Path, help="retain the tested executable for X11 input")
    parser.add_argument("--prepared", type=Path, help="reuse a matching prepared build directory")
    parser.add_argument("--rustdoc", type=Path, help="directory with matching rune and rune_kit JSON")
    args = parser.parse_args()
    if (args.rustdoc or args.prepared or args.binary_out) and not args.rune_source:
        parser.error("--rustdoc and --prepared require --rune-source")
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "rune-frames"
    cache.mkdir(parents=True, exist_ok=True)
    evidence = {"compiler": subprocess.check_output(["neojac", "--version"], text=True).strip()}
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        stage = Path(tmp)
        files = [REPO / "stdjac/native_ui.jac", REPO / "stdjac/impl/native_ui.impl.jac",
                 ROOT / "component_runtime.jac", *sorted((ROOT / "headless").glob("*.*"))]
        (stage / "impl").mkdir()
        for src in files[:3]:
            shutil.copyfile(src, stage / ("impl" if ".impl." in src.name else "") / src.name)
        shutil.copytree(ROOT / "headless", stage / "headless")
        trace = subprocess.check_output(["neojac", "run", "component_runtime.jac"], cwd=stage, text=True)
        if trace.splitlines()[-1:] != ["component runtime passed"]:
            raise RuntimeError(trace)
        evidence["headless"] = trace.splitlines()
        if args.rune_source:
            prepare(args.rune_source.resolve(), cache.resolve(), stage)
            files.extend([ROOT / "component_rune.jac", ROOT / "desktop/src/lib.rs",
                          ROOT / "desktop/Cargo.toml", ROOT / "builder_matrix.jac",
                          ROOT / "builder_cases.py", ROOT / "desktop/Cargo.lock", PATCH])
            shutil.copyfile(ROOT / "component_rune.jac", stage / "component_rune.jac")
            shutil.copyfile(ROOT / "builder_matrix.jac", stage / "builder_matrix.jac")
            build = stage
            if args.prepared:
                build = args.prepared.resolve()
                sources = [stage / "builder_matrix.jac", stage / "component_rune.jac", stage / "native_ui.jac",
                           stage / "impl/native_ui.impl.jac", *sorted((stage / "desktop").rglob("*"))]
                for src in sources:
                    if src.is_file() and digest(src) != digest(build / src.relative_to(stage)):
                        raise ValueError(f"stale prepared source {src.relative_to(stage)}")
            binary = stage / "component-rune"
            subprocess.run(["neojac", "build", "--release", "component_rune.jac", "-o", binary],
                           cwd=build, check=True, timeout=1800)
            output = subprocess.check_output([binary], cwd=stage, text=True, timeout=60).splitlines()
            if output != ["1", "2", "3", "4",
                          "['+0', '-0', '+1', '-1', '+2', '-2', '+3', '-3', '+4', '-4']",
                          "center=(160, 120)", "279", "abc日"]:
                raise RuntimeError(output)
            evidence.update(revision=REV, rune=output, binary=digest(binary))
            if args.binary_out:
                shutil.copy2(binary, args.binary_out)
            if args.rustdoc:
                evidence["coverage"] = coverage(args.rustdoc, "x86_64-unknown-linux-gnu")
        files.extend([Path(__file__).resolve(), ROOT / "prepare_view_engine.py",
                      REPO / "plans/rune-ui-inventory.py"])
        evidence["sha256"] = {str(f.relative_to(REPO)): digest(f) for f in files}
    print(json.dumps(evidence, indent=2))


if __name__ == "__main__":
    main()
