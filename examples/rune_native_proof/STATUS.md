# Native Rune status

## Linux release on neojac 0.6.7

The [interactive counter](../rune_live/README.md) runs in a Rune window.
The release checks include a [window manager close](live-close-evidence.json),
[scoped rendering and input](context-evidence.json),
[headless controls](controls-evidence.json), and [paired benchmarks](NATIVE_VALIDATION.md).
The [generated API report](API_GAPS.md) counts direct calls and lists unverified
methods. The [scheduler guide](SCHEDULER.md) describes separate drivers for
explicit registration and automatic discovery on Linux. Native JSX lowering
and platform verification outside Linux remain open.

The earlier entries describe individual checkpoints and their limitations
at the time. See the [current checks](README.md) for reproduction commands.

## Earlier fixture status — 2026-12-05

## Persistent factory host, editor, async effects and API expansion

The same headless Rune engine now hosts five counter revisions. Real X11
input drives the factory through the window poll path. The headless editor
checks UTF-8 selection, replacement, paste and IME. The matrix exercises
340 direct methods including 212 scalar El builders, 42 string and color cases and 25 kit controls.
[Window evidence](component-window-evidence.json) records the same executable hash,
four distinct caption regions and eleven Rust tests.
The release binary and API results are in [component evidence](component-evidence.json).
[Task evidence](task-evidence.json) covers native Jac asyncio in debug and release.

Review led to monotonic host tokens, rejection of bad acknowledgments,
exception-safe window queue cleanup, revocable task publication and a
redraw after programmatic edits. Rust tests check independent roots, nested
input, stale installation attempts, hidden windows, multiline paste,
keyboard focus, composition, editor lifetime and accessibility updates.
The async tasks run on a host-provided loop. Window reactor integration,
complete API behavior, native lowering and cross-platform gates remain open.

## Earlier general factory runtime and API coverage — 2026-12-12

The C adapter passed in debug and release. The Rune release gate passed
with two pairs of pointer events, captured cleanup and Switch layout.
[Evidence](component-evidence.json) includes the source and binary hashes.
The four Rust view tests and three inventory tests passed again.
[Coverage](API_INVENTORY.md) identifies 38 direct methods in this gate.

The runtime reviewer reproduced a nested discard during dispatch, a state
write bypass and false feedback detection. Checked cell access, busy guards
and separate feedback accounting now cover these paths. The reviewer
confirmed the new regressions pass, including the reserved C input slot.
The API reviewer independently counted 3,085 local callables and identified
provenance gaps. The verifier now checks crate names, target, patch methods
and builder calls. The inventory rejects mismatched evidence metadata.

The fixture uses explicit factories with a local copy of the stdjac module.
Each Rune revision has a fresh headless engine. Persistent scheduling,
async effect cancellation and broader API tests remain open.

## Continuation checkpoint — 2026-12-12

Recovered the existing proof source from `/data/workspace/neojac` (HEAD
`3a7cfe49ceee6f4fc9a1ffc494986ba020383c51`, including its uncommitted
lifecycle/desktop work) into this checkout. Build caches and historical artifacts
were excluded. The older evidence below is historical and was not rerun here.

The shared lifecycle now rejects duplicate sibling keys and stale/skipped
candidate revisions before replacing pending state or submitting to an adapter.
A new `lifecycle_validation.jac` regression verifies that a rejected duplicate
preserves an already pending frame, invalid revisions leave mounted state alive,
and a subsequent valid removal preserves keyed state and cleans up once.
Fixture-specific supersession assertions now live in the scripted interaction
rather than the general publication function.

Fresh checks on neojac **0.6.7 (`722123bd7adc`)**:

- `python3 verify_live_lifecycle.py --headless-only`: passed, including candidate validation.
- `python3 verify_live_lifecycle.py --headless-only --wm-close`: passed, including candidate validation and cleanup with rows still mounted. This is the C ABI close simulation; no window-manager event was sent in this run.
- `python3 -m unittest discover -s . -p test_lower_jsx.py`: four tests passed.
- `neojac fmt --check lifecycle.jac lifecycle_validation.jac`: passed.
- `python3 ../rune_jsx_binding_probe_066/verify.py`: HTML/browser controls and native rejections reproduced. Native `JsxElement` still fails with E2018; `form = "native"` still fails with E5158.

