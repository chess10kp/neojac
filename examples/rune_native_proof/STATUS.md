# #90 fixture status — 2026-12-05

Pins: neojac `0.6.1` (`1cf52dd988a8`, linux-x86_64), Rune
`41cfc073ca5845f1d689a41535d796f37a8f7eba` (`default-features = false`,
`embedded-fonts`), static XKB `1.7.0`, 4 vCPU / 8 GiB / 20 GiB `/data`.

| Gate | State | Evidence |
| --- | --- | --- |
| Rust reference vs Jac executable | **pass** | `verify.py`: identical stdout, `center_before=(60.0, 48.25) … native_baseline_passed callback=42` |
| Retained callback ownership | **pass** | `ownership_baseline_passed registrations=8 releases=8 late_rejected=8` |
| Jac-built Rune tree | **pass** | `tree.jac`: `center=(60, 48.25)` |
| Retained handler on a real pointer press | **pass** | `retained.jac`: `center=(160, 120) first=42 second=43`, `calls=2` |
| Typed `rune::El` import | **pass** | `direct_058/`: 0 shim errors on 0.6.1 (551 `E0603` + 11 `E0607` on 0.6.0), builds and runs |
| Module `[patch.crates-io]` | **workaround** | [#174](https://github.com/jaseci-labs/neojac/issues/174) open; `verify.py` writes the table into an isolated `CARGO_HOME/config.toml` |
| Worker during a plain Rust call | **contract** | `[#91](https://github.com/jaseci-labs/neojac/issues/91)`: a plain call keeps the lock; `wait flow` releases it (5000 ms wait returns in 200 ms) |
| Interactive Jac window | **pass** | `window.jac` + `verify_window.py`: 420x400 mapped window, screenshot of the window, real X click → `jac_press=1` |
| Automatic shutdown after the event loop | **pass** | `poll` calls `Tx::quit` at its deadline; `rune::orderly_exit()` makes `run` return to Jac, which prints `window_closed hits=1` |
| Foreign-thread release | **open** | `rune_check` owns the synchronous callback context |
| Release single executable | **not retested** | the 0.5.x slice produced one; rerun on 0.6.1 |
| Component runtime (frames, keys, state, effects) | **out of scope** | planned after #90 |

## Reproduce

```sh
export RUNE_PROBE_XKB_LIB_DIR=/path/to/xkb-build
export CARGO_BUILD_JOBS=2
export CARGO_TARGET_DIR=/path/to/persistent/target
python3 verify.py
```

`verify.py` prints the version gate, the Rust and Jac outputs, ELF dependencies
and the ownership trace, and writes `artifacts/report.json`. The Jac-built tree
and retained handler are separate programs:

```sh
neojac build tree.jac -o tree-check && ./tree-check
neojac build retained.jac -o retained-check && ./retained-check
```

Both need the isolated patch table described in `README.md` until #174 is fixed.

The interactive window runs from a desktop session:

```sh
DISPLAY=:1 python3 verify_window.py --xkb-lib-dir /path/to/xkb-build
```

It writes `artifacts/window.png` (the window itself, 420x400) and
`artifacts/window-report.json`.

## Notes

- The final link needs the neojac-built static XKB library and the `memfd_create`
  shim (`native/build.rs`, `native/compat.c`). These are environment inputs, not
  compiler workarounds.
- The old `/data/sources/rune-work` copy and `rune-modules-public.patch` are
  retired; unmodified Rune builds on 0.6.1.
- Historical records: `WIP.md` (0.5.4–0.5.7) and `VALIDATION.md` (0.5.3).
