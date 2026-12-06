# Native Rune linking baseline (#90)

This is the first implementation slice of [#90](https://github.com/jaseci-labs/neojac/issues/90),
under epic #89. It builds real Rune and rune-kit with neojac 0.6.1, compares a
Rust reference against a Jac caller, and checks a captured Jac callback during
synthetic Rune pointer input (and, in window.jac, a real X click). The Jac build uses neojac's native Rust-module linker; it does
not load the historical probe library. A development build emits a companion
`libneojac-rust-*.so` beside the executable; keep them together.

On 0.6.1 the typed-import blockers [#145](https://github.com/jaseci-labs/neojac/issues/145)
and [#146](https://github.com/jaseci-labs/neojac/issues/146) are fixed.
`tree.jac` now builds a Rune tree from Jac calls and prints the same measured
center as the Rust reference, and `retained.jac` drives a synthetic Rune pointer_down/pointer_up press into
a retained Jac closure. `direct_tree.jac` calls `El`'s own builder methods
directly from Jac, not only the facade functions. `direct_058/` shows the same
compiler binding an ordinary `pub fn make_el() -> rune::El`. `window.jac` goes
further: it opens a real window on Rune's own event loop, receives a real X pointer
click in a retained Jac closure, quits itself and returns to Jac.

The #90 evidence on 0.6.1 is partial (see the acceptance notes in
`STATUS.md`, `API_INVENTORY.md`, and `DEPENDENCY_LEDGER.md`). The compiler pin
remains 0.6.1, and the clean build still
gets Rune's `[patch.crates-io]` table from an isolated Cargo config rather than
from the module manifest. [#174](https://github.com/jaseci-labs/neojac/issues/174)
is closed: its fix landed in neojac PR #178 (`69b631c`, merge `0b767821`) on main
after 0.6.1, but it has not been verified against this fixture. A release build is
one self-contained executable, and `foreign_wait.jac` shows a `flow` worker
advancing while `wait flow pump(...)` holds Rune, so the program's lock is
released during a foreign wait and taken again for a callback. A plain Rust call
keeps the lock by contract (neojac #91). The component runtime remains
Milestone B.

## Pins

| | |
| --- | --- |
| neojac | `0.6.1`, build `1cf52dd988a8`, linux-x86_64 |
| Rune | `41cfc073ca5845f1d689a41535d796f37a8f7eba`, `default-features = false`, `embedded-fonts` |
| XKB | `libxkbcommon 1.7.0`, static, built by `prepare.py` |
| machine | 4 vCPU, 8 GiB, 20 GiB `/data` |

`inputs.json` is the machine-readable record of these pins and the eight
`[patch.crates-io]` entries Rune needs.

## Build

Use Linux x86_64, neojac 0.6.1, Meson, Ninja, Bison, pkg-config and a Vulkan
implementation for snapshots.

Build the pinned libxkbcommon with neojac cc (Python 3.12+ required):

```sh
python3 prepare.py --neojac /absolute/path/to/neojac --cache /absolute/path/to/cache
```

Export the static-library directory printed by the preparer:

```sh
export RUNE_PROBE_XKB_LIB_DIR=/absolute/path/to/xkb-build
export CARGO_BUILD_JOBS=2
export CARGO_TARGET_DIR=/absolute/path/to/persistent/target
python3 verify.py --neojac /absolute/path/to/neojac --mode all
```

`verify.py` has modes `headless`, `ownership`, `worker-progress` and `window` (default
`all`); exit 0 is passed, 1 failed, 2 blocked (for example no desktop for `window`,
which is reported blocked, never passed). Every mode runs the Rust reference, builds and
runs the Jac executable, compares their complete stdout (button center, toggled
state and callback result), records executable ELF dependencies and rejects a
dependency on the historical probe library. `headless` then runs `all_gates.jac`
(direct `El` builders, a Jac-built rune-kit `Kit`/`Switch`, a themed tree compared
with the Rust view; centres are compared within a 0.01 tolerance), requires one
Rune version in `Cargo.lock`, and compares the release build and release gates with
the development ones. `worker-progress` runs the barrier-driven worker wait and
`nested_wait.jac` (depth-three foreign waits, a plain-call negative control, error
and panic paths). `ownership` runs `ownership.jac` (cycles, replacement, self-close,
nested dispatch), `foreign_thread.jac` (click, close and replace from another thread
marshalled to the owning thread, bounded waits, shutdown, uncaught handler exceptions),
`foreign_flow.jac` (a Jac `flow` worker is the foreign caller of click, replace and close),
`second_panic.jac` (a Jac exception raised while a Rust panic, or another exception, is propagating),
`late_work.jac` (generations, stale handles, replacement inside a
handler, handler errors, a thread ending without closing), `shutdown.jac` (ordered
shutdown, late work rejected) and `retained.jac`. It also pins the compiler binary's SHA-256, builds a `--release` executable that
must match both the development build and the Rust reference, and checks that it
needs no companion library. Results and command
logs go to `artifacts/`; missing prerequisites fail visibly. Pass `--reference` (implied by `--mode all`)
to additionally render an offscreen PNG with the Rust reference. An offscreen
PNG is not proof of an interactive window; `verify_window.py` below is.

To check the interactive window from a desktop session:

```sh
DISPLAY=:1 python3 verify_window.py --xkb-lib-dir /absolute/path/to/xkb-build
```

It builds `window.jac`, finds the `Jac/Rune native window` window, records its
size and a screenshot of the window itself (right size, at least 8 colours, not blank; it is not colour-compared with any expected tree), requires the window owner pid (`xdotool getwindowpid`) to be reported and to equal the launched process, focuses it, clicks its centre with
`xdotool`, and checks that the program quit itself and returned to Jac.

### The module patch table

neojac builds a Rust module under a generated root crate, and cargo reads
`[patch]` only at a workspace root, so the table in `native/Cargo.toml` is
ignored ([#174](https://github.com/jaseci-labs/neojac/issues/174)). `verify.py`
therefore writes the same eight entries from that manifest into an isolated
`artifacts/cargo-home/config.toml` and points `CARGO_HOME` at it. The Cargo
registry and git caches are symlinked in, so the workaround stays per-project.
Remove it only after re-verifying on a compiler that includes the #174 fix
(PR #178, post-0.6.1); that has not been done.

To open the Rust window:

```sh
neojac cargo run --locked --manifest-path native/Cargo.toml -- --window
```

## What passes on 0.6.1

`verify.py`:

```text
center_before=(60.0, 48.25); state=false
center_after=(60.0, 48.25); state=true
native_baseline_passed callback=42
facade_center=(60, 48.25)
direct_center=(60, 48.25)
switch_center=(160, 120)
themed_tree_parity_passed json_bytes=758 bg=#121314ff text=#eff0f2ff accent=#4392f7ff
foreign_wait_passed frames=19 ticks_during=5
ownership_baseline_passed registrations=8 releases=8 late_rejected=8
ownership_replacement_passed replacement=1 exception=1 late=1
ownership_reentry_passed self_close_deferred=1 releases=1 roots=0 registrations=0 in_flight=0
ownership_nested_passed depth=2 callbacks=2 releases=2 roots=0 registrations=0 in_flight=0
ownership_tokens_passed clones=14 final_drops=14
double_drop_panic_observed abort=1 exit=-6 contained_by_catch_unwind=0 first_panic_reported=1 destructor_panic_reported=1
shutdown_passed refused_busy=1 released=3 late_click=-3 late_replace=-3 late_open=-3 late_close=-3 repeat=0 owned_elsewhere=-6 worker_stale_deferred=1 worker_late_deferred=1 late_submit_drained=1 closed_submit_queued=1 roots=0 registrations=0 pending=0 in_flight=0
foreign_thread_marshalled_passed click=1 replace=1 close=1 on_owner_only=1
foreign_thread_timeout_passed click=-5 close=-5 replace=-5 withdrawn=3 replacement_queued=1 registration_intact=1
foreign_thread_exception_passed click_raised=1 drain_raised=1 foreign_result=0 close=0 registrations=0
foreign_thread_shutdown_passed unowned=-2 queued=-3 late=-3 roots=0 registrations=0 pending=0 in_flight=0
foreign_flow_passed click=7 replace=new close=0 stale=-2 on_owner_only=1 submitted=3 run=3 released=2
second_panic_observed no_abort=1 panic_release_raised='release raised' panic_call_result=-99 two_exceptions_surfaced='handler raised' second_release_body_ran=0 roots=0 registrations=0 in_flight=0
late_work_passed stale_rejected=1 replace_in_handler=1 callback_errors=1 foreign_thread_queued=1 drained=1 roots=0 registrations=0 in_flight=0
nested_wait_passed depth=3 enters=3 leaves=3 pre_callback_ticks>0 inner_ticks>0 blocked_before=0 blocked_after=0
nested_wait_errors_passed contained=1 later_wait_progress=1 closed_handle=-2 replace_closed_released=1 panic_closed=1 depth=0 roots=0 clones=3 final_drops=5
```

The Rust reference and the Jac executable print identical layout and callback
lines. `tree.jac` prints `center=(60, 48.25)`, the same measured center.
`retained.jac` prints `center=(160, 120) first=42 second=43` and `calls=2` on a
synthetic pointer_down/pointer_up press (not an X click), after registration returned. `all_gates.jac` is the tree and wait
cases in one build, so a 20 GiB machine does not keep a toolchain copy per case; the
smaller files remain as minimal repros.

`direct_tree.jac` also builds a rune-kit `Switch` from Jac (`Kit.neutral(True)`, `Switch.new(True)...build(kit)`; `lib.rs` re-exports both types) and prints `switch_center=(160, 120)`, which `verify.py` asserts. This exercises Jac construction of `Kit`/`Switch` only as a center smoke check.

`all_gates.jac` (only) also rebuilds the Rust `view(State::default(), Cx)` tree in Jac with direct `El` builders, typed `rune::tok` `Color` values (`tok_accent`, the theme's bg and text) passed to `El.fill`/`El.color`, and a Jac `Switch`. It compares Rune's `accessibility_json()` + `a11y_json()` for the two trees byte-for-byte and the `Color::hex()` strings of the theme bg, text and accent, then prints `themed_tree_parity_passed json_bytes=... bg=... text=... accent=...`, which `verify.py` asserts. Scope: this one fixture's tree (structure, names, keys, bounds, hex tokens). Colors are not part of the accessibility JSON, so under `verify.py --reference` (and in `--mode all`) `snap_tree.jac` renders the same tree with Rune's `--snap` flag and its PNG must equal the Rust view's byte for byte (a different accent index changes it). `Cx` has no public constructor and stays Rust-side; Jac does not construct or read it. `Theme` fields are not bound by neojac 0.6.1 (`theme.bg` is E1030), so `theme_bg`/`theme_text` getters in `lib.rs` stand in. Arbitrary colors, theme editing and full rendering remain untested.

`direct_tree.jac` prints the same `center=(60, 48.25)` while calling `El`'s own
methods (`.w_full()`, `.h_full()`, `.label()`, `.size()`, `.child()`), not the
facade functions. `foreign_wait.jac` prints
`foreign_wait_passed frames=95 ticks_during=50`: a `flow` worker advanced 50
times during a one-second Rune pump called with `wait flow` (a fixed-length repro; the
verified gate in `all_gates.jac` uses `pump_until`, which returns once the worker's own counter
has advanced five times, so frames and ticks vary). A release build
runs the same baseline from one executable whose `readelf -d` output does not name
`libneojac-rust` (the only thing asserted; other needed libraries are not checked).

`ownership.jac` balances eight create/click/close cycles and rejects late
dispatch and duplicate close. On a live registration it replaces the handler
(`retained_replace`): the old context is released at the swap, the call returns a
new handle (a new generation), and the old handle is stale. A handler that raises is contained by the
dispatcher (`-10`) and its registration still closes and releases.

`verify_window.py` (X display, `xdotool`, `xwininfo`, `scrot`):

```text
window: 420x400, mapped, screenshot 420x400 (478 colours)
window_open baseline=5
jac_press=1 during=34
window_turn_drain result=77 turn_drained=1 poll_drained=0 run=1 on_owner=1
window_closed hits=1 during=395 ticks=400
```

`window.jac` builds the tree with facade calls, `stage_window` installs it, and
`wait flow run_staged_window()` hands it to Rune's event loop. A `flow` worker
ticks a Rust counter while the loop runs; the callback takes the program's lock
again and prints how far it got (`during=34`). The script focuses the window,
clicks its centre, and the retained Jac closure records the press. A `poll`
deadline calls `Tx::quit`; `run_staged_window` asks for `rune::orderly_exit()`
so the event loop drops the runtime and returns instead of ending the process.
That return is what lets the program print its final line and join the worker.

## Remaining gates

- On the pinned 0.6.1 the module `[patch.crates-io]` table is not carried into
  neojac's generated root; `verify.py` supplies it through an isolated
  `CARGO_HOME/config.toml`. [#174](https://github.com/jaseci-labs/neojac/issues/174)
  is closed (PR #178, post-0.6.1) but unverified against this fixture.
- Foreign-thread requests: a click, close or replace from another thread is queued
  and run by the owning thread (`retained_drain_requests`), with a bounded wait
  (`-5`). Proven with native test threads and with a Jac `flow` worker calling
  `wait flow retained_click/replace/close` (`foreign_flow.jac`; a plain call from
  the worker would keep the lock and time out at `-5`). The window turn hook's drain is
  asserted in `window.jac` with the poll callback's drain switched off. Closing on the registering thread
  remains the normal path.
- The component runtime: frames, keys, state, effects and failure semantics
  (Milestone B).

Neither a C-only widget whitelist nor passing this baseline closes #90.

## Retained callback baseline

`ownership.jac` registers a captured handler in a function, returns its handle,
and only then dispatches synthetic Rune pointer input (pointer_down/up on the runtime, no X server). The Rust state and retained
Rune closure share an `Rc` token; its final drop releases the Jac hold through a
named, non-throwing release callback. Eight create/click/close cycles require
exactly eight releases and reject post-close dispatch and duplicate close.
A handle is a slot plus a generation, stored per UI thread; a stale generation, a
closed handle or one no live thread owns is rejected (-2) without reading a Jac
pointer. A click, close or replace from another thread is queued for the owner,
which runs it in `retained_drain_requests` (also called from the window loop's turn
hook and poll); the caller waits up to two seconds and gets `-5` if the owner did
not take it (nothing ran). A caller holding the Jac lock must `wait flow` for the
wait. Queued requests answer `-3` at shutdown. A handler may close or replace its own handle: the registration
retires, or the new handler takes over, when the dispatch returns, and each
context is released exactly once. A thread that ends without closing queues its
Jac releases (no Jac call without the program lock); `retained_drain_releases` runs
them on a live Jac thread. Explicit close on the registering thread is still the
normal path.

`retained_shutdown` is the ordered close: it refuses (`-4`) while a dispatch is running
on the registering thread, and answers `-6` (OWNED_ELSEWHERE) when other threads still
own registrations. Otherwise it rejects new work, drops that thread's retained
runtimes, handlers and trees, runs queued releases and returns how many Jac releases
ran. The count is per thread. After it, click, replace, open and close return `-3`. A
late replace or open does not release inline: its context is queued and released by the
next drain (`retained_drain_releases` or a repeat shutdown), so the release runs where
the Jac lock is held. A second shutdown returns 0 only when nothing is queued. It does
not wait for a dispatch on another thread.

This establishes the bounded ownership path, including replacement, contained
exceptions and late work, and marshals other threads' requests to the owner, including
from a Jac `flow` worker as the foreign caller (`foreign_flow.jac`). The poll callback's
own drain has no gate of its own (the window turn hook's drain does), and compiler
regression fixtures are not covered. Do not use this baseline
as a production UI host.

## Files

- `verify.py` — the 0.6.1 verification above.
- `verify_window.py` — the interactive window check (needs an X display).
- `main.jac`, `all_gates.jac`, `nested_wait.jac`, `late_work.jac`, `shutdown.jac`, `snap_tree.jac` (pixel parity, with `--reference`), `ownership.jac`, `foreign_thread.jac`, `foreign_flow.jac`, `second_panic.jac`, `tree.jac`,
  `direct_tree.jac`, `foreign_wait.jac`, `retained.jac`, `window.jac` — the Jac cases.
  `verify.py` runs all of them except `tree.jac`, `direct_tree.jac` and
  `foreign_wait.jac` (standalone repros run by hand); `window.jac` runs under `verify_window.py`.
- `inputs.json`, `prepare.py`, `API_INVENTORY.md`, `DEPENDENCY_LEDGER.md` — pins, the
  XKB preparer, the exercised-API inventory (with the editor adapter signatures) and
  the owner/dependency ledger.
- `native/` — the Rust reference and the crate the Jac imports.
- `direct_058/` — the minimal typed `rune::El` import, with its own README.
- `STATUS.md` — the current gate table.
- `WIP.md` — historical 0.5.4–0.5.7 record.
- `VALIDATION.md` — historical 0.5.3 record.