Run commands above from this directory. In this VM set
`XDG_CACHE_HOME=/data/home/rune/.cache` because the default cache location is
read-only in the execution sandbox. Headless checks require neither Rune's GPU
stack nor XKB. `verify_live_lifecycle.py --headless` remains the combined desktop
and headless parity check; it was not rerun during this checkpoint.

This remains an explicit keyed lifecycle experiment with a limited JSX factory
preprocessor. It does not implement compiler-level `has`, hooks, native JSX,
Rune logical commit notifications, or the full generic native component runtime.
The next integration gate remains the paired compiler native binding and Rune
commit contract in `plans/rune-ui.md`.


## 0.6.6 follow-up

`window.jac` now builds the live counter and rune-kit switch with typed builders
in Jac. The existing Rust window bridge applies a replacement tree on the next
poll; the event loop, worker, turn-hook drain and shutdown checks are retained.
`verify_window.py` clicks the two controls separately on X11 and checks both
the Jac state and screenshot changes. It writes to `artifacts/window-066/`.

On Linux x86-64, neojac 0.6.6 (`65c0e3b8ad9b`) reached the final Rust link
archive in the separate `direct_058/main.jac` smoke build with only manifest
patches and no Cargo config workaround. The archive failed with `ENOSPC`, so
the smoke executable was not run. The X11 build was stopped as the same disk
filled; the updated interactive gate has no runtime result yet.

Pins: neojac `0.6.1` (`1cf52dd988a8`, linux-x86_64), Rune
`41cfc073ca5845f1d689a41535d796f37a8f7eba` (`default-features = false`,
`embedded-fonts`), static XKB `1.7.0`, 4 vCPU / 8 GiB / 20 GiB `/data`.

