# #90 on neojac 0.5.4 — state on 2026-11-29

> **Historical.** This records the 0.5.4–0.5.7 attempts. Typed imports are
> unblocked on 0.6.1 (#145/#146 fixed); the module `[patch.crates-io]` gap is
> #174 and remains. Current fixture state is in `STATUS.md`.

Work in progress. This records what builds, what does not, and why, so the next
step does not repeat it.

## Pins

| | |
| --- | --- |
| neojac | 0.5.4 (`146df902079a`, linux-x86_64); fixed reexports, dependency types, argument-typed generics, kept closures, `wait flow` |
| repository | `4dc2575`, branch `feat/90-rune-native-proof-0.5.4` |
| Rune | `41cfc073ca5845f1d689a41535d796f37a8f7eba`, `default-features = false, features = ["embedded-fonts"]` |
| XKB | `libxkbcommon 1.7.0`, static, built by `prepare.py` for this neojac |
| machine | 4 vCPU, 8 GiB, **20 GiB `/data`** — the binding constraint (see below) |

## What works

- The pinned Rune + rune-kit build and run as a Rust crate: `neojac cargo run
  --locked --manifest-path desktop/Cargo.toml` prints
  `center_before=(60.0, 48.25); state=false`, `center_after=(60.0, 48.25); state=true`,
  `native_baseline_passed callback=42`.
- The bindings #90 needed are in 0.5.4, each proved in `examples/native_gates`:
  `pub use` reexports, a dependency's types and their methods, a type parameter
  taken from the argument, a closure Rust keeps (a retained Jac callback that
  fires after `new` returned), and `wait flow` releasing the program's lock
  during a Rust wait (a 5000 ms wait returned in 201 ms).
- `neojac build --release` writes one self-contained executable (no
  `libneojac-rust-*.so` companion): the single-executable gate is reachable.

## What blocks the Jac-side tree today

`tree.jac` builds a tree from `col()/el()/text()` and the builder methods. Four
things stop it, all of them in neojac's Rust-module path rather than in the
program:

1. **A module's `[patch.crates-io]` is not applied.** neojac builds each Rust
   module under a generated root crate (`neojac_native_ask`, empty `[workspace]`),
   and cargo reads `[patch]` only at a workspace root. Rune needs eight patches
   (`wgpu-hal`, `naga`, `winit`, `sctk-adwaita`, `parley_engine`, `accesskit_*`),
   so resolution fails with `failed to select a version for parley_engine …`.
   Workaround in use: the same patches in `~/.cargo/config.toml`, which *is*
   read. `[cargo."native"]` in a `jac.toml` does not help: the file is written
   byte for byte and the patch is still read at the generated root.
2. **Shims name reexported items by their private module** (`rune::system_material::SystemMaterial`
   where `rune::SystemMaterial` is the public path; cargo's own `help:` says so).
   204 lines, 11 modules, from importing `El` alone.
3. **Unsized types become fat-pointer casts** — `Path`'s methods are shimmed as
   `*(s as *const std::path::Path)`, E0607. Demoting the six `El` methods whose
   signatures mention `Path`/`PathBuf` removes it.
4. **Every method of an imported type is shimmed**, transitively, so importing
   `El` pulls `rune-text`, `rune-motion`, `rune-edit` types — and their private
   modules — into the shim crate. A facade of free functions does not avoid this:
   a type that appears in an imported signature is still shimmed whole.

Workaround in use: a local copy of the pinned Rune at `/data/sources/rune-work`
with those modules made `pub`, patched in through `~/.cargo/config.toml`, plus
the `Path` demotions in `el/drop.rs` and `el/tx.rs`. With it the Rune crate
compiles through neojac and the failure moves on to the next nested module each
round (`a11y`, `handlers`, `layout`, `tx`, `span`, `case`, `grid`, `curve`,
`selectable`, …).

## Why it does not finish here

Each round recompiles Rune through neojac (~10–15 min) and grows
`~/.cache/neojac/2/objects` by several GB; the link step builds
`libneojac_link.a` and needs several GB more. On 20 GiB the build ends at
`failed to build archive … No space left on device`, which surfaces as
`E5190: the Rust items the program imports cannot be read or built: rune_kit`.
Freeing space (pruning the cache, dropping the 4 GiB swapfile) gets one round
further each time, not to the end.

## Next

- File the four items above upstream; drafts are in
  `plans/issues/`.
- Re-run on 0.6.1: #145/#146 are fixed, so the typed tree is no longer blocked
  by shims. The module `[patch]` table still needs the isolated Cargo config
  (#174).
- Then: the retained handler (`arm`), late-dispatch rejection, the window and
  the headless PNG, and `verify.py` for 0.5.4 pins.

## Follow-up verification — 2026-11-30

The installed compiler initially reported neojac 0.5.4, then replaced itself
with 0.5.7 (`0abfada6e8aa`) on the first build. The pins in `inputs.json` remain
0.5.4; these are exploratory 0.5.7 results, not replacement acceptance evidence.

- `plans/rune-ui-probes.py` on 0.5.7 supports the six standalone binding cases:
  consuming/borrowed builders, `impl Into<String>`, a retained Rust closure,
  held Jac callback context, public reexports and dependency-defined types.
  Its worker-during-blocking-Rust-call probe still reports `runtime_lock_gap`
  (progress is observed only after the Rust wait returns).
- With `CARGO_BUILD_JOBS=2` and
  `RUNE_PROBE_XKB_LIB_DIR=/data/sources/xkb-build-1f621fa92120d313`,
  `neojac build main.jac` and the resulting debug executable pass the pinned
  Rune input/callback baseline:
  `center_before=(60.0, 48.25); state=false`,
  `center_after=(60.0, 48.25); state=true`,
  `native_baseline_passed callback=42`. The executable needs its
  `libneojac-rust-*.so` companion; this is not the single-executable release
  gate and does not test a visible window.
- `ownership.jac` passes on 0.5.7:
  `ownership_baseline_passed registrations=8 releases=8 late_rejected=8`.
  This proves the bounded C-ABI ownership path with real Rune input, not the
  typed Jac-built tree.
- `retained.jac` still fails to build. An isolated Cargo home with the eight
  pinned vendor patches resolves dependencies, but generated shims fail with
  562 errors, including private Rune module paths (`E0603`) and thin-pointer
  casts to `std::path::Path` (`E0607`). This confirms the shim blockers persist
  on 0.5.7.

The 20 GiB `/data` disk had 5.3 GiB free after removing the temporary test
executables. Avoid another full shim/release build until the generated-shim
surface is reduced or build-space usage is planned. The next code gate remains
fixing canonical public paths and limiting shims to the needed API, then rerun
the typed tree and full callback proof.
