# Headless Rune Kit gallery

This [Jac app](main.jac) imports `AccordionItem`, `ListItem` and `Divider`
from the expanded `rune_api.native` package. It builds an expanded section,
a divider and a grouped list with a selected item. Each tree goes through
Rune's headless runtime. The app checks that the keyed widget has a finite
layout center before printing its name.

## Stage and build

Use the [Linux environment](../rune_native_proof/README.md), a local
checkout containing the pinned Rune revision in `RUNE_SOURCE`, and the
matching [rustdoc JSON directory](../rune_native_proof/generated_exports/README.md)
in `DOCS`. Run from the repository root with Python 3.11 or newer.

```sh
set -e
WORK=$(mktemp -d)
python3 examples/rune_native_proof/stage_rune_api.py \
  --consumer examples/rune_gallery --rune-source "$RUNE_SOURCE" \
  --rustdoc "$DOCS" --output "$WORK/stage" > "$WORK/inputs.json"
(cd "$WORK/stage/examples/rune_gallery" && neojac build --release gallery -o "$WORK/gallery")
"$WORK/gallery"
```

The expected output is

```text
AccordionItem
Divider
ListItem
```

The [staging utility](../rune_native_proof/stage_rune_api.py) checks the
generated inventory against rustdoc, applies the pinned engine patch and
appends the generated declarations to a private copy of the native crate.
It copies the library and consumer at the same relative paths, retaining
their manifests and leaving both original project directories unchanged.
Building the gallery directly in the repository skips these extra exports.
The JSON report lists the staged paths, source hashes and Cargo metadata.
It records staging only. Run the executable separately to check layout.

## Use another app

Create a standalone project in this repository. Reference
[the library](../../libraries/rune_api) through a relative `[packages]`
path in `jac.toml`, as in [this manifest](jac.toml). Pass the project
directory as `--consumer`, then build its own app target from the staged
copy. The tool rejects additional local path dependencies and project
symlinks. Use an unused output path or omit `--output` to create a unique
directory in the Rune build cache. Remove the staged copy when finished.

Only the declarations in [exports.rs](../rune_native_proof/generated_exports/exports.rs)
are added. Some types require adapters for particular methods, and the
[separate inventory](../rune_native_proof/generated_exports/inventory.json)
explains omissions. Staging alone does not demonstrate callability.

## Verify release execution

To record evidence after staging, use the same environment and variables.
The verifier regenerates a reference tree and compares the library, lockfile,
consumer and expanded Rust sources before and after the build. It checks all
three output lines and records the compiler version and binary SHA-256.
Omit `--prepared` for a fresh temporary build.

```sh
python3 examples/rune_native_proof/verify_gallery.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" \
  --prepared "$WORK/stage" --binary-out "$WORK/gallery" > "$WORK/gallery.json"
```

From `examples/rune_native_proof`, run
`python3 -m unittest test_stage_rune_api test_verify_gallery` for the
lightweight path, hash and output checks.

The [recorded Linux run](../rune_native_proof/gallery-evidence.json)
includes the package closure, staged sources, executable hash and all
three successful layouts.
