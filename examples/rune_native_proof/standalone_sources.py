"""Fingerprint the Jac files actually compiled by the standalone gates."""
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[1]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def module_imports(modules):
    """Render stdjac wires as imports for fixtures outside its project graph."""
    needed = set(modules)
    if not any(name.startswith("native_") for name in needed):
        return {}
    graph = json.loads(subprocess.check_output(
        ["neojac", "arch", "native", "--json"], cwd=REPO / "stdjac", text=True, timeout=30))
    if graph["errors"]:
        raise ValueError("invalid stdjac architecture")
    imports = {f"{name}.jac": "" for name in needed}
    for arrow in graph["arrows"]:
        for wire in arrow["flows"]:
            source = wire["from"].removeprefix("module:")
            dest = wire["to"].removeprefix("module:")
            if dest not in needed or wire["how"] != "wire":
                continue
            if source not in needed or wire["target"] or not wire["names"]:
                raise ValueError(f"unresolved standalone import {source} to {dest}")
            imports[f"{dest}.jac"] += f"import from {source} {{ {', '.join(wire['names'])} }}\n"
    return {name: text.encode() for name, text in imports.items()}


def stage_sources(stage, entry, modules, verifier):
    (stage / "impl").mkdir()
    sources = {ROOT / entry: stage / entry}
    for module in modules:
        for name in (f"{module}.jac", f"impl/{module}.impl.jac"):
            sources[REPO / "stdjac" / name] = stage / name
    imports = module_imports(modules)
    for original, staged in sources.items():
        staged.write_bytes(imports.get(original.name, b"") + original.read_bytes())
    if imports:
        graph = REPO / "stdjac/archwire.jac"
        sources[graph] = graph
    for script in (Path(__file__).resolve(), Path(verifier).resolve()):
        sources[script] = script
    pairs = {str(original.relative_to(REPO)): (original, staged)
             for original, staged in sources.items()}
    hashes = {name: digest(original) for name, (original, _) in pairs.items()}
    compiled = {name: digest(staged) for name, (_, staged) in pairs.items()}

    def checked_hashes():
        for name, (original, staged) in pairs.items():
            if digest(staged) != compiled[name] or digest(original) != hashes[name]:
                raise ValueError(f"source changed during verification: {name}")
        return hashes

    return checked_hashes
