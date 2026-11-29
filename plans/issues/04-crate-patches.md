---
title: "Rust modules: a module's [patch.crates-io] is not applied, because the build is rooted at a generated crate"
labels: bug
---

**Compiler:** neojac 0.5.4 (`146df902079a`).
**Repository revision:** `4dc2575`.
Found while implementing #90: Rune is a crate that needs eight `[patch.crates-io]`
entries (its own `vendor/` forks of `wgpu-hal`, `naga`, `winit`, `sctk-adwaita`,
`parley_engine`, `accesskit_windows`, `accesskit_atspi_common`, `accesskit_macos`),
so it cannot be imported at all today.

`native/Cargo.toml` declares them:

```toml
[patch.crates-io]
parley_engine = { path = "…/vendor/parley_engine" }
wgpu-hal      = { path = "…/vendor/wgpu-hal" }
# … six more
```

```text
tree.jac:3:22: error[E5190]: the Rust items the program imports cannot be read or built: Updating crates.io index
error: failed to select a version for `parley_engine`.
    ... required by package `rune-text v0.0.1 (git+https://github.com/anomalyco/rune?rev=41cfc07…)`
versions that meet the requirements `^0.12` are: 0.12.0
package `rune-text` depends on `parley_engine` with feature `line-dictionaries` but `parley_engine` does not have that feature.
```

The cause is visible in what neojac generates: the program's Rust items are compiled
in a root crate of neojac's own,

```toml
# ~/.cache/neojac/2/objects/rust-native-…/ask-…/Cargo.toml
[package]
name = "neojac_native_ask"
[dependencies]
rune_native_proof = { path = "/…/native" }
[workspace]
```

and cargo reads `[patch]` only from the root of the workspace it builds, so the
module's table is never seen. Writing the same table to `~/.cargo/config.toml`
works — cargo reads `[patch]` there too and applies it to any root — which is the
workaround we use.

The same table as `[cargo."native"]` in a project's `jac.toml` (docs: *"a table is
the manifest's own text"*) does not change this: the manifest is written byte for
byte as `native/Cargo.toml`, and the patch is still read at the generated root.

Cargo also accepts a `[patch]` keyed by the git URL
(`[patch."https://github.com/anomalyco/rune"]`), which is how we point Rune crates
at a local checkout for experiments — same story, config only.

A crate with a `[patch]`, `[replace]` or `[workspace.dependencies]` override table
should either have it carried into the generated root, or say at import time that
the table is ignored (an `E5xxx` naming the key) rather than failing inside cargo's
resolver.

Also worth fixing while here: the disk-full we hit during the same build
(`rustc-LLVM ERROR: IO failure on output stream: No space left on device`) is
reported as `E5190: the Rust items the program imports cannot be read or built:
rune_kit`, which reads like a binding failure.
