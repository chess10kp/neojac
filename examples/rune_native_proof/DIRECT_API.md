# Direct Rune API checks from Jac

These fixtures exercise the pinned Rune profile through neojac 0.6.7 on
Linux x86-64. Each verifier stages a private Rust host and builds the Jac
fixture in release mode. The [coverage report](API_GAPS.md) counts each
public method once, even when several fixtures call it.

Run from this directory using the [native build environment](README.md).
Set `RUNE_SOURCE` to the checkout at commit
`41cfc073ca5845f1d689a41535d796f37a8f7eba` and `RUSTDOC` to the
directory containing `rune.json` and `rune_kit.json` for the patched
profile. The commands below use the Linux systemd user service to serialize
builds with a 4608 MiB limit. Monitor available memory on the 8 GiB VM.
Add `--binary-out PATH` to a verifier to retain the executable for replay.

The audit reads the straight-line Jac entry block, follows only the declared
factory and fluent return types, and rejects conditional execution. It omits
Rust-side construction and rendering, option tests and free functions
from its direct method count. The root-function fixture audits native Rust
re-exports separately. Only the release verifier checks the actual
bindings and runtime assertions.

## Editor previews

```sh
python3 -m unittest test_editor_cases
./bounded_build.sh python3 verify_models.py --family editor \
  --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/editor-run.json
```

[Editor release evidence](editor-evidence.json) covers 58 methods in
11 finite layouts. [Jac](editor_matrix.jac) builds `TextInput`, `TextArea`
and `TextField` previews using [owned drafts](editor_adapter.rs). These
checks cover secure, read-only and multilingual text, focus styling and
multiline sizing. They do not drive keystrokes, clipboard operations or
IME composition through a live editor.

## Stateful Kit models

```sh
python3 -m unittest test_model_cases
python3 model_cases.py "$RUSTDOC"
./bounded_build.sh python3 verify_models.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/models-run.json
```

The [model release](model-evidence.json) covers 101 direct calls, two layouts
and 57 state assertions for tree expansion, range selection, filtering,
styled rows, column widths, sorting, file diffs, combobox closure and
shortcut recording. The [adapter](model_adapter.rs) provides a concrete
`TreeModel<i64>`, a predicate, borrowed row rendering and initial input states.
It keeps borrowed tree rows inside the call that turns them into a Rune element.
The `DiffState` candidate fails in neojac 0.6.7 with E5190 on a `u128`
binding. The same diagnostic occurs when the only direct `DiffState` call is
`mode()` on a value returned by a Rust factory. The release fixture exercises
the standalone `FileDiff` API.

## Direct runtime

```sh
python3 -m unittest test_runtime_cases
./bounded_build.sh python3 verify_models.py --family runtime \
  --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/runtime-direct-run.json
```

[The headless counter](runtime_adapter.rs) owns a `Runtime<i64>` and supplies
its view and key events. [Jac](runtime_matrix.jac) calls the runtime methods
directly. It configures display preferences, commits a frame, queries the
presented tree, picks interactive targets and sends input. The press count
must increase once after pointer down and up, then stay unchanged through
the other button, scroll, cancelled touch and key events. A second view observes
chrome insets, decoration mode, accent and contrast. The fixture checks the
resized viewport and input scale, then verifies delivery of wheel, magnify,
rotate, file drop and plain and rich paste input. The adapter's constructors,
input factories and count reader are excluded from direct coverage. These
checks run through Rune's headless input queue. Platform event translation,
system clipboard transfer and compositor behavior require separate checks.

[Runtime release evidence](runtime-evidence.json) covers 138 direct
`Runtime<i64>` methods, all four `Pick` methods and 93 assertions. The
inspection scenario checks accessibility JSON and tree labels, element and
motion geometry, emoji family normalization and reset, and delivery of an
accessibility click during a hidden wake. It drains a haptic and a path
request and answers both a single-file and a multi-file dialog through Rune's
headless queue.

The inspection host also checks the configured language list and the
reported Popover rectangle. Standalone binding probes show E5138 on
`set_languages` when the nested iterator item type is left implicit and on
the borrowed `MaterialDraw` slice returned by `system_materials`. Those
two calls run in Rust and are excluded from the direct count. The fixture
uses `presented_pose` for element geometry because neojac 0.6.7 rejects the
optional tuple with a fixed array returned by `presented` and
`help_tooltip` in the binding probe.

## Element values and motion

```sh
python3 -m unittest test_el_cases
./bounded_build.sh python3 verify_el.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/element-run.json
```

[The element fixture](el_matrix.jac) passes text runs, links, spans, optional
colours, springs, live values and image data to Rune builders. The
[host](el_adapter.rs) owns the keyframe and cycle data and supplies concrete
input types for live bindings and gradient stops. The
[release trace](el-evidence.json) covers 100 direct methods across six
families. It checks 46 finite initial layouts, two default values,
three anchor placements and the order and dimensions of two children using
the presented rectangles. Pixel fidelity,
motion over time and native surface presentation require separate
observation.

