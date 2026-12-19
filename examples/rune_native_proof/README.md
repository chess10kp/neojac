# Native Rune linking baseline (#90)

See [package validation](PACKAGE_VALIDATION.md) for the standalone Jac consumer
and [generated binding tests](IMPORTS.md) for import, Kit and async checks
with bounded build memory.
[The Kit and event checks](KIT_AND_EVENT_GATES.md) cover nested controls, state transitions and typed input.
See [native host checks](NATIVE_VALIDATION.md) for render scopes, input transactions,
window wakeups and the Rust comparison.

## Checking saved evidence

Run these commands from this directory. The unit tests use Python and the neojac formatter. The second command needs only Python.
The last also needs the public Rustdoc JSON for the pinned Linux build.
The checks reconstruct staged sources, validate recorded behavior and
recompute per-family call counts. To reproduce a binary or exercise a real
display, use the individual build commands in the linked guides.

```sh
python3 -m unittest discover
python3 verify_runtime_records.py
python3 parity_report.py --rustdoc "$RUSTDOC" --check
```

See the [combined API report](API_GAPS.md) for missing direct calls and
the [scheduler guide](SCHEDULER.md) for independent timer and socket tasks.

## Scalar call matrix

`scalar_cases.py` generates `scalar_matrix.jac` from the public rustdoc JSON:
every unverified callable whose arguments are all scalars or strings, called
on a receiver built by a scalar constructor. `scalar_excluded.json` lists the
callables the compiler rejects, each with its diagnostic. Regenerate with
`python3 scalar_cases.py /path/to/target/doc > scalar_matrix.jac`, then run
`verify_scalar.py` like the Kit verifier. In a cold cache export `RUSTFLAGS`
with `-Lnative=` for the `psm` and `blake3` build outputs first (see above).

## Factory components on neojac 0.6.7

[The component runtime](../../stdjac/native_ui.jac) has a separate
[implementation](../../stdjac/impl/native_ui.impl.jac). The verifier stages
both files as a local Jac module because the installed compiler ships its own
stdjac. The [project graph](../../stdjac/archwire.jac) declares imports between
runtime modules. Standalone gates read `neojac arch --json` and turn the
selected wires into local imports. The package stager creates matching wires
inside the consumer's copy of the library. No JSX preprocessing is involved.

Run `python3 verify_components.py` here for the C headless gate. Add
`--rune-source /path/to/rune` for the release Rune gate, using the Linux build
environment below. Add `--rustdoc /path/to/target/doc` for the API report.
The matching rustdoc files come from the patched proof's desktop manifest
with the same crate features, using a toolchain supporting rustdoc JSON.

```sh
cargo rustdoc -p rune --lib -- -Z unstable-options --output-format json
cargo rustdoc -p rune-kit --lib -- -Z unstable-options --output-format json
```

[The C fixture](component_runtime.jac) exercises keyed lists, failures,
polling and isolated roots. [The Rune fixture](component_rune.jac) keeps one
ComponentHost across five counter installations and four pointer presses.
It also runs [279 layout cases](builder_matrix.jac) and a native editor
with paste and IME. See [coverage](API_INVENTORY.md) for per-type counts.
Regenerate the matrix with
`python3 builder_cases.py /path/to/doc/rune.json > builder_matrix.jac`.

For the X11 gate, add `--binary-out /tmp/rune-window-counter` when running
the release verifier, then run
`xvfb-run -a python3 verify_component_window.py /tmp/rune-window-counter`.
The same executable accepts `--window` for direct use. The window test
sends four clicks, checks a distinct caption region before every click,
and compares the exact entry and cleanup history at shutdown. The sample
quits after its fifth installed revision. The window uses Rune's poll hook
and requests a wake after input and installation. There is no periodic
100 ms timer in this component path.

For structured state run `python3 verify_collections.py`. The
[collection hooks](../../stdjac/native_collections.jac) accept homogeneous
lists and string-keyed maps of integer, float, boolean or string values.
Pass a scalar example before the initial contents to fix the type even
when the collection starts empty. For example, `list_state(ui, frame,
"rows", 0, [1, 2])` creates integer state. Both initial contents and
subsequent replacements are copied. Modify a snapshot from `read_list` or `read_map`
and pass it to `assign_list` or `assign_map`, or use `append` and `put` for
single changes. These operations copy the collection and schedule a view.
Use ordinary state cells for task publication through leases. The
[collection test](component_collections.jac) covers synchronous updates,
alias isolation, coalescing, hook types, abort, removal and shutdown in
the [debug profile](collections-evidence.json).

