# #90 fixture status — 2026-12-05

Pins: neojac `0.6.1` (`1cf52dd988a8`, linux-x86_64), Rune
`41cfc073ca5845f1d689a41535d796f37a8f7eba` (`default-features = false`,
`embedded-fonts`), static XKB `1.7.0`, 4 vCPU / 8 GiB / 20 GiB `/data`.

| Gate | State | Evidence |
| --- | --- | --- |
| Rust reference vs Jac executable | **pass** | `verify.py`: identical stdout, `center_before=(60.0, 48.25) … native_baseline_passed callback=42` |
| Retained callback ownership | **pass** | `ownership_baseline_passed registrations=8 releases=8 late_rejected=8`; `ownership_replacement_passed replacement=1 exception=1 late=1` |
| Jac-built Rune tree | **pass** | `tree.jac`: `center=(60, 48.25)` |
| Direct `El` builders from Jac | **pass** | `direct_tree.jac`: `col().w_full().h_full()…` calls `El`'s own methods and prints `center=(60, 48.25)`, the same as the facade tree |
| Retained handler on a real pointer press | **pass** | `retained.jac`: `center=(160, 120) first=42 second=43`, `calls=2` |
| Typed `rune::El` import | **pass** | `direct_058/`: 0 shim errors on 0.6.1 (551 `E0603` + 11 `E0607` on 0.6.0), builds and runs |
| Module `[patch.crates-io]` | **workaround** | [#174](https://github.com/jaseci-labs/neojac/issues/174) open; `verify.py` writes the table into an isolated `CARGO_HOME/config.toml` |
| Worker during a plain Rust call | **contract** | `[#91](https://github.com/jaseci-labs/neojac/issues/91)`: a plain call keeps the lock; `wait flow` releases it |
| Worker progress during a Rune wait | **pass** | `foreign_wait.jac`: `wait flow pump(u64(1000))` → `frames=95 ticks_during=50` |
| Interactive Jac window | **pass** | `window.jac` + `verify_window.py`: 420x400 mapped window, screenshot of the window, real X click → `jac_press=1 during=34` |
| Automatic shutdown after the event loop | **pass** | `poll` calls `Tx::quit` at its deadline; `rune::orderly_exit()` makes `run` return to Jac: `window_closed hits=1 during=395 ticks=400` |
| Foreign-thread cleanup | **outside the baseline** | handles are per UI thread; other-thread dispatch/close is rejected rather than marshalled |
| Release single executable | **pass** | `neojac build --release`: same stdout as development, and `readelf -d` names only system libraries (no `libneojac-rust`) |
| Component runtime (frames, keys, state, effects) | **out of scope** | planned after #90 |

## Reproduce

```sh
export RUNE_PROBE_XKB_LIB_DIR=/path/to/xkb-build
export CARGO_BUILD_JOBS=2
export CARGO_TARGET_DIR=/path/to/persistent/target
python3 verify.py
```

`verify.py` prints the version gate, the Rust and Jac outputs, ELF dependencies
and the ownership trace, and writes `artifacts/report.json`. It builds one
consolidated headless program (`all_gates.jac`) for the direct-builder,
foreign-wait and ownership cases, plus the release executable. The cases can
also be run on their own:

```sh
neojac build all_gates.jac -o gates-check && ./gates-check
neojac build ownership.jac -o ownership-check && ./ownership-check
neojac build tree.jac -o tree-check && ./tree-check
neojac build direct_tree.jac -o direct-check && ./direct-check
neojac build foreign_wait.jac -o foreign-check && ./foreign-check
neojac build retained.jac -o retained-check && ./retained-check
neojac build main.jac -o main-release --release && ./main-release
```

All of them need the isolated patch table described in `README.md` until #174
is fixed. `direct-check` calls `El`'s methods directly; the others use the
crate's facade functions.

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
