"""Audit neojac 0.6.7's cached Rust unit plans for a staged counter project."""
import argparse
import hashlib
import json
from pathlib import Path

from verify_package import (
    COUNTER, PACKAGE, PATCH, PIN, REV, ROOT, TARGET, check_prepared, digest, manifest,
)


def reachable(graph):
    if graph["version"] != 1 or len(graph["roots"]) != 1:
        raise ValueError("expected one Cargo unit graph v1 root")
    pending = graph["roots"].copy()
    seen = set()
    while pending:
        index = pending.pop()
        if type(index) is not int or index < 0 or index >= len(graph["units"]):
            raise ValueError(f"invalid unit index {index}")
        if index not in seen:
            unit = graph["units"][index]
            seen.add(index)
            yield unit
            pending.extend(dep["index"] for dep in unit["dependencies"])


def audit(plan, stage, engine, closure):
    packages = {p["id"]: p for p in plan["meta"]["packages"]}
    units = list(reachable(plan["units"]))
    root = units[0]
    native = stage / PACKAGE / "native/Cargo.toml"
    if Path(packages[root["pkg_id"]]["manifest_path"]) != native:
        # A compiler helper project with no Rune inputs has its own plan.
        if any(packages[u["pkg_id"]]["name"].startswith("rune") for u in units):
            raise ValueError("Rune dependency in an unexpected compiler project")
        return None
    if (packages[root["pkg_id"]]["name"] != "rune_native_proof"
            or root["target"]["kind"] != ["rlib"]):
        raise ValueError("unexpected native library")
    if sorted(root["features"]) != closure["native_features"]:
        raise ValueError("unexpected native features")
    profile = root["profile"]["name"]
    if root["platform"] != TARGET or root["mode"] != "build" or profile not in ("dev", "release"):
        raise ValueError("unexpected native unit")
    expected = closure["rune_crates"]
    vendor = closure["vendor_crates"]
    observed = {}
    for unit in units:
        package = packages[unit["pkg_id"]]
        name = package["name"]
        if name != "rune" and not name.startswith("rune-") and name not in PIN["patches"]:
            continue
        if unit["target"]["kind"] == ["custom-build"]:
            continue
        if name in observed:
            raise ValueError(f"duplicate library unit for {name}")
        if (unit["mode"] != "build" or unit["platform"] != TARGET
                or unit["profile"]["name"] != profile or unit["target"]["kind"] != ["lib"]):
            raise ValueError(f"unexpected library unit for {name}")
        if name in PIN["patches"]:
            source = f'git+{PIN["repository"]}?rev={REV}#{REV}'
            if package["source"] != source or package["version"] != vendor.get(name):
                raise ValueError(f"unexpected vendor source or version for {name}")
        else:
            path = Path(package["manifest_path"]).resolve()
            if (package["source"] is not None or not path.is_relative_to(engine)
                    or name not in expected or package["version"] != expected[name]["version"]):
                raise ValueError(f"unexpected engine source or version for {name}")
            # Cargo metadata unifies a wasm-only Hunspell feature with Linux.
            enabled = [] if name == "rune-spell" else expected[name]["features"]
            if sorted(unit["features"]) != enabled:
                raise ValueError(f"unexpected Linux unit features for {name}")
        observed[name] = sorted(unit["features"])
    missing = (expected.keys() | vendor.keys()) - observed.keys()
    if missing:
        raise ValueError(f"missing library units {sorted(missing)}")
    return {"profile": profile, "reachable_units": len(units),
            "reachable_packages": len({u["pkg_id"] for u in units}), "library_features": observed}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prepared", required=True, type=Path)
    parser.add_argument("--metadata", required=True, type=Path)
    args = parser.parse_args()
    stage = args.prepared.resolve()
    metadata = json.loads(args.metadata.read_bytes())
    if (metadata["revision"] != REV or metadata["patch_sha256"] != digest(PATCH)
            or metadata["verifier_sha256"] != digest(ROOT / "verify_package.py")
            or metadata["inputs_sha256"] != digest(ROOT / "inputs.json")
            or metadata["prepare_view_engine_sha256"] != digest(ROOT / "prepare_view_engine.py")
            or metadata["original_manifest_sha256"] != digest(ROOT / "desktop/Cargo.toml")
            or metadata["closure"]["target"] != TARGET):
        raise ValueError("outdated metadata")
    check_prepared(stage, metadata["staged_inputs_sha256"], metadata["closure"]["staged_lock_sha256"])
    cargo = manifest(stage / PACKAGE / "native/Cargo.toml")
    engine = Path(cargo["dependencies"]["rune"]["path"]).parents[1]
    if engine.name != f"{REV}-{digest(PATCH)[:16]}":
        raise ValueError("unexpected engine path")
    profiles = {}
    for path in sorted((stage / COUNTER / ".jac/build").glob("*/state/rust-plans/*.json")):
        data = path.read_bytes()
        result = audit(json.loads(data), stage, engine, metadata["closure"])
        if result is None:
            continue
        profile = result.pop("profile")
        summary = profiles.setdefault(profile, {"plan_sha256": [], "graph": result})
        if summary["graph"] != result:
            raise ValueError(f"conflicting {profile} plans")
        summary["plan_sha256"].append(hashlib.sha256(data).hexdigest())
    if "release" not in profiles:
        raise ValueError("no release plan")
    print(json.dumps({"profiles": profiles, "metadata_sha256": digest(args.metadata),
                      "verifier_sha256": digest(Path(__file__)), "target": TARGET},
                     indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