For application objects, use [record_state](../../stdjac/native_records.jac)
with a stable schema name and pure encode and decode functions. The encoder
returns a string. The decoder must reconstruct a fresh object on every read.
Keep the codec compatible across renders and change the component key to
reset the schema. Call `assign` to replace a value or `update` with a pure
function that receives a copy and returns the next value. The runtime
checks the decoded type. The application owns round-trip fidelity.
The [draft example](component_records.jac) covers input aliases, failed
encodes, two edits before the next render, an aborted schema change and
writes after close. Run `python3 verify_records.py` for the
[debug test](records-evidence.json).

For async effects run `python3 verify_tasks.py`. The [task module](../../stdjac/native_tasks.jac)
runs under an existing Jac asyncio TaskGroup. Keep the group open until
`close_root` and publish through `publish_task` with the supplied lease.
Only cells registered in the same component are eligible. Cleanup revokes
the lease before requesting cancellation, so even a write in the cancelled
task's `finally` block is refused. Returning from the task also revokes
the lease. Direct writes to a retained cell bypass this cooperative guard.

Run `python3 verify_driver.py --tcp` for the [standalone driver](../../stdjac/native_driver.jac).
The [driver example](component_driver.jac) runs on the native Jac asyncio
thread. It waits on an Event when idle, batches writes, and holds further
submissions while a host decision is pending. In a render, call `bind_input`
to associate an action with that root and revision. Deliver input through
`dispatch_input`, publish task results through `publish_update` and deliver
deferred installation or discard through `resolve_view`. Keep the group
reserved for component effects. Call `stop_views` and await the driver
to join cancellation and cleanup. The adapter owns pending host resources.
The [driver evidence](driver-evidence.json) covers pipe readiness during
shutdown, a timer, root isolation and TCP loopback. A separate [X11 test](REACTOR.md) runs an explicit
timer and TCP reader in the Rune loop. A [headless integration run](async-host-evidence.json)
uses a real Rune host with an asyncio task. Two timer writes produce one
installation at 20, a single pointer click produces 21, and shutdown revokes
a pending task before it can publish again. All three release runs passed.

For a staged project with a reusable desktop driver, see the
[interactive counter](../rune_live/README.md). Its `--async-demo` mode uses
`run_async_component` and an effect that writes twice from a coroutine.
The [Linux event loop](SCHEDULER.md) discovers timer and socket waits through
epoll. The same driver module exposes `run_component` for synchronous views
and `run_scheduled_component` for explicit scheduling. To manage the root yourself,
follow these steps.

1. Create a `native_root()`. Call `begin_view` for the initial view and when
   `schedule.dirty` is set and there is no outstanding submission.
   Alternatively, pass the publishing callback to `poll_view`. It submits
   at most once per turn and aborts a failed submission.
2. Register each `component` under a parent identity with an explicit key or
   a nonnegative source position. Use `subtree_key` for local element keys.
   Within a retained component, give hooks stable names and types.
3. Read typed cells with `read()`. Use `write_cell` in handlers or effects.
   State accepts integer, float, boolean and string values. Ref writes do
   not schedule work. Keep mutable ref contents out of render-time mutations.
4. Register synchronous effects with a list of string dependencies and an
   entry closure returning cleanup. Capture the values cleanup should see.
   Unchanged dependencies keep the previous closure. All exits precede new
   entries. Errors are reported after processing the other effects. A committed
   scene stays installed when an effect fails.
5. Call `submit_view` before handing the tree to the adapter. Call `abort_view`
   on failed construction or discard. Call `commit_view` once at installation.
   Dispatch retained actions with their original root and token. Call
   `close_root` after the host stops dispatching. Repeated closes are safe.

The adapter owns callback routing. The current `dispatch` handles synchronous
integer results and the caller supplies the handler. Root internals are
implementation details. This is a cooperative API on the UI thread, with no
compiler-enforced isolation or automatic rewriting of field assignments.
The synchronous driver only advances synchronous effects. Use an async driver for timer and I/O wakeups.

### Reproduce the coverage report

Run `python3 -m unittest test_checked_in_report` for the offline audit.
It checks staged matrix fingerprints and release traces, then recomputes
direct callable counts from the saved evidence. The offline check uses the
family totals in the report. `python3 parity_report.py` checks only the
base component, task and window records.
With the recorded rustdoc files, `python3 parity_report.py --rustdoc /path/to/doc --check`
rebuilds the inventory, checks individual method names and compares the
[family report](API_GAPS.md). For new builds, store the
outputs in a fresh directory. Set `RUNE_SOURCE` to the Rune checkout,
`DOCS` to the matching rustdoc directory and `OUT` to the output directory.
Use the build environment described below, with the Cargo target directory
configured for the Rust tests only.