| Gate | State | Evidence |
| --- | --- | --- |
| Rust reference vs Jac executable | **pass** | `verify.py`: identical stdout, `center_before=(60.0, 48.25) … native_baseline_passed callback=42` |
| Retained callback ownership, generations and late work | **pass (fixture behavior)** | `ownership.jac`: eight open/dispatch/close cycles, replacement, a raising handler, a handler closing its own handle (retired and released exactly once when its dispatch returns), nested dispatch at depth two, token shares and final drops 14/14. `late_work.jac`: a handle is a slot plus a generation; `retained_replace` returns a new handle and the old one is stale (click, close and replace on it return -2, and a stale replace releases the context it was given); replacement from inside the running handler applies when it returns; a raising handler is counted; a thread that ends without closing queues its Jac release instead of entering Jac without the lock, and `retained_drain_releases` runs it once on a live thread (roots and registrations return to zero) |
| Jac-built Rune tree | **pass** | `all_gates.jac` (run by `verify.py`) prints `facade_center=(60, 48.25)`; the standalone `tree.jac` repro prints `center=(60, 48.25)` when run by hand |
| Direct `El` builders from Jac | **pass** | `direct_tree.jac`: `col().w_full().h_full()…` calls `El`'s own methods and prints `center=(60, 48.25)`, the same as the facade tree |
| rune-kit `Kit`/`Switch` built from Jac | **pass (smoke)** | `direct_tree.jac` and `all_gates.jac`: `Kit.neutral(True)`, `Switch.new(True).label(…).build(kit).key("switch")` print `switch_center=(160, 120)`; `verify.py` asserts it. `lib.rs` re-exports `rune_kit::{Kit, Switch}` so the types bind. The center is a smoke check only |
| Rust view vs Jac tree | **pass (this fixture only)** | Structure: `all_gates.jac` rebuilds `view(State::default())` from Jac with direct `El` builders, typed `Color` values (`tok_accent`, `theme_bg`, `theme_text`) and a `Switch`; Rune's `accessibility_json()` and `a11y_json()` match the Rust view byte-for-byte and the `Color::hex()` tokens match. Pixels: `snap_tree.jac` (same tree) and the Rust reference rendered with Rune's `--snap` flag give byte-identical PNGs, so fill and text colours are compared; changing the accent index in a copy produces a different PNG. The pixel step runs under `verify.py --reference` and in `--mode all`; the structural comparison runs in every headless run. Software rendering (llvmpipe) on this VM; stable here, not claimed for other GPUs or font setups |
| Retained handler on a pointer press (synthetic) | **pass** | `retained.jac`: `center=(160, 120) first=42 second=43`, `calls=2`; `verify.py` builds and runs this file in the `ownership` mode. The press is Rune's `Runtime::pointer_down`/`pointer_up` called from Rust (`press`), not an operating-system event: only `window.jac` takes a real X click |
| Typed `rune::El` import | **pass** | `direct_058/`: 0 shim errors on 0.6.1 (551 `E0603` + 11 `E0607` on 0.6.0), builds and runs |
| Module `[patch.crates-io]` | **workaround** | [#174](https://github.com/jaseci-labs/neojac/issues/174) is closed; the fix landed in neojac PR #178 (`69b631c`, merge `0b767821`) on main after the 0.6.1 release. It is **not yet verified** against this fixture on a newer compiler, so 0.6.1 stays pinned and `verify.py` still writes the table into an isolated `CARGO_HOME/config.toml` |
| Worker during a plain Rust call | **contract** | `[#91](https://github.com/jaseci-labs/neojac/issues/91)`: a plain call keeps the lock; `wait flow` releases it |
| Nested foreign waits and error paths | **pass (fixture behavior)** | `nested_wait.jac`: a retained callback dispatched from inside `wait flow pump_click` (after a third of the wait, so the worker has already run) does `wait flow pump_click`, whose callback does a third `wait flow` (depth three). The worker advances before the first callback and during every wait; a plain-call negative control before and after the nested waits shows the worker blocked (at most two ticks in 300 ms). `wait_max_depth=3`, enters equal leaves, depth returns to 0. A callback that raises inside a wait is contained (`-10`) and a later wait still lets the worker run; a wait on a closed handle returns `-2`; `retained_replace` on a closed handle returns `-2` and queues the context it was given, which the next `retained_drain_releases` releases once (never inline on the caller); an injected panic while a registration is checked out closes the handle with registrations and roots back at zero. Clones/final drops are 3/5 |
| Worker progress during a Rune wait | **pass** | `all_gates.jac`: `wait flow pump_until(before + 5, 5000)` pumps Rune frames until the worker's own counter has advanced five times (the bounded timeout returns -1 and fails the gate); `verify.py` requires at least five ticks. `pump_timeout.jac` forces the timeout path: no worker runs, a 300 ms wait on an unreachable target returns -1 within 0.25–5 s, and a reachable target afterwards returns a frame count |
| Graphics path of the window | **recorded (software)** | `verify_window.py` records Rune's own `RUNE_GPU_LOG` line: `rune: GPU "llvmpipe (LLVM 19.1.7, 256 bits)" (wgpu; Vulkan, Cpu)`, an X11 window on Xvnc `:1`, no `/dev/dri` devices. Rendering is software; no physical-GPU driver is exercised on this VM. **Blocked: no hardware GPU on the VM.** Checked: `lspci` and `vulkaninfo`/`glxinfo` are not installed; `ls /dev/dri` fails (no such directory), so no DRM/GPU device node exists; the only adapter wgpu reports is llvmpipe (CPU). Hardware-GPU window gate is not run |
| Interactive Jac window | **pass** | `window.jac` + `verify_window.py`: 420x400 mapped window whose owner pid (`xdotool getwindowpid`) must be reported and equal the launched process (a window with no reported pid fails the gate), a screenshot of the window (right size, at least 8 colours, not blank), a real X click → `jac_press=1 during=34` (figure from one past run; timing figure from one earlier run). The screenshot is **not** compared with expected tree colours: `window.jac` sets no fill or colour, so there is no reference palette; for themed colour parity see the `snap_tree.jac` PNG comparison |
| Window turn hook | **pass** | `App::turn_scope` is wired into the window loop; `verify_window.py` requires `window_turns enters=N leaves=N depth=0` with N>0 (575 turns in the last run; figure from one past run). It counts turns; it does not itself take or release the Jac lock, which `wait flow` does |
| Automatic shutdown after the event loop | **pass** | `poll` calls `Tx::quit` at its deadline; `rune::orderly_exit()` makes `run` return to Jac: `window_closed hits=1 during=395 ticks=400` (figure from one past run) |
| Ordered shutdown and queued work at close | **pass (fixture behavior)** | `shutdown.jac`: `retained_shutdown` from inside a running handler is refused (`-4`) and changes nothing; otherwise it rejects new work, drops every retained runtime with its handler and tree, runs the release an ended thread queued, and returns the releases this call ran on the calling thread (3: two registrations and one queued; a per-thread count, not a racy process-wide delta; counts match the Jac release callback). It refuses with `-6` (`OWNED_ELSEWHERE`) and changes nothing while another live thread still owns a registration: shutdown only drops the calling thread's registrations, so the owner must close them or end first (gated with a `flow` worker that owns one). The check is a snapshot; a thread opening concurrently is not covered. Late click and close then return `-3` (named status) and are never queued; a late replace or open (and a replace on a closed handle) returns `-3`/`-2` and its context is counted and queued, released only by the next `retained_drain_releases` on a thread holding the Jac lock, never on the caller: the gates call from a Jac `flow` worker and record that the release ran inside the drain. A request that reached the queue after shutdown's final drain (a race; forced by the test-only `retained_late_submit_replace`) is likewise queued and released by the next drain or repeat shutdown (count 1), so roots return to 0; until that drain its hold is outstanding. A second shutdown returns 0 when nothing is queued; roots, registrations, pending releases and in-flight are 0. Rune's UI-thread event loop and a dispatch on another thread are not exercised |
| Foreign-thread cleanup | **pass (fixture behavior)** | a thread that ends without closing its registration queues its release (see late work above). |
| Foreign-thread requests marshalled to the UI thread | **pass (fixture behavior)** (owner-exit race by inspection) | `foreign_thread.jac`: a click, close or replace from a thread that does not own the handle is queued (Mutex-guarded queue) and answered when the owning thread calls `retained_drain_requests`; the handler runs only on the owner (it raises if run elsewhere), never on the caller. Replace swaps and releases the old context on the owner; close releases. With no drain the caller's wait is bounded: `-5`, the request is withdrawn, nothing ran, and an unapplied replacement context is queued for release (not released on the foreign thread). A handle no thread owns (its thread ended, closed, stale) answers `-2` at once, also when the owner ends between routing and queuing (the owner check is repeated under the queue lock; a submit for a closed handle before shutdown is gated by `closed_submit_queued=1` in `shutdown.jac`, but the race itself, an owner ending between routing and queuing, is by inspection only); requests queued when `retained_shutdown` runs, and later ones, answer `-3` and their contexts are released; roots, registrations, pending and in-flight return to 0. The foreign callers in `foreign_thread.jac` are native test threads (`retained_foreign_*_start`, test-only). **A Jac `flow` worker as the caller**: `foreign_flow.jac` opens a handle on the main thread; the worker calls `wait flow retained_click`, `wait flow retained_replace` and `wait flow retained_close`, while the owner drains in a polling loop. Marker `foreign_flow_passed click=7 replace=new close=0 stale=-2 on_owner_only=1 submitted=3 run=3 released=2` (the handler raises if run outside the owner's drain; the old handle answers `-2`; roots, registrations, pending and in-flight return to 0). A plain (non-`wait flow`) call from the worker keeps the lock, so the owner cannot enter Jac and the call times out at `-5`. **Drain from the window loop**: `window.jac` switches the poll callback's drain off (`window_poll_drain(0)`), and a Jac worker's `wait flow retained_click` is answered by the turn hook alone: `window_turn_drain result=77 turn_drained=1 poll_drained=0 run=1 on_owner=1`, asserted in `verify_window.py`. The poll callback's own drain is wired but has no gate of its own. A request already taken by the owner is waited for until its handler returns (no timeout) |
| Jac exception inside a callback | **pass (fixture behavior, 0.6.1)** | `foreign_thread.jac`: a handler exception that no dispatcher caught does not abort. neojac returns 0 to Rust and raises the exception again in the Jac caller (from `retained_click` or the owner's `retained_drain_requests`; a raising `release` from `retained_close` was seen in a one-off run, not a gate). It surfaces by the next call after the Rust call, not necessarily at that call: a `try` around the bare call alone did not catch it; registrations and roots stay balanced and the foreign waiter gets `0` |
| Second exception while one is propagating | **pass (observed, 0.6.1)** | `second_panic.jac`: (1) a Rust panic unwinds out of `retained_click_panicking` and dropping the checked-out registration runs a Jac `release` that raises: no abort, the Rust `catch_unwind` contains the panic, the release exception surfaces in the Jac caller (`release raised`, the call's result is never assigned), released once, counters 0. (2) A handler closes its own handle and raises; the retired registration's raising `release` would run when the dispatch returns: only the handler's exception surfaces (`handler raised`) and the release body did not run (`released=0`; whether neojac then frees that Jac hold was not observed), the handle is closed and Rust's roots, registrations and in-flight are 0. Marker: `second_panic_observed no_abort=1 panic_release_raised='release raised' panic_call_result=-99 two_exceptions_surfaced='handler raised' second_release_body_ran=0 …`. A Rust panic raised inside a Rust `Drop` while another Rust panic unwinds (case 3) is observed to abort the process even inside the boundary's `catch_unwind` (rustc 1.99: `panic in a destructor during cleanup`, `thread caused non-unwinding panic. aborting.`, SIGABRT, seen as 134 from the shell and -6 from Python; the Rust runtime cannot be made to contain it). The test-only `double_drop_panic` (proof-counters) runs it in a child process (`native --double-drop-panic`), and `verify.py` ownership mode asserts the abort, the two panic messages and that nothing returned, printing `double_drop_panic_observed abort=1 exit=-6 contained_by_catch_unwind=0 first_panic_reported=1 destructor_panic_reported=1`. Jac callbacks cannot cause it, because neojac contains their exceptions; the crate's own `Drop` impls do not panic |
| Release single executable | **pass** | `verify.py`: `neojac build --release` stdout equals the development build, the release `all_gates` output equals the development gates (bar the timing line), and `readelf -d` of the release executable does not contain the string `libneojac-rust`. That is all it asserts: the other needed libraries (libm, libc, ld-linux, libpthread, libdl in the runs we looked at) are not asserted, and the baseline development build is only checked for the absence of `librune_actual_probe`. "Single executable" means no `libneojac-rust` companion, not a statically linked binary |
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
- Callback ownership is exercised on this fixture's single-switch tree only. Not covered:
  abnormal runtime
  teardown and shutdown while a dispatch is running on another thread (only same-thread refusal is tested). A Jac `flow` worker and the window turn hook as marshalling paths are covered (see the table).
  Panics: neojac 0.6.1 contains a Jac exception, and a Rust panic a shim catches (`RustPanic`),
  at the callback boundary (returns 0 to Rust, re-raised in the Jac caller; tested above), so no
  abort was reproduced for a Jac callback. Our `extern "C"` functions catch Rust panics (`-1`).
  A second Jac exception while one propagates, and a raising release during a Rust panic's unwind, are observed not to abort (`second_panic.jac`); a second Rust panic inside a Rust `Drop` during unwinding aborts by Rust's rules (cannot be contained; observed in a child process by `verify.py`, see the table).
  The Jac dispatchers still contain exceptions (reported as -10 and counted). The lifecycle, wait and turn counters are test-only (the
  `proof-counters` feature, on by default for this fixture); wait depth is Rust-side
  bookkeeping around the foreign call, and `nested_wait.jac`'s plain-call negative
  control (worker blocked before and after) is what backs the lock claim.
- Compiler regression fixtures (work package C) and the compiler-side #174 fix are not part
  of this fixture: the compiler source is not available here.
- Proof CI was skipped for this PR.
- Figures that come only from a past run's git-ignored `artifacts/` and **cannot be reproduced from the PR**: the turn count (575), `during=` tick counts (34, 395, 400), the `llvmpipe (LLVM 19.1.7, 256 bits)` GPU line, the `lspci`/`vulkaninfo`/`/dev/dri` absence, the 0.6.0 error counts (551 `E0603` + 11 `E0607`; 0.6.0 is not pinned here), the PNG sha256s and the 640x480 snapshot. Timings vary per run; the gates assert only bounds (`during > 0`, enters equal leaves).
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
python3 verify.py --mode all --snapshot
```

`verify.py` takes `--mode all|headless|ownership|worker-progress|window` (default all; exit 0 passed, 1 failed, 2 blocked, e.g. no desktop for `window`). Every mode first checks the Rust reference against the baseline Jac executable. It writes `artifacts/report.json` with per-gate results. The headless mode also builds release and compares it with the development build, requires one Rune version in `Cargo.lock`, and with `--snapshot` compares PNGs. The cases can
also be run on their own:

```sh
neojac build all_gates.jac -o gates-check && ./gates-check
neojac build ownership.jac -o ownership-check && ./ownership-check
neojac build late_work.jac -o late-check && ./late-check
neojac build shutdown.jac -o shutdown-check && ./shutdown-check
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

It writes the before/after screenshots and `window-report.json` under
`artifacts/window-066/`.

## Notes

- There is no `jac.toml` here on purpose, so `scripts/check.py` does not visit this example. A project file makes neojac treat the directory as a project that is built through an `archwire.jac` (E5153 on `neojac build main.jac`), and `neojac check` would run the native build script, which needs the neojac-built libxkbcommon that the check job does not have. `verify.py` builds and runs every program from scratch instead, and the files are kept `neojac fmt --check` clean by hand. This needs a maintainer's waiver of the repository's per-example check.
- The final link needs the neojac-built static XKB library and the `memfd_create`
  shim (`native/build.rs`, `native/compat.c`). These are environment inputs, not
  compiler workarounds.
- The old `/data/sources/rune-work` copy and `rune-modules-public.patch` are
  retired; unmodified Rune builds on 0.6.1.
- Historical records: `WIP.md` (0.5.4–0.5.7) and `VALIDATION.md` (0.5.3).

## Component identity and submission review on 0.6.7

The independent lifecycle reviewer found that overlapping submissions could
reuse a revision and a throwing adapter could leave a candidate eligible for
commit. The shared lifecycle now publishes only after submission returns,
rejects overlapping and inline installation, and distinguishes attempts even
when retrying a revision. The reviewer confirmed the acknowledgment fix and
flagged stale callbacks. Both generated row and control closures now check
the installed attempt. The regression invokes a stale row handler and checks
that the mounted counter stays unchanged.

The reviewer also checked the length-prefixed identity encoding and replacement
logic. The validation adapter exercises keyed parent reorder, identical local keys
under distinct parents, positional state, and changing a parent or child type.
The C adapter still exercises the flat two-row layout. Neither adapter implements
rollback of a host tree installed before notification.

[lifecycle-evidence.json](lifecycle-evidence.json) contains stdout from
`python3 verify_live_lifecycle.py --headless-only` and the same command with
`--wm-close`, plus their matching validation trace. Both passed. The four
lowering tests and local `neojac fmt --fix --check .` passed. The repository
check failed on docs, unsupported arch --text, package checks and the arena
example, and initially flagged formatting here that was subsequently fixed.
The desktop build and real Rune commit boundary remain unverified for this change.

## Logical frame hook review

The independent reviewer flagged hidden updates that waited for visibility,
a missing feature selection, shared build staging and missing provenance.
The verifier now stages the patched Rune checkout with the hook enabled,
isolates each build and records binary hashes. Hidden wakes drive pending
revisions, including the first installation. The reviewer confirmed all
four engine tests and checked the [release evidence](frame-evidence.json)
against the executable, five ELF dependencies, ten screenshots, WM close
record and both traces. The 35-line explicit unmount and 32-line close
traces each matched headless output byte for byte. The earlier limitation
on desktop verification is resolved for these two paths. Native rollback,
general component lowering and performance remain open.

## Todo app end to end (neojac 0.7.1)

`examples/rune_todo` is a keyed list with per-row state and effects. Built with neojac 0.7.1
(`neojac build --release todo`, needs `RUNE_PROBE_XKB_LIB_DIR`), it passes
`verify_todo_window.py` under Xvfb: four real xdotool clicks (toggle, reverse, add, drop), screenshot
assertions that row state survives Reverse and that Add leaves other rows alone, and the effect history
`+a:0 +b:0 -a:0 +a:1 +c:0 -b:0 -a:1 -c:0`. The check found one app bug: row handlers built in a loop
captured the last row's cell, so each row is now made by its own `item` function.
The staging tool and `stdjac` arch files now meet the 0.7.x lints. Not yet re-verified on 0.7.x: `rune_live`.
