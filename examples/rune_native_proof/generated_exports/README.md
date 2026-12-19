# Rune public type exports

These files extend the staged proof's Rust facade with ordinary `pub use`
declarations. The [inventory](inventory.json) lists candidate names, additional
public paths for the same definition, generic parameter names where available,
and the reason for each omission from the Jac probe. One entry represents one
definition within an input crate. Method coverage is tracked separately in
[API_INVENTORY.md](../API_INVENTORY.md).

## Reproduce the inventory

Use the public Rune and rune-kit rustdoc JSON from the patched Linux build
at revision `41cfc073ca5845f1d689a41535d796f37a8f7eba`. The two JSON hashes
and target are recorded in the inventory. Run these commands from
`examples/rune_native_proof`.

```sh
python3 generate_exports.py /path/to/target/doc --check
python3 -m unittest -v test_generate_exports test_verify_exports
```

Omit `--check` to regenerate the four output files. The generator follows
public paths from each crate root. A public reexport can make an item reachable
through a shorter name even when its defining module is private. It chooses
the shortest reachable path, breaking ties alphabetically. Name collisions
with the proof host or another export get a Rune or RuneKit prefix and a
numeric suffix when needed. The host import reader supports the flat and
grouped forms used in this proof.

## Verify a release build

In the [Linux build environment](../README.md), run the verifier with Python
3.11 or later. It checks generated inputs against both rustdoc files, stages
the patched proof, appends the candidate declarations, builds and runs the
Jac probe, then emits JSON evidence on standard output.

```sh
python3 verify_exports.py --rune-source /path/to/rune --rustdoc /path/to/target/doc \
  --binary-out /tmp/rune-imports > /tmp/export-evidence.json
```

Omit `--binary-out` to discard the executable after verification. To reuse a
prepared build directory, add `--prepared "$STAGE"`. The verifier compares
the smoke source and native crate files against fresh staging before and
after building. Cargo can update the staged lockfile when Git dependencies
change to local paths. The report records both lockfile hashes.

## Stage the probe manually

Start with a fresh staged proof directory containing the prepared `desktop`
crate. The following commands append the generated declarations to that
private copy and place the Jac probe beside it. Set `STAGE` to the absolute
path of the copy. The repository's `desktop` is a link to the library.

```sh
cat generated_exports/exports.rs >> "${STAGE:?}/desktop/src/lib.rs"
cp generated_exports/import_smoke.jac "$STAGE/"
(cd "$STAGE" && neojac build --release import_smoke.jac -o import-smoke && ./import-smoke)
```

The probe imports names and prints `Rune imports loaded`. A successful run
would verify that the compiler accepts that import list. Construction, layout,
callbacks and ownership each need their own tests.

| Status | Definitions | Treatment |
| --- | ---: | --- |
| probe | 355 | 226 Rune and 129 rune-kit non-generic structs and enums in `exports.rs` and `import_smoke.jac` |
| existing | 28 | Already exposed through the proof host |
| rust_only | 173 | Optional `rust_only.rs` keeps 51 generic declarations intact, 114 dependency types with unknown parameters, 7 other type aliases and one failed Jac binding |
| excluded | 6 | Five traits and one deprecated enum |

The initial import build on neojac 0.6.7 failed with E5190 for
`rune::clipboard::MemoryClipboard`. The generated Rust conversion of
`text() -> Option<Zeroizing<String>>` attempted to move the inner string through
`Deref` with `into_bytes` and `into_boxed_str` (Rust E0507). This type stays
in the Rust-only output pending a compiler fix for owned string conversions.

The optional declarations can be appended alongside `exports.rs` for a Rust
build. They preserve upstream generics, including lifetimes, without selecting
concrete type arguments. The Jac smoke source leaves those names out.
The inventory separately records 23 external modules and one external glob
whose children cannot be enumerated from these two metadata files.