Run `python3 parity_report.py --rustdoc "$DOCS" --callables` for JSON rows
with each callable's canonical path, aliases and direct-call disposition.

```sh
set -e
mkdir -p "$OUT"
./bounded_build.sh python3 verify_tasks.py > "$OUT/task-evidence.json"
./bounded_build.sh python3 verify_components.py --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" \
  --binary-out "$OUT/counter" > "$OUT/component-evidence.json"
python3 prepare_view_engine.py "$RUNE_SOURCE" "$OUT/stage" > "$OUT/rust.log" 2>&1
xvfb-run -a python3 verify_component_window.py "$OUT/counter" > "$OUT/window.json"
python3 window_record.py "$OUT/window.json" "$OUT/rust.log" > "$OUT/component-window-evidence.json"
# Run each recorded matrix in its own bounded user service, one at a time.
for name in kit variant model editor runtime el app tx overlays workspace window_api functions window-config
do
  test -f "$name-evidence.json" || continue
  case "$name" in
    model|editor|runtime) set -- verify_models.py --family "$name" ;;
    app|tx) set -- verify_app.py --family "$name" ;;
    variant) set -- verify_variants.py ;;
    window-config) set -- verify_window_config.py ;;
    *) set -- "verify_$name.py" ;;
  esac
  ./bounded_build.sh python3 "$@" --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" \
    > "$OUT/$name-evidence.json"
done
python3 parity_report.py --evidence "$OUT" --rustdoc "$DOCS" > "$OUT/API_GAPS.md"
diff -u API_GAPS.md "$OUT/API_GAPS.md"
```

## Rune logical frame verification on neojac 0.6.7

The release lifecycle window passed real X11 input, screenshot checks,
explicit removal and XFWM close while mounted. Both traces match the C
headless adapter. [Frame evidence](frame-evidence.json) records the patch,
binary and image hashes, the event traces and four real engine tests.
See the live fixture instructions below for build dependencies.

`python3 verify_foreign_wait.py` isolates a compiler regression. The debug
compiler fails on a Rust `wait flow` call while the release build returns 42.
The lifecycle verifier therefore builds the desktop program with
`--release`. To separate compilation from the display session, use
`python3 verify_live_lifecycle.py --build-only`, then pass the printed path
to `--binary` with `--headless` on X11. Add `--wm-close` under an EWMH
window manager for the second path.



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

For `factory_counter.jac.jsx`, use a fresh X11 display (`xvfb-run`,
`xauth`, `xdotool`, and `scrot` required), with the same desktop build setup:

```bash
xvfb-run -a -s '-screen 0 1024x768x24' python3 verify_factory_counter.py \
  --xkb-lib-dir /absolute/path/to/xkb-build
```

The verifier first lowers the JSX to plain `.jac`, then runs `neojac build`
on that generated file. It saves the generated Jac with the build log.
It then sends one pointer click to the fixture's Increment button, checks
that the label's repaint marker changes from magenta to green, then requires
the exact counter trace and a clean exit. It leaves screenshots and logs in a
fresh `artifacts/factory-counter-*` directory. Use `--binary /path/to/factory-counter`
for a runtime-only check. The marker checks repaint, not the rendered text glyphs.

`lower_jsx.py` is an opt-in preprocessor for this fixture. `jsx!` marks an
element expression; comparisons and other Jac outside marked elements are
copied as-is. The subset is case-sensitive:

- `<Counter>` has no attributes and takes exactly one `<Label />` followed by
  one `<Button />`, ending with `</Counter>`.
- `<Label caption={...} changed={...} />` and
  `<Button key={...} caption={...} handler={...} />` are self-closing. All
  attributes are required, in that order. Each `{...}` contains one Jac
  expression; quote and comment contents do not close the expression.
- No spreads, quoted attribute shorthand, JSX inside attributes, text children,
  fragments, or arbitrary tags. Malformed markup reports input file, line,
  and column. The compiler checks the Jac expressions and types.

The tags become positional calls to the existing typed `counter_desc`,
`label_desc`, and `button_desc` factories. Each expression appears once in
source order; the handler remains a `Callable[[], int]`. Rune still receives
the tree from ordinary Jac rendering code. To inspect the lowering alone:

