# Rune package validation

The [verifier](verify_package.py) stages the standalone
[counter](../rune_counter/main.jac) beside its [Jac library](../../libraries/rune_api).
The consumer resolves `rune_api` through its relative path in `jac.toml`.
The proof's `desktop` path and the library's `native` directory must refer
to the same Rust crate.

## Verified Linux release

The [counter release](package-evidence.json) passed on neojac 0.6.7
(`722123bd7adc`). The 26,467,368-byte x86-64 ELF executable produced
`center=(60, 20) first=1 second=2` and no stderr. Three further runs in an
empty directory with only `HOME` and `PATH` set reproduced the same line.
The saved digest matched the tested executable. Its ELF dynamic dependencies
were the system loader, libc, libm, libpthread and libdl. This check covers
the headless execution path. A desktop window may load additional libraries
at runtime.

A fresh metadata run and a post-build inspection of both compiler profiles
reproduced [package-metadata.json](package-metadata.json) and
[package-plan.json](package-plan.json) byte for byte. The release report's
staged source fingerprints, lockfile and dependency closure match the
metadata run.

## Reproduce the checks

Run from the repository root with Python 3.11 or later, Git, Cargo, a local
Rune checkout containing the pinned revision, and a writable cache. Set
`RUNE_SOURCE` to that checkout. If all dependencies are cached, set
`CARGO_NET_OFFLINE=true`. The metadata gate does not build the executable.

```sh
python3 examples/rune_native_proof/verify_package.py \
  --rune-source "$RUNE_SOURCE" --metadata-only
```

For the release gate, first configure the Linux compiler, link search paths
and XKB archive described in [the proof README](README.md). The verifier
uses the current shell environment. It runs `neojac build --release counter`
in the staged counter project and launches the resulting binary outside the
project directory. The default build timeout is 1,800 seconds and the run
timeout is 60 seconds. Omit `--binary-out` to discard the binary on exit.

```sh
python3 examples/rune_native_proof/verify_package.py \
  --rune-source "$RUNE_SOURCE" --binary-out /tmp/rune-counter \
  > /tmp/rune-package-evidence.json
```

The report records the engine revision, patch digest, staged input hashes,
Cargo features and resolved versions. In release mode it also records the
compiler, binary digest and execution trace. The counter must produce one
layout center and successive click results of 1 and 2. A nonzero process
exit or mismatched output fails validation.

The [saved Linux metadata report](package-metadata.json) records 227
reachable packages, including 13 Rune crates and five active vendor patches.
Two metadata runs against the same prepared tree produced identical JSON.
The metadata run inspects Cargo resolution only.

## Scope of the checks

- The staged manifest redirects Rune and rune-kit to the same patched
  checkout created by [the engine stager](prepare_view_engine.py). Cargo
  updates the copied lockfile for these path sources. Repository manifests
  and lockfiles stay unchanged.
- The verifier walks the dependency graph reachable from the native
  crate for `x86_64-unknown-linux-gnu`. Every resolved Rune crate must
  occur once and come from the patched checkout. The eight declared
  vendor patches must match the pinned repository and revision. Only
  active patches appear in the report. Cargo may warn about unused
  AccessKit patches in this profile.
- This is a source-package check on Linux. It does not inspect the compiler's
  generated link graph, exercise a registry installation, open a window,
  or establish coverage on other targets. The native proof includes its
  test counters and logical frame patch. The release executable exercises
  typed construction, layout and retained pointer callbacks.

## Reusing an interrupted stage

If an interrupted build left a trusted staging directory under
`$XDG_CACHE_HOME/rune-frames`, pass `--prepared /path/to/package-...` to
either command. Point to the parent of `examples/` and `libraries/`. The
verifier creates a new reference tree, checks its Cargo closure, then
compares the prepared sources against it. It rejects missing, additional,
changed or redirected source files. The staged Cargo lock may match either
the checked-in version or Cargo's refreshed copy. The package and counter
README files, Git ignore files, and build and Python cache directories are
excluded from the comparison. Reuse preserves local compiler caches and
assumes those caches are trusted. A normal run uses a temporary stage and
removes it on exit.

Run the lightweight staging and closure tests from this directory with
`python3 -m unittest test_verify_package`.

## Inspecting the compiler's Cargo plans

For a prepared stage containing the counter's neojac 0.6.7 build cache,
capture fresh package metadata first. Then run the auxiliary read-only
[auditor](verify_package_plan.py) from the repository root.

```sh
python3 examples/rune_native_proof/verify_package.py \
  --rune-source "$RUNE_SOURCE" --prepared "$STAGE" --metadata-only \
  > /tmp/package-metadata.json
python3 examples/rune_native_proof/verify_package_plan.py \
  --prepared "$STAGE" --metadata /tmp/package-metadata.json
```

The [recorded plans](package-plan.json) contain 319 reachable build units
from 219 packages in each Linux profile. The auditor follows dependencies
from each native library root, requires a release plan and checks for a
single matching library unit for each Rune crate and active vendor patch.
Cargo metadata can include features from other targets. The pinned Rune
manifest activates Hunspell for WebAssembly, so metadata includes
`rune-spell/hunspell` even though the Linux build units omit that feature.

These files describe intended compiler work. The plan cache format is
compiler-specific, can survive an interrupted build and does not prove that
a binary was linked or executed. The release gate above checks execution.
Run `python3 -m unittest test_verify_package_plan` from this directory for
graph traversal, feature, duplicate library and profile tests.

## Repository checks

Run `neojac python -I examples/rune_native_proof/check_projects.py` from the
repository root to check all five consumers offline. Pass `counter`, `gallery`,
`windows`, `services` or `live` to check a single project. The tool copies
the package and app into a temporary directory, assembles each host and any
required Jac modules, then checks the architecture, the app entry, and the
source digests from its saved Linux run. The temporary live library derives
its imports from stdjac's architecture and the desktop bridges.

This check runs inside `scripts/check.py` because those local imports and
the patched native dependency graph exist only in the stage. Cargo paths
are machine specific. The check compares the base manifest, the recorded
dependency closure, and normalized manifests where available. To compile
and run the programs again, use their individual Linux verifiers.

The Rune Linux evidence CI job also runs the following commands in this
directory with neojac available on PATH.

```sh
python3 -I -m unittest discover
python3 verify_runtime_records.py
python3 verify_async_records.py
```
