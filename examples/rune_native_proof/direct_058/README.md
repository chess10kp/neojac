# Typed `rune::El` import on neojac 0.6.1

Tested with the installed Linux x86-64 binary `0.6.1` (`1cf52dd988a8`) and
unmodified Rune source at `41cfc073ca5845f1d689a41535d796f37a8f7eba`, with
default features disabled and `embedded-fonts` enabled. The sole binding is an
ordinary Rust `pub fn make_el() -> rune::El`; Jac calls it without calling any
`El` method.

## Result

The shim errors that blocked this import on 0.5.8 and 0.6.0 are gone in 0.6.1
(PR #151): the same run emits **0 `E0603` and 0 `E0607`**, down from 551 and 11
on 0.6.0. With the link inputs below the program builds, links and runs,
printing `<rune::El>`.

| Compiler | Shim errors | Result |
| --- | --- | --- |
| 0.5.8 | 551 `E0603`, 11 `E0607` | `E5190`, no executable |
| 0.6.0 | 551 `E0603`, 11 `E0607` | `E5190`, no executable |
| 0.6.1 | 0 | builds, links, runs |

## Reproduce

From this directory, with Python 3.11+ and the installed neojac on `PATH`:

```sh
# Manifest patches only: still fails, because neojac roots the build at a
# generated crate and cargo reads [patch] only at the workspace root (#174).
CARGO_NET_OFFLINE=true python3 repro.py /var/tmp --manifest-only

# Eight patches in an isolated Cargo config: shims compile; with the XKB
# directory set the link also succeeds.
RUNE_PROBE_XKB_LIB_DIR=/absolute/path/to/xkb-build \
  CARGO_NET_OFFLINE=true python3 repro.py /var/tmp
```

Choose a scratch filesystem with plenty of free space (the patched run needs
several GiB). Each invocation prints its scratch directory and uses an isolated
Cargo config while sharing existing git and registry caches.

## Link inputs

The facade is `pub fn make_el() -> rune::El { rune::el() }`, but a linked
executable also needs the two Linux dependencies the research fixture uses:

- `build.rs` reads `RUNE_PROBE_XKB_LIB_DIR`, adds it as a link search, links
  `static=xkbcommon`, and compiles `compat.c` through `cc`;
- `compat.c` defines `memfd_create` by syscall, because neojac targets glibc
  2.17 and Rune calls a libc entry point added in 2.27;
- `facade/src/lib.rs` carries `#[link(name = "xkbcommon", kind = "static")]`
  (as `unsafe extern "C" {}` in edition 2024) so the module's shared object
  resolves the XKB symbols itself.

Both files are the ones in `plans/rune-ui-engine-probe/` in the public
repository; the fixtures there build and run the same pinned Rune.

## Upstream status

- **#145** (`Path` thin-to-fat cast): closed; fixed in 0.6.1.
- **#146** (private module paths in shims): symptom gone in 0.6.1; verified on
  the issue.
- **#174** (`[patch.crates-io]` from a module manifest): open. This run needs
  the same table in an isolated `CARGO_HOME/config.toml`; a fresh Cargo home is
  needed because an existing neojac cache keeps the old resolution.

The eight dependency patches are distinct from the historical
`rune-modules-public.patch` (which widened Rust module visibility). That patch
is retired: 0.6.1 names public paths and handles unsized types, so unmodified
Rune is enough.
