# #90 fixture status — 2026-12-05

Pins: neojac `0.6.1` (`1cf52dd988a8`, linux-x86_64), Rune
`41cfc073ca5845f1d689a41535d796f37a8f7eba` (`default-features = false`,
`embedded-fonts`), static XKB `1.7.0`, 4 vCPU / 8 GiB / 20 GiB `/data`.

| Gate | State | Evidence |
| --- | --- | --- |
| Rust reference vs Jac executable | **pass** | `verify.py`: identical stdout, `center_before=(60.0, 48.25) … native_baseline_passed callback=42` |
| Retained callback ownership and re-entry rejection | **pass (fixture behavior)** | Baseline/replacement markers above; self-close rejection checks counters 1/1/1 inside the callback then zero after close; `ownership_nested_passed depth=2 callbacks=2 releases=2 roots=0 registrations=0 in_flight=0` checks nested dispatch at depth two |
| Jac-built Rune tree | **pass** | `all_gates.jac` (run by `verify.py`) prints `facade_center=(60, 48.25)`; the standalone `tree.jac` repro prints `center=(60, 48.25)` when run by hand |
| Direct `El` builders from Jac | **pass** | `direct_tree.jac`: `col().w_full().h_full()…` calls `El`'s own methods and prints `center=(60, 48.25)`, the same as the facade tree |
| rune-kit `Kit`/`Switch` built from Jac | **pass (smoke)** | `direct_tree.jac` and `all_gates.jac`: `Kit.neutral(True)`, `Switch.new(True).label(…).build(kit).key("switch")` print `switch_center=(160, 120)`; `verify.py` asserts it. `lib.rs` re-exports `rune_kit::{Kit, Switch}` so the types bind. The center is a smoke check only |
| Rust view vs Jac tree | **pass (this fixture only)** | Structure: `all_gates.jac` rebuilds `view(State::default())` from Jac with direct `El` builders, typed `Color` values (`tok_accent`, `theme_bg`, `theme_text`) and a `Switch`; Rune's `accessibility_json()` and `a11y_json()` match the Rust view byte-for-byte and the `Color::hex()` tokens match. Pixels: `snap_tree.jac` (same tree) and the Rust reference rendered with Rune's `--snap` flag give byte-identical PNGs, so fill and text colours are compared; changing the accent index in a copy produces a different PNG. The pixel step runs under `verify.py --snapshot`. Software rendering (llvmpipe) on this VM; stable here, not claimed for other GPUs or font setups |
| Retained handler on a real pointer press | **pass (by hand)** | `retained.jac`: `center=(160, 120) first=42 second=43`, `calls=2`; `verify.py` does not run this file, but `ownership_baseline_passed` exercises the same registered click path and `verify_window.py` a real pointer press |
| Typed `rune::El` import | **pass** | `direct_058/`: 0 shim errors on 0.6.1 (551 `E0603` + 11 `E0607` on 0.6.0), builds and runs |
| Module `[patch.crates-io]` | **workaround** | [#174](https://github.com/jaseci-labs/neojac/issues/174) is closed; the fix landed in neojac PR #178 (`69b631c`, merge `0b767821`) on main after the 0.6.1 release. It is **not yet verified** against this fixture on a newer compiler, so 0.6.1 stays pinned and `verify.py` still writes the table into an isolated `CARGO_HOME/config.toml` |
| Worker during a plain Rust call | **contract** | `[#91](https://github.com/jaseci-labs/neojac/issues/91)`: a plain call keeps the lock; `wait flow` releases it |
| Nested foreign waits and error paths | **pass (fixture behavior)** | `nested_wait.jac`: a retained callback dispatched from inside `wait flow pump_click` (after a third of the wait, so the worker has already run) does `wait flow pump_click`, whose callback does a third `wait flow` (depth three). The worker advances before the first callback and during every wait; a plain-call negative control before and after the nested waits shows the worker blocked (at most two ticks in 300 ms). `wait_max_depth=3`, enters equal leaves, depth returns to 0. A callback that raises inside a wait is contained (`-10`) and a later wait still lets the worker run; a wait on a closed handle returns `-2`; `retained_replace` on a closed handle returns `-2` and releases the context it was given; an injected panic while a registration is checked out closes the handle with registrations and roots back at zero. Clones/final drops are 3/5 |
| Worker progress during a Rune wait | **pass** | `foreign_wait.jac`: `wait flow pump(u64(1000))` → `frames=95 ticks_during=50` |
| Graphics path of the window | **recorded (software)** | `verify_window.py` records Rune's own `RUNE_GPU_LOG` line: `rune: GPU "llvmpipe (LLVM 19.1.7, 256 bits)" (wgpu; Vulkan, Cpu)`, an X11 window on Xvnc `:1`, no `/dev/dri` devices. Rendering is software; no physical-GPU driver is exercised on this VM |
| Interactive Jac window | **pass** | `window.jac` + `verify_window.py`: 420x400 mapped window, screenshot of the window, real X click → `jac_press=1 during=34` |
| Automatic shutdown after the event loop | **pass** | `poll` calls `Tx::quit` at its deadline; `rune::orderly_exit()` makes `run` return to Jac: `window_closed hits=1 during=395 ticks=400` |
| Foreign-thread cleanup | **outside the baseline** | handles are per UI thread; other-thread dispatch/close is rejected rather than marshalled |
| Release single executable | **pass** | `verify.py`: `neojac build --release` stdout equals the development build and `readelf -d` names only libm, libc, ld-linux, libpthread and libdl (no `libneojac-rust`) |
| Component runtime (frames, keys, state, effects) | **out of scope** | planned after #90 |

## Acceptance evidence is partial

The table above is what this fixture exercises; it is not full coverage of the
#90 acceptance gates. Specifically:

- The `center=(60, 48.25)` check is a basic layout smoke check, not a layout test suite.
- Jac construction of `rune_kit::Kit` and `Switch` is now exercised (`switch_center=(160, 120)`),
  but only as a smoke check of the center.
- The Rust-vs-Jac themed tree comparison covers only this fixture's tree: structure, names,
  keys and bounds in Rune's accessibility JSON, plus `Color::hex()` of the theme bg, text and
  accent. Colors are not in that JSON; the rendered PNG of the same tree is compared byte for
  byte against the Rust view's under `verify.py --snapshot` (software rendering). `Theme`
  fields do not bind in 0.6.1 (E1030), so `theme_bg`/`theme_text` getters stand in; the
  `Color`/`Theme` re-exports and `El.fill`/`El.color`/`Color.hex()` calls did bind. `Cx` is
  not constructed or read by Jac (no public constructor; it stays Rust-side). Arbitrary
  colors, theme editing and full rendering remain untested. See `API_INVENTORY.md`.
- A callback attempting to close its own handle during dispatch is rejected and
  the held context is released exactly once by the outer close. A callback can also
  synchronously dispatch a second retained callback (depth two); counters reach 2/2/2
  and unwind to zero. Each dispatch takes a counted share of the registration token and
  each registration's last owner drop is counted; across the ownership scenarios both
  are 14. These count dispatches and registrations: they do not show that a replacement
  from inside a handler is safe, because a handler cannot replace or close its own
  registration today (the runtime is out of the registry while it runs, so both return
  -2). Nested `wait flow` entry is
  covered by `nested_wait.jac` (see the table). Not covered: marshalling a drop from a
  foreign thread (rejected, not queued), queued work at close, and abnormal runtime
  teardown. A runtime whose registering thread exits without closing it is dropped by
  that thread's thread-local destructor, which calls the Jac release callback without
  the program lock and does not decrement the registration counter. A panic inside a
  Jac callback (`fire`/`release` are `extern "C"`) aborts the process; the Jac
  dispatchers contain exceptions, and the contract is that callbacks must not unwind. The lifecycle and wait counters are test-only (the `proof-counters`
  feature, on by default for this fixture); the wait depth is Rust-side bookkeeping
  around the foreign call, not an observation of the runtime's own lock.
- Proof CI was skipped for this PR.
- The `artifacts/` evidence is git-ignored and is not part of the PR. A full
  `verify.py --snapshot` run on neojac 0.6.1 passed every stage: Rust reference, Jac
  build, all-gates markers (including `ownership_tokens_passed clones=14 final_drops=14`),
  `nested_wait.jac`, the release build and its ELF check, and the 640x480 PNG
  snapshot. `verify_window.py` passed on DISPLAY=:1 (420x400 window, real click,
  `window_closed hits=1`). The VM's root disk is small: put CARGO_TARGET_DIR on a
  volume with at least 8 GiB free, which the run above did.
- The #174 fix on main has not been run here: re-verify on a compiler that includes
  PR #178 before removing the `CARGO_HOME` workaround. The owner/dependency
  ledger is in `DEPENDENCY_LEDGER.md`.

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
neojac build direct_tree.jac -o direct-check && ./direct-check  # also prints switch_center=(160, 120)
neojac build foreign_wait.jac -o foreign-check && ./foreign-check
neojac build nested_wait.jac -o nested-check && ./nested-check
neojac build retained.jac -o retained-check && ./retained-check
neojac build main.jac -o main-release --release && ./main-release
```

Run them from this directory with `RUNE_PROBE_XKB_LIB_DIR` exported and `CARGO_HOME`
pointing at `artifacts/cargo-home` (`verify.py` creates it). All of them need the isolated patch table described in `README.md` on 0.6.1
(#174 is fixed on main in PR #178 but unverified here). `direct-check` calls `El`'s methods directly; the others use the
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