```sh
python3 lower_jsx.py factory_counter.jac.jsx -o /tmp/factory_counter.jac
python3 -m unittest -v test_lower_jsx
```

It builds `window.jac`, finds the `Jac/Rune native window` window, records its
size and a screenshot of the window itself (right size, at least 8 colours, not blank; it is not colour-compared with any expected tree), requires the window owner pid (`xdotool getwindowpid`) to be reported and to equal the launched process, focuses it, clicks its centre with
`xdotool`, and checks that the program quit itself and returned to Jac.

For the live keyed lifecycle fixture and the WM close regression:

```sh
xvfb-run -a python3 verify_live_lifecycle.py --xkb-lib-dir /absolute/path/to/xkb-build
DISPLAY=:1 python3 verify_live_lifecycle.py --wm-close --xkb-lib-dir /absolute/path/to/xkb-build
DISPLAY=:1 python3 verify_window.py --close-only --xkb-lib-dir /absolute/path/to/xkb-build
```

The live lifecycle verifier stages a private desktop crate and enables
`view-outcomes`. It locates the pinned Rune Git checkout in Cargo's cache
or accepts `--rune-source /path/to/rune`. It applies
[rune-view-outcomes.patch](rune-view-outcomes.patch) in a separate clone
under the user cache. Both Rune and rune-kit come from that clone. Other
programs can still use the base desktop crate without the hook. Build
revisioned windows through this verifier so the hook is available.

Run the engine tests directly with the same XKB environment and a local
checkout containing the pinned revision.

```sh
python3 prepare_view_engine.py /path/to/rune /path/to/writable/cache
```

On Linux x86-64 with neojac 0.6.7, the second compilation of Rust
dependencies can fail with E5190 for the static psm and blake3 libraries.
The staging script selects pure Rust for the host build's blake3 dependency.
For target libraries use the search paths from the preceding engine test.
Use the same Cargo target directory for that test and the command below.
This example assumes one build of each dependency in a fresh target and
paths without spaces.

```bash
export CARGO_TARGET_DIR=/path/to/writable/cache/target
python3 prepare_view_engine.py /path/to/rune /path/to/writable/cache
psm_dirs=("$CARGO_TARGET_DIR"/debug/build/psm-*/out)
blake_dirs=("$CARGO_TARGET_DIR"/debug/build/blake3-*/out)
export RUSTFLAGS="-Lnative=${psm_dirs[0]} -Lnative=${blake_dirs[0]}"
xvfb-run -a python3 verify_live_lifecycle.py --headless --rune-source /path/to/rune
```

Each root evaluation gets a pass ID. Rune carries it through measurement,
records scene applications and delivers outcomes after the frame step
returns. Zoom retries can discard a measurement. Mount feedback can replace
an applied tree within the step. Only the last applied root pass acknowledges
its Jac attempt, and taking the callback out of its slot prevents replay.
A changed revision can request a logical frame during a hidden wake.
Standalone measurements have no frame observer. An unwinding frame drops
the observers. The adapter has no rollback for an already applied scene.

The verifier waits for initial attachment and effects before sending any
pointer input and checks each replacement's trace before the next click.
Screenshots independently check visible Rune output.
One click queues revision 99 and then revision 1 in the same callback. The
verifier requires revision 99's instrumented Jac handler to drop exactly once
on replacement, with no installation or lifecycle activity for its new mount.
The `--wm-close` variant requires an EWMH window manager and disables the
fixture's timed quit. It verifies both remounted rows are visible and clickable
at revision 3, then sends `_NET_CLOSE_WINDOW` without publishing an empty
revision. After Rune's loop returns, the fixture retires the remaining Jac
mounts; the exact trace requires one detach and cleanup per mount and a clean
exit. Use `--binary` to run both variants against the same build.
The close-only check requires an EWMH window manager and covers both late and
already-queued foreign requests.

### The module patch table

neojac builds a Rust module under a generated root crate, and cargo reads
`[patch]` only at a workspace root, so the table in `desktop/Cargo.toml` is
ignored ([#174](https://github.com/jaseci-labs/neojac/issues/174)). `verify.py`
therefore writes the same eight entries from that manifest into an isolated
`artifacts/cargo-home/config.toml` and points `CARGO_HOME` at it. The Cargo
registry and git caches are symlinked in, so the workaround stays per-project.
Remove it only after re-verifying on a compiler that includes the #174 fix
(PR #178, post-0.6.1); that has not been done.

To open the Rust window:

```sh
neojac cargo run --locked --manifest-path desktop/Cargo.toml -- --window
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
