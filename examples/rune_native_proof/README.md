# Native Rune linking baseline (#90)

This is the first implementation slice of [#90](https://github.com/jaseci-labs/neojac/issues/90),
under epic #89. It builds real Rune and rune-kit with neojac 0.6.1, compares a
Rust reference against a Jac caller, and checks a captured Jac callback during
real Rune input. The Jac build uses neojac's native Rust-module linker; it does
not load the historical probe library. A development build emits a companion
`libneojac-rust-*.so` beside the executable; keep them together.

On 0.6.1 the typed-import blockers [#145](https://github.com/jaseci-labs/neojac/issues/145)
and [#146](https://github.com/jaseci-labs/neojac/issues/146) are fixed.
`tree.jac` now builds a Rune tree from Jac calls and prints the same measured
center as the Rust reference, and `retained.jac` drives a real pointer press into
a retained Jac closure. `direct_tree.jac` calls `El`'s own builder methods
directly from Jac, not only the facade functions. `direct_058/` shows the same
compiler binding an ordinary `pub fn make_el() -> rune::El`. `window.jac` goes
further: it opens a real window on Rune's own event loop, receives an X pointer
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
python3 verify.py --neojac /absolute/path/to/neojac
```

`verify.py` runs the Rust reference, builds and runs the Jac executable,
compares their complete stdout (button center, toggled state and callback
result), records executable ELF dependencies, rejects a dependency on the
historical probe library, and runs the consolidated headless gates
(`all_gates.jac`: direct `El` builders, a Jac-built rune-kit `Kit`/`Switch`, a
`wait flow` worker, and retained ownership including replacement, exceptions,
self-close rejection, and depth-two callback re-entry), then `nested_wait.jac`
(depth-three foreign waits, a plain-call negative control, error and panic paths).
It also pins the compiler binary's SHA-256, builds a `--release` executable that
must match both the development build and the Rust reference, and checks that it
needs no companion library. Results and command
logs go to `artifacts/`; missing prerequisites fail visibly. Pass `--snapshot`
to additionally render an offscreen PNG with the Rust reference. An offscreen
PNG is not proof of an interactive window; `verify_window.py` below is.

To check the interactive window from a desktop session:

```sh
DISPLAY=:1 python3 verify_window.py --xkb-lib-dir /absolute/path/to/xkb-build
```

It builds `window.jac`, finds the `Jac/Rune native window` window, records its
size and a screenshot of the window itself, focuses it, clicks its centre with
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
foreign_wait_passed frames=97 ticks_during=50
ownership_baseline_passed registrations=8 releases=8 late_rejected=8
ownership_replacement_passed replacement=1 exception=1 late=1
ownership_reentry_passed self_close_rejected=1 releases=1 roots=0 registrations=0 in_flight=0
ownership_nested_passed depth=2 callbacks=2 releases=2 roots=0 registrations=0 in_flight=0
ownership_tokens_passed clones=14 final_drops=14
nested_wait_passed depth=3 enters=3 leaves=3 pre_callback_ticks>0 inner_ticks>0 blocked_before=0 blocked_after=0
nested_wait_errors_passed contained=1 later_wait_progress=1 closed_handle=-2 replace_closed_released=1 panic_closed=1 depth=0 roots=0 clones=3 final_drops=5
```

The Rust reference and the Jac executable print identical layout and callback
lines. `tree.jac` prints `center=(60, 48.25)`, the same measured center.
`retained.jac` prints `center=(160, 120) first=42 second=43` and `calls=2` on a
real pointer press, after registration returned. `all_gates.jac` is the same
headless cases in one build, so a 20 GiB machine does not keep a toolchain copy
per case; the smaller files remain as minimal repros.

`direct_tree.jac` also builds a rune-kit `Switch` from Jac (`Kit.neutral(True)`, `Switch.new(True)...build(kit)`; `lib.rs` re-exports both types) and prints `switch_center=(160, 120)`, which `verify.py` asserts. This exercises Jac construction of `Kit`/`Switch` only as a center smoke check.

`all_gates.jac` (only) also rebuilds the Rust `view(State::default(), Cx)` tree in Jac with direct `El` builders, typed `rune::tok` `Color` values (`tok_accent`, the theme's bg and text) passed to `El.fill`/`El.color`, and a Jac `Switch`. It compares Rune's `accessibility_json()` + `a11y_json()` for the two trees byte-for-byte and the `Color::hex()` strings of the theme bg, text and accent, then prints `themed_tree_parity_passed json_bytes=... bg=... text=... accent=...`, which `verify.py` asserts. Scope: this one fixture's tree (structure, names, keys, bounds, hex tokens). Colors are not part of the accessibility JSON, so under `verify.py --snapshot` `snap_tree.jac` renders the same tree with Rune's `--snap` flag and its PNG must equal the Rust view's byte for byte (a different accent index changes it). `Cx` has no public constructor and stays Rust-side; Jac does not construct or read it. `Theme` fields are not bound by neojac 0.6.1 (`theme.bg` is E1030), so `theme_bg`/`theme_text` getters in `lib.rs` stand in. Arbitrary colors, theme editing and full rendering remain untested.

`direct_tree.jac` prints the same `center=(60, 48.25)` while calling `El`'s own
methods (`.w_full()`, `.h_full()`, `.label()`, `.size()`, `.child()`), not the
facade functions. `foreign_wait.jac` prints
`foreign_wait_passed frames=95 ticks_during=50`: a `flow` worker advanced 50
times during a one-second Rune pump called with `wait flow`. A release build
runs the same baseline from one executable whose `readelf -d` names only system
libraries.

`ownership.jac` balances eight create/click/close cycles and rejects late
dispatch and duplicate close. On a live registration it replaces the handler
(`retained_replace`): the old context is released at the swap and the handle
reaches only the new handler. A handler that raises is contained by the
dispatcher (`-10`) and its registration still closes and releases.

`verify_window.py` (X display, `xdotool`, `xwininfo`, `scrot`):

```text
window: 420x400, mapped, screenshot 420x400 (478 colours)
window_open baseline=5
jac_press=1 during=34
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
- Foreign-thread cleanup: a handle registered on one UI thread is rejected from
  another rather than marshalled. This baseline requires close on the
  registering thread before the runtime retires.
- The component runtime: frames, keys, state, effects and failure semantics
  (Milestone B).

Neither a C-only widget whitelist nor passing this baseline closes #90.

## Retained callback baseline

`ownership.jac` registers a captured handler in a function, returns its handle,
and only then dispatches real Rune pointer input. The Rust state and retained
Rune closure share an `Rc` token; its final drop releases the Jac hold through a
named, non-throwing release callback. Eight create/click/close cycles require
exactly eight releases and reject post-close dispatch and duplicate close.
Handles are monotonic process-wide identities, stored per UI thread; a handle
from another thread is rejected. Explicit close on the registering thread is
required before runtime retirement. Dispatch temporarily removes its runtime
from the registry, so recursive operations on the same handle are rejected.

This establishes the bounded ownership path, including replacement and
contained exceptions. Queued work, foreign-thread cleanup and Rune's own
window-turn hook (`App::turn_scope`) still need the later protocol and tests. Do not use this baseline
as a production UI host.

## Files

- `verify.py` — the 0.6.1 verification above.
- `verify_window.py` — the interactive window check (needs an X display).
- `main.jac`, `all_gates.jac`, `nested_wait.jac`, `snap_tree.jac` (pixel parity, with `--snapshot`), `ownership.jac`, `tree.jac`,
  `direct_tree.jac`, `foreign_wait.jac`, `retained.jac`, `window.jac` — the Jac cases.
  `verify.py` runs `main.jac`, `all_gates.jac` and `nested_wait.jac`; the rest are
  standalone repros run by hand (`window.jac` by `verify_window.py`).
- `inputs.json`, `prepare.py`, `API_INVENTORY.md`, `DEPENDENCY_LEDGER.md` — pins, the
  XKB preparer, the exercised-API inventory (with the editor adapter signatures) and
  the owner/dependency ledger.
- `native/` — the Rust reference and the crate the Jac imports.
- `direct_058/` — the minimal typed `rune::El` import, with its own README.
- `STATUS.md` — the current gate table.
- `WIP.md` — historical 0.5.4–0.5.7 record.
- `VALIDATION.md` — historical 0.5.3 record.
