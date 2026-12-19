"""Stage a standalone Jac app with the expanded Rune native library.

The output directory is retained for normal neojac commands. An existing
directory is never overwritten. The caller owns cleanup after use.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import tempfile

from verify_exports import stage_exports
from verify_package import PACKAGE, REPO, ROOT, TARGET, check_closure, digest, manifest


def consumer_path(app):
    """Preserve the relative dependency path and the consumer's manifest."""
    spec = manifest(app / "jac.toml").get("packages", {})
    dependency = spec.get("rune_api")
    path = dependency.get("path") if isinstance(dependency, dict) else None
    if not isinstance(path, str) or Path(path).is_absolute() or (app / path).resolve() != REPO / PACKAGE:
        raise ValueError("app must reference this rune_api through a relative package path")
    for name, dependency in spec.items():
        if name != "rune_api" and isinstance(dependency, dict) and "path" in dependency:
            raise ValueError(f"additional path dependency requires manual staging: {name}")
    if not app.is_relative_to(REPO):
        raise ValueError("consumer must be a project in this repository")
    relative = app.relative_to(REPO)
    if not relative.parts or relative.is_relative_to(PACKAGE) or PACKAGE.is_relative_to(relative):
        raise ValueError("choose a standalone app separate from the library")
    return relative


def copy_project(source, destination, *, library=False):
    def ignore(directory, names):
        omitted = {".git", ".jac", "dist", "target", "__pycache__"}
        if library and Path(directory) == source:
            omitted.add("native")
        for name in set(names) - omitted:
            path = Path(directory) / name
            if path.is_symlink():
                raise ValueError(f"project symlink cannot be relocated: {path}")
        return omitted
    shutil.copytree(source, destination, ignore=ignore)


def populate(source, rustdoc, app, cache, stage):
    relative = consumer_path(app)
    if stage.is_relative_to(app) or stage.is_relative_to(REPO / PACKAGE):
        raise ValueError("stage must be outside the app and library")
    # Reuse the standalone import probe's exact validation and append logic.
    exports = stage_exports(source, cache, stage, rustdoc)
    if exports["inventory_target"] != TARGET:
        raise ValueError("incorrect rustdoc target")
    (stage / "import_smoke.jac").unlink()
    library = stage / PACKAGE
    consumer = stage / relative
    copy_project(REPO / PACKAGE, library, library=True)
    (stage / "desktop").rename(library / "native")
    copy_project(app, consumer)
    requested = manifest(consumer / "jac.toml")["packages"]["rune_api"]["path"]
    if (consumer / requested).resolve() != library:
        raise ValueError("staged dependency escapes the package tree")
    closure = check_closure(stage, cache)
    files = {str(p.relative_to(stage)): digest(p) for p in sorted(stage.rglob("*")) if p.is_file()}
    return {"stage": str(stage), "consumer": str(consumer), "package": str(library),
            "revision": exports["revision"], "rustdoc_sha256": exports["rustdoc_sha256"],
            "counts": exports["counts"], "closure": closure, "staged_sha256": files,
            "tools_sha256": {name: digest(ROOT / name) for name in
                             ("stage_rune_api.py", "verify_package.py", "verify_exports.py",
                              "generate_exports.py", "prepare_view_engine.py", "rune-view-outcomes.patch",
                              "generated_exports/exports.rs", "generated_exports/inventory.json")}}


def create(source, rustdoc, app, cache, output=None):
    if output is None:
        cache.mkdir(parents=True, exist_ok=True)
        stage = Path(tempfile.mkdtemp(dir=cache, prefix="rune-api-"))
    else:
        stage = output
        stage.mkdir(parents=True, exist_ok=False)
    try:
        return populate(source, rustdoc, app, cache, stage)
    except BaseException:
        shutil.rmtree(stage)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rune-source", type=Path, required=True)
    parser.add_argument("--rustdoc", type=Path, required=True)
    parser.add_argument("--consumer", type=Path, default=REPO / "examples/rune_gallery")
    parser.add_argument("--output", type=Path, help="new directory, defaults to a unique cache path")
    args = parser.parse_args()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")).resolve() / "rune-frames"
    result = create(args.rune_source.resolve(), args.rustdoc.resolve(), args.consumer.resolve(),
                    cache, args.output.resolve() if args.output else None)
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