Standalone neojac 0.6.7 binding probes reject methods that return
`&mut El` with E5138 and fixed-array arguments with E5190. Native Rust
function-pointer factories also fail E5138. Retained event handlers
in the component runtime use the owned callback adapters.

The owned builders cover the common in-place sizing, layout, text and
paint operations. A Jac component can replace an element with the result
of an owned builder such as `w`, `gap`, `font` or `fill`. It can add
children one at a time with `child`. A standalone `children` signature
probe rejected both `Vec<El>` and a generic wrapper with E1625. A concrete
Rust input type with an explicit `IntoIterator<Item = El>` implementation
passes the release fixture, which calls `El.children` directly from Jac.

The [owned event bridge](KIT_AND_EVENT_GATES.md) delivers key, pointer,
paste, wheel, magnify, rotate and file-drop snapshots to Jac components,
and routes focus changes. Its release checks cover gesture phases, scene
replacement and suppression after retirement and close.
The [editor fixture](editor_matrix.jac) checks text builders, and the
[component release](component-evidence.json) exercises owned editor paste
and IME. The host adapter constructs the concrete Runtime, its Rust view
and its state.

## Application and overlay configuration

```sh
python3 -m unittest test_app_cases
./bounded_build.sh python3 verify_app.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/app-run.json
```

[The application fixture](app_matrix.jac) configures a named window and a
windowless app. It checks the resulting key and initial handle state, then
registers a typed overlay and queues input, display, placement and visibility
requests. The overlay must report unknown availability before launch and
unavailable after Jac drops the app through the [adapter](app_adapter.rs).
The adapter supplies concrete state, configuration values and handles. Its
own calls are excluded from the count. It uses `SettingsState` for the app,
window, and overlay because neojac 0.6.7 interprets the scalar
`App<i64>::init` specialization as the Jac wrapper constructor. That
collides with the shim's `__neojac_at` argument, even when the scalar
app type enters transitively through a child window.

The release trace covers 157 direct calls across ten families and
19 state checks. A headless frame verifies that the application carries font
smoothing, material settings and the normalized emoji family into its runtime.
The concrete argument and menu collections support direct `App.args` and
`AppHandle.set_menu` calls. The menu request returns the pinned Linux
profile's `Unsupported` result. Before the event loop starts the fixture
checks dormant handles, invalid URL scheme rejection, overlay coordinate and
input requests, and handle retirement.
[Release evidence](app-evidence.json)

## Secondary window from a running Jac app

The primary window's Jac press handler opens a second native window through
`NativeWindow.open()`. Seven X11 clicks verify independent retained handlers.
Closing and reopening the second window resets its counter. Closing the
primary leaves the second window responsive, and closing the last window
returns from Rune's event loop. The app requests two smaller client sizes and
Rune applies its 420×400 default minimum to both. The test reuses the second
window's key after close. [Fixture](secondary_window.jac) · [Release evidence](secondary-window-evidence.json)

```sh
python3 -m unittest test_secondary_window
./bounded_build.sh xvfb-run -a -s '-screen 0 1024x768x24' \
  python3 verify_secondary_window.py --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC"
```

## View context and input transaction

```sh
python3 -m unittest test_tx_cases test_direct_evidence
./bounded_build.sh python3 verify_app.py --family tx \
  --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/tx-run.json
```

[The adapter](tx_adapter.rs) captures an owned `Cx<i64>` with `retype`
during a headless frame. [Jac](tx_matrix.jac) checks accessibility and
display preferences, changes local motion settings, and builds a help style.
A separate default `Tx` receives focus, clipboard, window, scroll and
animation requests. The fixture checks that a focus request leaves the
current event snapshot unchanged. It discards the transaction without
dispatching it, so no clipboard or window changes leave the process.

[Release evidence](tx-evidence.json) covers 42 assertions and 170 direct
methods, including 102 on `Tx`, 37 on `Cx`, 20 on `HelpLook`, ten on
`ClipboardContent` and one on `Titlebar`. The two frame hook methods
`view_pass_id` and `commit_while_hidden` come from the pinned engine patch.

## Top-level Rune and Kit functions

```sh
./bounded_build.sh python3 verify_functions.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC"
```

The [fixture](functions_matrix.jac) calls 15 Rune and three Kit functions
via [Rust re-exports](functions_adapter.rs). Its headless release checks
seven layouts and seven state assertions covering display capabilities,
commit generation, natural ordering and the Linux thread CPU clock. It
also repeats the previously counted `El.child` method. The callable
inventory maps explicit Rust definition paths back to the public API.
For `el` and `text`, the explicit paths bypass the module/function
collision in [neojac #272](https://github.com/jaseci-labs/neojac/issues/272).
[Release evidence](functions-evidence.json)
