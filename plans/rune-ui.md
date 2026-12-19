# Rune UI: native Jac implementation

## What are we doing?

Build a native Rune backend for existing Jac components, with broad access to
Rune's Rust API and its existing control library, rune-kit.

## Why?

Jac compiles Rust, but its UI plugins target JavaScript. A Jac button should draw
through Rune directly, preserving state and effects without a browser.

## What will it look like?

```text
Jac JSX + state + direct Rust calls
             ↓
Native component runtime + typed Rune adapter
             ↓
Rune elements → layout, text, animation and GPU
```

OpenTUI informs component identity and teardown; Rune reconciles its own elements.
New dependencies: pinned Rune/rune-kit crates, their patches, and baseline-built XKB.

## What do I need to decide?

Nothing further for the plan. Jac syntax, Rune-native primitives and broad API
access are settled. The design selects the remaining interfaces. Compiler/runtime
changes and a Rune commit hook are required implementation work.

## How do we know it works?

- **Known:** real Rune layout, input, offscreen drawing, a Jac-built tree, a
  retained handler, a captured Jac callback and an interactive Jac window
  (screenshot, real click, self-quit) pass on a VM (0.6.1); the remaining gates
  and binding contract are recorded below.
- **Verified on Linux:** the factory counter runs on a persistent Rune host
  and responds to X11 input. Automatic asyncio scheduling on Linux
  resumed timers, a worker thread result and two TCP readers. The headless
  editor has a dedicated gate. See the checkpoints below.
- **Open:** portable async scheduling, complete API and platform parity.

## Technical detail

### Factory component checkpoint (neojac 0.6.7)

The [native component module](../stdjac/native_ui.jac) supports keyed and
positional frames, named hooks, scalar state, refs, synchronous effects,
batched dirty work and idempotent close. The C adapter exercises reorder,
failure, discard, replacement and the feedback limit. The Rune release
fixture delivers four pointer presses across five committed views in a
single headless engine. Its X11 mode polls Jac dirty work, queues updates,
and exits after the fourth click. The Rust editor store preserves UTF-8
selection and handles paste and IME events. The [release evidence](../examples/rune_native_proof/component-evidence.json)
records the effect history and 340 direct methods across 27 public types.
The [task gate](../examples/rune_native_proof/task-evidence.json) tests
native asyncio cancellation and guarded publication in debug and release.
The [Kit release gate](../examples/rune_native_proof/kit-evidence.json)
adds 217 distinct methods with 36 layouts and 43 state checks. The
[variant gate](../examples/rune_native_proof/variant-evidence.json) adds
61 methods and tests 77 typed enum variants. See the [combined API
report](../examples/rune_native_proof/API_GAPS.md) for per-family gaps. The
[collection hooks](../stdjac/native_collections.jac) use copied scalar lists
and maps. The [Linux reactor](../examples/rune_native_proof/REACTOR.md)
passed standalone readiness and cancellation tests. A [native X11 run](../examples/rune_native_proof/native-suite-evidence.json)
also exercised the timer and descriptor wake path with three installed
views. The [Jac window test](../examples/rune_native_proof/async-window-evidence.json)
committed 0, 1 and 2 after an explicit timer and TCP read. Both runs
recorded one poll during the socket wait. Later Linux testing covers automatic interest
discovery for the selector loop described below.

### Linux runtime and API checkpoint

The [interactive package](../examples/rune_live/README.md) stages the
component modules with a single native library. The [live release](../examples/rune_native_proof/live-evidence.json)
passed four clicks with `run_component`. The same binary ran an
`async_effect` through `run_async_component`, committed 0, 1 and 2, and
cancelled the remaining timer on shutdown. `run_scheduled_component`
accepts an explicit scheduler instead of the Linux asyncio loop.
[Record hooks](../stdjac/native_records.jac)
store immutable encoded values, check schemas and guard updates after
close. [Typed event handlers](../examples/rune_native_proof/KIT_AND_EVENT_GATES.md)
provide owned wheel, magnify, rotate and file-drop snapshots to Jac
components. The headless release checks payloads, gesture phases, scene
replacement and retirement. [Scoped contexts](../examples/rune_native_proof/context-evidence.json)
exercise environment changes and input requests. [Window configuration](../examples/rune_native_proof/window-config-evidence.json)
covers 41 assertions. Its [live X11 follow-up](../examples/rune_native_proof/window-config-live-evidence.json)
checks actual window position and size, resize hints, painted content,
pointer dispatch, and callbacks through window-manager close. The
[secondary-window release](../examples/rune_native_proof/secondary-window-evidence.json)
opens a second window from a Jac input handler, reopens its key with fresh
state, and keeps it interactive after the primary closes. Final window
closure releases the display and returns from the loop. The
[close-guard release](../examples/rune_native_proof/window-lifecycle-evidence.json)
checks both immediate acceptance and deferral until a confirmation click.
The deferred window keeps the same X11 client through confirmation.
The [scheduler](../examples/rune_native_proof/SCHEDULER.md)
supports explicit waits and cancellation. The [automatic X11 test](../examples/rune_native_proof/asyncio-window-evidence.json)
also exercised standard asyncio operations in both reader arrival orders.
Each run recorded three idle polls. This path depends on Linux epoll.

The [import run](../examples/rune_native_proof/imports-evidence.json) loaded
354 generated names in a single debug program. [Chord](../examples/rune_native_proof/IMPORTS.md)
has an isolated compiler failure and an owned shortcut adapter. Import and
adapter checks do not contribute to direct method counts.

The [direct-call report](../examples/rune_native_proof/API_GAPS.md) combines
Linux release evidence across the component runtime, transactions, editor,
stateful Kit models, overlays and workspace controls. It tracks remaining
coverage by API family. The [fixture notes](../examples/rune_native_proof/DIRECT_API.md)
record binding limits that affect the scope of the release checks.

The [headless benchmark](../examples/rune_native_proof/NATIVE_VALIDATION.md)
measures click dispatch, view construction, installation and allocation
requests for a counter and a list of 250 keyed labels. In a separate
[X11 run](../examples/rune_native_proof/live-close-evidence.json), window
discovery took 505 ms from launch. Six XTest clicks produced verified new
caption pixels after 1.49–2.06 ms each on Xvfb. Those readings include
polling overhead. Physical display latency and portability remain open.

### Rune logical frame checkpoint (neojac 0.6.7)

The [pinned engine patch](../examples/rune_native_proof/rune-view-outcomes.patch)
carries pass IDs from root measurement to scene application. A frame step
reports discarded, intermediate applied and final committed evaluations.
The desktop adapter acknowledges a pending Jac attempt only on the final
outcome. Four Rust tests cover zoom retry, mount feedback, replacement,
replay and hidden wakes including initial installation. The same release
binary with `wait flow` passed Xvfb clicks and pixel checks for explicit
unmount and XFWM close. Both traces matched the headless C adapter.
[Evidence](../examples/rune_native_proof/frame-evidence.json) includes
the binary hash and trace for each path.

Review identified deferred hidden commits and shared staging directories.
The adapter now requests hidden frames for pending revisions and the verifier
builds in a fresh directory. The scope is the scripted lifecycle fixture.
The engine does not undo a scene after an observer failure. Native component
lowering, the general runtime and the wider acceptance matrix remain open.

### Implementation continuation (neojac 0.6.7)

The proof source and existing lifecycle experiment are now recovered under
`examples/rune_native_proof/`. The shared Jac lifecycle rejects duplicate keys
and invalid candidate revisions transactionally, with a regression for preserving
pending state and recovering with a valid update. Fresh headless runs cover both
explicit unmount and close with mounted rows; the JSX preprocessor's four tests
also pass. These are fixture-level lifecycle checks, not compiler-native component
acceptance. See that example's README for provenance and exact commands.

On 0.6.7 (`722123bd7adc`), the standalone binding probe still rejects native
`JsxElement` (E2018) and the proposed `native` descriptor form (E5158), while
HTML and browser JSX controls pass. The native compiler gate remains open.

### Execution plan (neojac 0.6.6)

**Verified:** The #90 direct X11 window builds on 0.6.6 with manifest-only
patches. The verifier clicked the Jac-built counter and rune-kit switch,
checked that both changed the rendered window, and observed
`window_state count=1 switch=True` at orderly exit. The same run observed
worker progress during `wait flow` and an owner-thread completion drain with
balanced turn entry/exit. After renaming the local Rust module to `desktop`,
the Xvfb verifier confirmed an exact completion-triggered color change before
sending input. Thread tokens confirmed that the owner handled the request.
Separate runs covered late delivery and a request confirmed queued at orderly
loop exit. Explicit handler retirement rejected both (`-2`), with zero callbacks
and one context release per run. Window-manager close remains unverified.

**Compiler blocker:** `examples/rune_jsx_binding_probe_066/verify.py` confirms
that 0.6.6 rejects `JsxElement` in native code and `form = "native"` in a UI
descriptor. The HTML `Markup` and browser React JSX controls still pass.
Native component lowering requires compiler work tracked by epic #89.

1. **Refresh the existing direct proof.** Run the #90 tree, retained callback,
   and X11 window checks on 0.6.6; the minimal pinned `El` import already builds
   and runs with isolated Cargo patch overrides. Then run the manifest-only
   case separately to retest [#174](https://github.com/jaseci-labs/neojac/issues/174).
   Keep the isolated config for subsequent tests if the manifest-only case
   still fails. Use `/data/tmp/opencode` for the large build cache.
2. **Make the direct window the reference.** Extend the existing `window.jac`
   proof with a Jac-built counter and rune-kit switch. Accept when one
   executable opens the window without the probe `.so`, real clicks update
   captured state and the visible tree, and orderly close balances releases.
3. **Prove async progress in parallel with the direct window work.** Use the
   supported `wait flow` path from #91. With the window idle, assert that a
   worker makes progress before completion, completion updates the UI without
   input, and closing with work pending prevents a late callback. Keep the
   plain blocking-call probe as a control; it still reports `runtime_lock_gap`
   on 0.6.6.
4. **Prove native JSX with one existing Jac component.** Render the counter
   through the opt-in Rune binding and compare it with the direct reference.
   Verify keyed state across reorder/removal, refs and effects after commit,
   no effects from discarded work, and exactly-once cleanup on replacement
   and close. Check invalid binding diagnostics and rerun HTML/JS regressions.
   If the released compiler cannot express the binding, capture a minimal
   upstream reproduction and keep this gate open.
5. **Widen coverage after the component passes.** Map additional Rune/rune-kit
   families to tested bindings, then verify reproducible debug/release builds
   and run the platform acceptance matrix.

### Implementation checkpoint (neojac 0.6.1)

0.6.1 (`1cf52dd988a8`, Linux x86_64) carries the shim fixes from PR #151
and clears the typed-import wall. The same pinned Rune reproduction now emits
no `E0603` and no `E0607` (0 of each, down from 551 and 11 on 0.6.0), then
builds, links and runs, printing `<rune::El>`. Final linking supplies the
neojac-built static XKB library plus the `memfd_create` shim through a
`#[link(name = "xkbcommon", kind = "static")]` attribute and the fixture's
build script. #145 is closed; #146's symptom is gone, and verification is
recorded on the issue.

The #90 fixture re-verifies end to end on 0.6.1: the Rust reference and the Jac
executable print identical layout and callback lines, ownership balances at 8
registrations and 8 releases, `tree.jac` measures `center=(60, 48.25)` like the
reference, and `retained.jac` reaches a retained Jac closure on a real pointer
press (`first=42 second=43`, `calls=2`). `window.jac` now opens a real 420x400
window on Rune's own event loop; the verifier screenshots the window, focuses
it, clicks its centre with `xdotool`, and the retained Jac closure records
`jac_press=1`. A `poll` deadline calls `Tx::quit`, and `rune::orderly_exit()`
makes `rune::run` return so the program prints `window_closed hits=1` and exits
0. The separate engine fixture also passes on 0.6.1: five unit tests, the
headless Rune layout/retained-click binary, and both Jac cases. The fixture now
uses unmodified Rune; the widened-modules patch and the
`/data/sources/rune-work` copy are retired.

The module `[patch.crates-io]` table is still not carried into the generated
root; the run needs the same table in an isolated `CARGO_HOME/config.toml`,
which `verify.py` now writes from `native/Cargo.toml`. That gap is filed as
[#174](https://github.com/jaseci-labs/neojac/issues/174), with a Rune-free
minimal reproduction. The worker probe still reports `runtime_lock_gap` for a
plain call; #91 documents that as the contract, with `wait flow` the supported
form. The engine fixture's live X11 smoke was not rerun; the #90 fixture's
interactive window is the window evidence.

### Previous checkpoint (neojac 0.6.0)

The 0.5.8 evidence was rerun on 0.6.0 (`61f32453fa79`, Linux x86_64). The engine
unit tests, the headless Rune layout/retained-click binary, and the Jac callback
probe all pass unchanged; the live X11 smoke was not rerun. The six standalone
interop probes report supported, so reexports and transitive value types remain
fixed. No design blocker moved: the pinned typed-import reproduction still emits
the same 551 `E0603` and 11 `E0607` shim errors, the manifest-only run still
fails with `E5190`/`no matching package named sctk-adwaita` because the generated
workspace omits `[patch.crates-io]`, and the worker probe still reports
`runtime_lock_gap`. Issues #145, #146 and the patch-propagation gap therefore
remain open on 0.6.0.

### Previous checkpoint (neojac 0.5.8)

The retained callback fixture now verifies dispatch after registration returns,
captured Jac state mutation, and cancellation of queued input on close. The
Linux X11 verifier drives two real window clicks: the first invokes the held
Jac closure and retires it during a normal window turn; the second invokes its
replacement. Orderly close releases the replacement exactly once.

The actual pinned Rune typed-import reproduction still hits #145 and #146 on
0.5.8, and the generated workspace still omits the manifest's Cargo patches.
The worker-progress probe still reports `runtime_lock_gap`. These leave typed
JSX, single-executable integration, native component lifecycle, and runtime
reentry acceptance open.

### Previous checkpoint (neojac 0.5.7)

The standalone probes were rerun on Linux x86_64, build `0abfada6e8aa`.
All six binding probes passed, including `Into<String>`, retained closures,
public reexports and dependency-defined types. The ordinary blocking Rust call
still reports `runtime_lock_gap`. Treat the 0.5.3 findings below as historical;
use the newer compiler for the next real-engine binding run.

The separate `feat/90-rune-native-proof-0.5.4` worktree records a real Rune
debug executable with a compiler-generated shared library and a bounded callback
ownership proof on 0.5.7. The typed retained-handler build still failed on private
module paths and unsized `Path` shims. The pinned release artifact, real Linux
window, and native JSX acceptance gates remain open.

Follow the critical path in this order: obtain the paired compiler checkout;
reproduce and fix generated-workspace patch propagation, public path selection,
and unsized shim generation; rerun the typed tree and ownership proof; then
pair the native descriptor/lowering with the Rune logical-commit patch and
component runtime. Inventory work can run independently. Async embedding,
gallery, portability and performance follow the first passing counter and
lifecycle suite.

<details id="section-1" markdown="1">
<summary>1. Required outcome</summary>

Let an application author write existing Jac component syntax—JSX, typed props,
`has` state, derived values, refs, hooks and entry/exit effects—and render it with
AnomalyCo Rune. Use Rune-native elements and controls. Expose as much of Rune's
public Rust API as possible, alongside JSX; a small widget whitelist is not the
product. Take the renderer-adapter and lifecycle lessons from OpenTUI's React
reconciler without introducing React or JavaScript as a prerequisite for a native
Jac application.

These requirements were selected in the design discussion. Exact tag names,
manifest extensions and native runtime interfaces below are selected proposals,
not features supported by the current compiler.

The deliverable of this document is an implementation plan. Its gates describe
future integration work; their presence does not mean they have passed.

</details>

<details id="section-2" markdown="1">
<summary>2. Research baseline and evidence</summary>

| Input | Revision inspected | What it establishes |
|---|---|---|
| This checkout | `f7d614fbbe22b55d1342b9692690cc215fe3189d` | Existing UI abstractions, stdjac, native interop and package rules |
| neojac PR #77 | `ca35b763a3d36476cddb751c555d742995edfa9f` | Compiler-directed JSX forms, DOM renderer, native HTML Markup; merged as `ec3bc3f36c2d3b574b766d51164f9b75cdbab97b` |
| Rune | `41cfc073ca5845f1d689a41535d796f37a8f7eba` | Public Rust element, application, callback, context and rune-kit APIs |
| OpenTUI | `a80b20d90df2d696846338f4f66998658eb50ff5` | React reconciler host configuration, root lifecycle, catalogue and tests |
| Installed neojac | `0.5.3`, build `4da9bcccf875`, Linux x86_64 | Baseline for the interop probes, not the compiler paired with PR #77 |

PR #77 and Rune moved during the conversation. This plan uses the revisions above,
not the earlier snapshots. Pin dependencies and refresh the API inventory
deliberately when those revisions change.

### Verified locally

The original builder probe imported a normal Rust function returning an opaque
Rust value, chained a consuming `.child(...)`, and called `.count()`. It built and
printed `1`.

Further standalone probes on the installed compiler established:

| Rust signature pattern | Observed result |
|---|---|
| Opaque value, consuming builder, `&self` method, `&str` parameter/result | Built and ran: `1 Rune-like builder` |
| Builder parameter `impl Into<String>` | Jac method lookup failed with E1030; not exposed in this probe |
| Builder parameter `impl Fn() -> i64 + 'static` | Jac method lookup failed with E1030; not exposed in this probe |
| Retained named C-ABI callback plus held Jac context containing a captured lambda | Built and ran: `42`, after registration had returned |

Reproduce these categories with
`python3 plans/rune-ui-probes.py`. The script creates temporary projects, records
the compiler version and distinguishes supported paths from current binding
gaps. A fixed compiler may expose a previously missing method; that is reported
as an improvement, not treated as a regression.

Follow-up probes found three additional boundaries:

| Probe | Observed result | Design consequence |
|---|---|---|
| Rust crate reexports another crate's function with `pub use` | Import failed with E1145 | Implement public reexport resolution in the native binding reader; a facade of reexports alone is insufficient today |
| Public factory returns a type defined in its Rust dependency | Generated shims failed with Rust E0433 / Jac E5190 because `dep::Color` was not linked into the shim crate | Propagate defining-crate dependencies into generated native shims, preserving canonical type identity |
| Ready Jac worker sleeps 20 ms while the main thread blocks in Rust for 250 ms | Worker value was `0` during the Rust call, `1` after joining | The foreign call did not allow worker progress; explicitly release/reenter the Jac runtime around the Rune application loop |

The worker was synchronized with a `threading.Event` before the Rust call. The
test checks actual progress, not whether the thread object was started. Rune's
root module contains 420 `pub use` declarations at the pinned revision, so
reexport support is required for broad API access, not an optional facade detail.

The standalone tests above are signature-level probes. The subsequent VM test
compiled the actual pinned Rune and rune-kit crates with neojac, laid out their
elements, dispatched a retained click handler, and called a captured Jac closure
that returned `42`. The source is retained in
[the real engine fixture](rune-ui-engine-probe/README.md).

That test uses a research shared library and the supported C ABI to enter Rune.
It does not prove broad direct Rust imports, static one-executable Jac/Rust
linking, or the proposed native JSX backend. It also does not prove cross-thread
callback entry, async progress or automatic callback destruction. Those are
separate implementation gates, not consequences of a successful synchronous
callback.

The VM has 4 vCPUs and 8 GiB RAM. Research ran in an isolated directory on the
existing `jackal-extra-1` instabox, with two Cargo jobs; unrelated work was not
stopped. The binary's inspected GLIBC version requirements stop at 2.17. This
is a symbol-version check, not a claim of testing every older Linux deployment.

The offscreen graphics test also passed after installing the VM's Vulkan loader
and Mesa software driver. The real Rune executable produced the image below
through its `--snap` path. This is a one-frame rendering proof, not a performance
benchmark or proof of a native Jac JSX backend.

![Real Rune and rune-kit rendered offscreen in the research VM](rune-ui-engine-probe/offscreen.png)

Reproduction inputs: [engine fixture](rune-ui-engine-probe/README.md),
[signature probes](rune-ui-probes.py), and
[recorded research results](rune-ui-research-results.json).

### Linux build findings resolved on the VM

1. The ordinary link could not find `-lxkbcommon` in neojac's sysroot.
2. Adding Debian's library search path found it, but linking correctly rejected
   its newer `GLIBC_2.33` and `GLIBC_2.38` requirements.
3. Building libxkbcommon 1.7.0 from source with Meson/Bison/Ninja and `neojac cc`
   supplied a baseline-compatible static library. No undefined-symbol checking
   was disabled.
4. Linking the real Rune application entry additionally exposed `memfd_create`,
   whose libc entry point postdates glibc 2.17. A small Linux C shim, built with
   neojac through Cargo's `cc` integration, invokes the syscall directly.
5. The resulting real Rune/rune-kit layout and retained-input test passed, and
   its callback into the captured Jac closure printed `Rune callback reached Jac: 42`.

Package that static XKB dependency and compatibility shim once with the native
adapter. Do not make users discover linker flags or substitute newer system
libraries on each machine. The fixture records the working build procedure.
The XKB source is version 1.7.0, SHA-256
`65782f0a10a4b455af9c6baab7040e2f537520caa2ec2092805cdfd36863b247`.

### Evidence that changes the design

- Neojac imports ordinary Rust public items using compiler-generated shims;
  `extern "C"` is an additional option, not the only integration mechanism.
  See [Rust modules](../docs/interop/rust-modules.md).
- Current UI plugins describe JavaScript code generation. A native space has no
  UI binding today. Under PR #77, native JSX means HTML `Markup`. A TOML-only
  Rune plugin therefore cannot deliver the required native component semantics.
- Rune already has a component kit: buttons, switches, inputs, cards, tables,
  overlays and more. Reuse `rune-kit`; do not invent a replacement widget system.
- Rune's `AppSpec<S>` takes `init: fn() -> S` and
  `view: fn(&S, &mut Cx<S>) -> El`. Its `El` builders carry layout, paint,
  children, keys and handlers. Handlers mutate application state between frames;
  Rune rebuilds the view and reconciles keyed elements.
- Rune event registration retains `'static` closures. Editing APIs additionally
  include higher-ranked callbacks such as
  `for<'a> Fn(&'a mut S) -> &'a mut TextEdit`. They cannot be assumed to cross
  through neojac's documented immediate-closure support.
- Rune requests Rust 1.99.1; this neojac embeds 1.99.0. The tested minimal-feature
  Rune/rune-kit profile compiled and ran with 1.99.0. This resolves the baseline
  toolchain question; other feature/target combinations still need their own
  tests. Rune requires root-workspace dependency patches, because dependency
  crates do not propagate Cargo patches.

</details>

<details id="section-3" markdown="1">
<summary>3. Inputs to the resulting application</summary>

| Input | Owner | Contract |
|---|---|---|
| Jac components, props, state and effects | App/library author | Existing Jac language semantics |
| Native Rune functions, types, enums and builders | Rune, reached through Rust interop | Upstream types and ownership remain visible |
| Rune core primitives and rune-kit controls in JSX | Generated or thin Jac exports | Typed callable tags, not browser HTML |
| `archwire.jac` | App author | Native execution space, entry point and explicit imports |
| `jac.toml` and `jac.lock` | App/build | UI binding, dependencies, Cargo workspace, features and pins |
| Window/application settings | App author | Rune window lifecycle, not a URL loaded into a webview |
| Fonts, images, icons, themes, motion and shader resources | App/packages | Rune resource APIs, packaged with the app as appropriate |
| User events | Rune | Typed event payloads, component identity and handler lifetime |
| Timers, async results and model/server responses | App services | UI-thread dispatch and explicit wakeup |
| Headless scenes, scripts and virtual time | Tests/tooling | Same view and event path as a windowed application |

Rune web support does not automatically make neojac's WASI host a compatible
Rune web target. Platform support must be established independently.

</details>

<details id="section-4" markdown="1">
<summary>4. Architecture decision</summary>

Use native Jac plus native Rust in one process and executable:

```text
Jac component source                  Ordinary Rune Rust API calls
          |                                      |
native component lowering               existing Rust bindings/shims
          |                                      |
Jac component root: identity, state, hooks, effects, events
          |                                      |
          +------ typed native adapter ---------+
                            |
             Rune El / rune-kit build(&Kit)
                            |
            Rune Runtime / App / keyed reconciliation
                            |
           layout, text, animation, accessibility, GPU
```

The adapter owns application lifecycle and the signatures that cannot cross
directly. It does not own an alternative layout engine, copy Rune's text system,
or expose Rune only through a stringly typed property map.

### What to borrow from OpenTUI

| OpenTUI mechanism | Apply to Jac/Rune |
|---|---|
| A renderer root with render/unmount and coordinated engine destruction | A native component root with idempotent teardown and explicit Rune ownership |
| Host operations separated from React component logic | Separate Jac state/lifecycle from Rune element construction and windowing |
| Native renderables remain accessible through refs | Expose typed Rune values and stable node/context handles where valid |
| Catalogue plus extension registration | Extensible typed component exports derived from Rune APIs; user components are ordinary Jac functions |
| Prop updates remove obsolete values/listeners | Fresh element descriptions and transactional handler replacement |
| Keyed component preservation and cleanup tests | Preserve local Jac state by type/key/parent and exercise reorder/remount/unmount |
| Commit triggers native rendering | Batch component changes and wake Rune once per committed update |

OpenTUI calls `ReactReconciler(hostConfig)` with mutation operations over retained
OpenTUI renderables. We cannot link that JavaScript package into LLVM-generated
Jac and call the job done. Rune also is not an OpenTUI-style mutable node tree:
it accepts new `El` descriptions and performs its own keyed reconciliation.

Implement the missing **Jac component** identity/state/effect machinery, then
materialize a Rune tree. Leave Rune's host-tree reconciliation in Rune. Start
with synchronous, batched component commits. React Fiber, concurrent rendering,
Suspense and React DevTools are not implied by inspiration from OpenTUI.

</details>

<details id="section-5" markdown="1">
<summary>5. Public API and broad Rune access</summary>

### 5.1 Two complementary surfaces

1. **Direct Rust access:** preserve Rune public items and native ownership,
   including builder chaining, enums, tokens, text editing, context/transactions,
   resources, platform services, custom drawing and extension points.
2. **Jac component access:** expose typed Rune-native functions as JSX tags,
   with normal Jac composition and lifecycle. Prefer upstream names and meaning.

The Rune core `row`, `col`, `el`, `text` functions and rune-kit builders are the
source of the primitives. Select capitalized callable exports `Row`, `Col`,
`Element`, `Text`, and upstream rune-kit names such as `Button` and `Switch` for
JSX. Direct Rust names retain their upstream spelling in the Rust API namespace.
These names do not introduce HTML/CSS emulation.

Illustrative target source, not currently compilable:

```jac
def Counter -> JsxElement {
    has count: int = 0;

    return <Col>
        <Text content={str(count)} />
        <Button label="Add" on_press={lambda { count = count + 1; }} />
    </Col>;
}
```

The component exports are not the API ceiling. A component can build an `El`
directly using imported Rust methods and return it through a typed conversion
into the native `JsxElement`. A custom Rune view can embed Jac components through
the same root/context boundary. Both directions must be demonstrated.

Do not pretend an ephemeral Rust `El` is a persistent mounted widget. Host refs
should expose a stable key-based Rune node handle plus documented safe
operations. Direct owned `El` values remain available for building trees.

### 5.2 Access inventory, not a small whitelist

The initial [inventory tool](rune-ui-inventory.py) reads one or more rustdoc JSON
files generated without private items, for the same pinned target and feature
profile:

```sh
python3 plans/rune-ui-inventory.py --revision 41cfc073ca5845f1d689a41535d796f37a8f7eba \
  --target x86_64-unknown-linux-gnu \
  --profile 'rune: no defaults + embedded-fonts; rune-kit: no defaults' \
  /path/to/rune.json /path/to/rune_kit.json
```

The report separates the crate path table from reachable public functions,
inherent methods and trait declarations. It groups local aliases and records
public uses. [API coverage](../examples/rune_native_proof/API_INVENTORY.md)
explains how to apply a matching execution report to the callable inventory.
External types and cross-profile gating still need auditing.

Generate an inventory from the pinned crates' rustdoc/compiler metadata. Include
public reexports, nested modules, associated methods, trait methods where bound,
feature gates and platform gates. Audit `rune` and `rune-kit`, plus the public
types they reexport; record optional companion crates separately.

Each item must have one disposition:

- **Direct:** imported and usable through native Rust interop.
- **Adapted:** a named typed shim preserves its behavior and has a test.
- **Compiler work:** a concrete unsupported signature/ownership pattern, linked
  to a required implementation task and compile test.
- **Platform/feature gated:** unavailable for a documented upstream reason.
- **Unresolved:** not yet proven; cannot be counted as supported.

Report callable coverage by API family as well as symbol count. An enum import
does not prove its associated callbacks work. Exported names that cannot be
called are not coverage. Aim for every eligible item being direct or adapted;
remaining genuine compiler gaps are tracked release work, not silently omitted.

Prefer general interop improvements for common patterns such as
`impl Into<String>` and borrowed-value methods. Use narrow adapters for
application-specific retained handlers or higher-ranked mutation access.
Do not flatten Rune enums, colors, layout values, transactions and resources to
`any` or JSON just to claim broad coverage.

The binding work must also account for foreign `Copy` values (colors, geometry,
environment/style records), associated constants and public paths crossing crate
boundaries. The native interop documentation lists restrictions on foreign
`Copy` types; these are explicit audit/implementation tasks, not evidence that
all Rune values already cross. Preserve copy-versus-move behavior in generated
shims. For retained `&'static str`, icon and font inputs, accept genuinely static
resources or an explicit rooted resource owner; never extend the lifetime of a
temporary Jac string by casting it. Generate the initial AppSpec title as a
static manifest resource; runtime title updates use Rune's owned update API.

A separate VM probe returning `dep::Color` through a normal public factory did
reach shim generation, but the shim could not resolve the defining `dep` crate
(E0433 surfaced as E5190). That identifies a dependency-closure bug, not proof
that `Copy` itself is impossible. Build shim dependencies from Cargo's resolved
graph for every type path mentioned in a signature or generated method, using
the same revision/features/artifact as the owning Rune crate. Application code
must not need to declare every internal Rune crate just to receive a color or
editor value. Preserve package import restrictions for application source;
compiler-generated type references are a distinct dependency concern.

### 5.3 Packaging without breaking plugin boundaries

Use an ordinary library package named `rune_api` for upstream Rust
access and shared typed adapters. A separate build-time `ui` plugin selects it
for component lowering. The app may import the library; it must not import the
plugin, which existing package rules prohibit (E2218).

The plugin and app must use the same library copy and Rune revision. Existing
package rules reject duplicate incompatible copies; native library identity and
linking tests must verify that two wrapper crates do not accidentally produce
incompatible Rune type universes. The reexport probe failed on the current
compiler. Fix that general binding capability before exposing the library's
`pub use rune` and `pub use rune_kit` namespaces; do not replace it with hundreds
of handwritten C exports. Neojac's rules for accessing a crate's dependencies
remain narrower than Cargo's own imports, so expose them deliberately.

No library may depend on a plugin. Stdjac's generic native component runtime may
depend on abstraction contracts, never on Rune implementation modules. Compiler
binding injects the selected adapter into the root.

### 5.4 Typed JSX mapping and extension rules

Generate component signatures from an explicit, checked descriptor of an upstream
factory/builder, using the API inventory as input. Do not turn every public Rust
function into a tag: window services and editor operations remain direct APIs.

| Upstream pattern | JSX/component mapping |
|---|---|
| `col()/row()/el()` | A typed factory whose child elements become `.child(...)` calls in order |
| `text(content)` | `Text(content: str)`; reject conflicting textual children and `content` |
| `builder.label(impl Into<String>)` | `label: str` once the conversion binding or typed adapter exists |
| `builder.size(f32, f32)` | `size: tuple[f32, f32]`; generated code calls the real method with both values |
| Zero-argument modifier such as `.wrap()` | An optional boolean modifier; false omits the call on a fresh builder |
| Enum/resource/style arguments | Preserve the corresponding Rune type instead of a string alias |
| Retained event callback | A typed Jac callable registered through the lifetime-safe callback adapter |
| `Builder.build(&Kit) -> El` | A component factory reads the current Rune `Kit`, applies builder props and calls `.build(&kit)` |
| Borrow-dependent or transaction-dependent operation | A checked scoped API or named adapter; never an untyped prop escape |

The descriptor defines ordering when builder methods interact. Defaults are
upstream defaults unless documented otherwise. Theme/`Kit` is an explicit
root/component context with app overrides; environment changes can invalidate
the rendered view. Do not snapshot the system theme forever at startup.

Support ordinary Jac wrapper components and custom Rust factories without
modifying a central compiler tag list. Resolve their names through normal
imports/wires. For new Rune builder types, allow a library-owned descriptor to
generate the same typed wrapper. This is the counterpart to OpenTUI's `extend()`;
compile-time typing replaces a runtime-only string catalogue.

</details>

<details id="section-6" markdown="1">
<summary>6. Native UI contract and compiler work</summary>

This requires a paired change to the compiler outside this checkout. Do not
invent internal compiler paths; locate the corresponding subsystems there.

### Manifest and host selection

See [Portable JSX bindings for Jac](portable-jsx.md) for the cross-language
compiler contract: JSX produces typed element descriptions, the runtime reconciles
them, and the Rune adapter materializes and commits the Rune tree. Any generated
interop glue comes from typed adapter declarations in a separate build step.
The descriptor below records the earlier Rune-specific proposal.

First-class native JSX lowering is tracked in [neojac #245](https://github.com/jaseci-labs/neojac/issues/245).
Develop the component runtime and renderer with ordinary Jac factory calls and
the proven `desktop` Rust interop while the compiler slice is pending. A separate
JSX preprocessor is optional prototype work, not the product build path.

- Extend the existing `ui` abstraction to permit opt-in binding on `native`.
  Keep native code without a UI binding unchanged.
- Add a generic native lowering capability,
  `[ui.jsx] form = "native"`, with typed adapter entry points. It is distinct
  from JavaScript `calls`/`dom`/`text`; it must not import a JSX npm runtime.
- Add a native adapter descriptor for root creation, invocation, commit,
  context and disposal. Existing `[ui.state]` mappings alone cannot supply native
  component identity and lifetime. Keep UI interface version 1 for the additive
  manifest extension and existing JavaScript plugins; version the new native
  adapter contract separately as `abi_version = 1`. Incompatible future native
  changes increment that ABI version. The compiler validates both contracts.
- App configuration can retain `[spaces.<name>.ui] plugin = "rune"`. A native
  application still uses `space ...: native`; do not add a seventh execution host
  just to identify one renderer.
- In a UI-bound native space, component JSX produces native component elements.
  Explicit `Markup` return contexts retain HTML lowering, including a native
  server handler in the same application. Unbound native JSX retains PR #77's
  default HTML behavior. Explicit `JsxElement` contexts require a UI binding.
  A type alias
  must not turn server HTML into Rune nodes accidentally; distinguish both in
  type checking and diagnostics. Shared unplaced component code is specialized
  by the consumer's UI capability. Require an explicit result type when an
  unplaced JSX factory's intended representation is ambiguous.
- Rune windows take a component root, not a localhost URL. The current
  `WindowHost.run_asked/open` interface is URL/port oriented and is not the native
  Rune entry contract. Add an explicit native UI launch path.

Selected descriptor shape (new schema to implement, not valid on 0.5.3):

```toml
[project]
name = "rune"
kind = "plugin"

[plugin]
fills = "ui"
interface_ver = 1

[ui]
model = "rerender"
hosts = ["native"]

[ui.jsx]
form = "native"
lowercase_tags = false
keys = true

[ui.native]
abi_version = 1
library = "rune_api"
adapter = "rune_api.native.adapter"
```

`library` must name a declared ordinary library; `adapter` resolves to its
checked native adapter factory, whose operations are specified below. Native
state/effect lowering uses the generic component runtime rather than JavaScript
`[ui.state] from` imports. Reject mixed native/JavaScript descriptors and unknown
ABI versions. The app selects `[spaces.ui.ui] plugin = "rune"`; its `ui` space
is `native`, and its entry launches the root component using the native launch
path. No browser route, HTML shell, npm tree or bundler is involved.

### Component lowering

Lower JSX to typed component invocation and native host elements, not HTML strings.
Create a per-component frame for `has` state, refs, hooks and effect records.
State initialization occurs once per mount; reads and writes use that frame.
The compiler resolves named props, callbacks and their native types at compile
time, retaining current missing/unknown/wrong-type diagnostics.

Builder calls that create native values are legitimate view setup. Teach the
checker about native component factories rather than permitting arbitrary
side effects in component bodies or rejecting every Rune builder as E1216.

Expose a checked, render-scoped Rune context/transaction facility for APIs that
need it. Borrowed `Cx`, `Tx`, mutable editor references and event borrows cannot
escape into fields, asynchronous tasks or cached component props. Request a
checked operation or owned snapshot for work that must survive the callback.

### Component semantics that must be specified and tested

| Concern | Required behavior |
|---|---|
| Identity | Parent identity + component type + explicit key, otherwise stable source position; keyed lists preserve state when reordered |
| Replacement | Type/key change unmounts old state and effects before mounting the replacement |
| Keys | Encode component lineage into internal Rune keys; do not collide across sibling/local key namespaces |
| Raw Rune keys | Preserve user-authored subtree keys within an explicit subtree namespace; error on ambiguous duplicates |
| State | Assignment schedules a commit; preserve rejection of undetected in-place state mutation |
| Closures | Delayed event callbacks read the latest shown component state, matching Jac's documented behavior |
| Effects | Run after successful commit; dependency changes run old cleanup before new entry; exit sees its entry's captured values |
| Async effects | Schedule coroutines, never drop them; bind task lifetime to component/root and define cancellation on unmount |
| Refs | Survive rerenders; updating `current` does not itself schedule a render |
| Hooks | Belong to the invoking component and retain typed returned state/operations |
| Failure | Failed render cannot half-commit a host tree, leak callbacks, or execute entry effects for an uncommitted view |
| Teardown | Unmount, window close and engine destruction may overlap; cleanup runs once |

Do not inherit fine-grained DOM restrictions merely because Rune is not React.
Rune naturally takes rebuilt views; use the rerender component model while
preserving Jac's existing state/effect semantics. Do not claim compatibility
with DOM globals or HTML events: the selected primitives and event payloads are
Rune-native.

</details>

<details id="section-7" markdown="1">
<summary>7. Root, rendering and scheduling</summary>

The generic native root owns component frames and current committed callbacks.
Rune owns its application/runtime, keys, layout, visual tracks, text system,
accessibility tree and GPU resources.

For a state-changing input:

1. Rune invokes a Rust handler retaining a root ID, handler ID and generation.
2. The checked callback entry finds the live Jac handler and runs it on the UI
   thread under the Jac runtime's entry protocol.
3. State assignments mark component/root work dirty. Multiple writes in the
   same event are batched; rendering never recursively reenters the handler.
4. At Rune's next view request, render affected component work using stable
   frames and materialize a complete candidate `El` tree. Start with full-root
   materialization for correctness; component state is not recreated.
5. Return the candidate to Rune for its own reconciliation. Activate handler
   generations and lifecycle records only once the commit boundary succeeds.
6. Run eligible exit/entry effects in documented order. Updates they cause are
   queued for a subsequent pass, with runaway-update detection.

Source inspection resolves the commit boundary: Rune's
`RuntimeCore::commit` measures, may remeasure for zoom, layout, focus and caret
feedback, then applies measured trees. `AppSpec::view` returning is not a commit.
`on_mount` fires only for mounts; `on_layout` fires for geometry changes;
`on_frame_drawn` skips unchanged/skipped frames and is not a transaction hook;
`commit_generation()` counts started commits across windows. None is a sound
general effect-commit signal.

Therefore include a small Rune integration patch as a required dependency:
assign each view evaluation a public opaque `ViewPassId`; carry the chosen ID
through `Measured`; provide applied/discarded notifications and a final logical
commit notification after the frame's bounded layout/focus/mount feedback settles.
The adapter publishes one staged component epoch at that final boundary. An
applied intermediate tree can retain its callback tokens without executing
component entry effects for a subsequently discarded final candidate.
Do not run application callbacks while holding a mutable internal node borrow;
deliver the notifications at the owning frame driver boundary. The hooks must
also operate in headless and hidden-window paths. Logical commit is distinct
from GPU presentation: occlusion must not prevent cleanup of removed components.

Maintain this as a small pinned Rune patch until upstream accepts equivalent
public hooks; no external issue or message has been sent. This is selected
implementation work, not an unresolved choice or a private-layout workaround.

New candidate trees naturally reset removed properties to upstream defaults.
Host callback replacement must be transactional: keep the committed callback
set live until Rune has retired the corresponding tree. Account for Rune's
memoized/virtualized trees and cloned `El` values; a generation alone is not a
license to free a still-reachable handler. Start memo reuse only after these
lifetimes have tests.

Animate with Rune motion tracks. Do not rerender Jac on every animation frame
unless the application state or an explicitly subscribed clock changed.

### Async and background work

Keep all component mutations and Rune interaction on the owning UI thread.
Integrate the existing native asyncio loop through a public embedding interface:
`poll_ready(now)`, `next_deadline()`, readiness-interest changes and a wake
callback. `_run_once` currently blocks in its selector unless work is ready;
`call_soon(loop.stop); run_forever()` demonstrates the available one-turn shape,
but repeated polling is not the production I/O wakeup design. Add the embedding
interface inside the native asyncio runtime, with selector timeout zero and
normal running-loop/task context. Do not reach into private asyncio fields from
the Rune plugin or nest `asyncio.run()` inside Rune.

Wire `AppSpec::poll` to this bounded poll, `Tx::wake_after` to the next timer
deadline, and Rune's thread-safe `Waker` to background readiness. A small Rust
reactor receives owned descriptor-interest snapshots and generations, waits for
readiness, and wakes the UI; it never reads from the sockets or executes Jac.
Only the UI-thread asyncio selector consumes readiness and advances tasks.
Propagate interest changes and descriptor retirement to avoid busy loops or
stale descriptor reuse. Platform-specific selector adapters follow the existing
asyncio platform support. Tests must prove idle operation without periodic
16-ms polling, native socket completion, timer progress and cancellation.

The synchronized worker probe showed no Jac worker progress during a blocking
Rust call. Add a compiler/runtime foreign-entry wrapper that roots its arguments,
releases the Jac execution lock before entering `App::run`, and reacquires it
after return. Callback trampolines acquire/release the runtime explicitly, with
reentrant-depth accounting. Use Rune's public `App::turn_scope(enter, leave)`
for window-local context across state-reaching turns, and the same protocol
around headless frame calls. Do not release the lock twice when a callback is
already inside an acquired turn. This is required runtime work; the current
ordinary Rust-call path is not sufficient for a long-running UI loop.
Worker threads may enqueue owned messages; they may not retain a borrowed Rune
context or invoke thread-affine Rune objects. Close/cancel tasks before releasing
their root. Check root generations when late results arrive.

</details>

<details id="section-8" markdown="1">
<summary>8. Callback and ownership implementation</summary>

Prefer direct Rust bindings for signatures proven safe. For retained handlers,
the supported baseline is a typed Rust closure owning a registration token,
calling a named ABI trampoline plus held Jac context. The probe proves this
shape can retain a captured Jac lambda without passing it as a C function pointer.

Proposed internal registrations have `root`, `component`, `handler`, `generation`
and a payload signature. These are implementation details, not new app props.

- A named trampoline recovers the held Jac registry and invokes the current
  typed handler. Captured Jac objects are rooted while foreign code can call them.
- Rust closures may be cloned by Rune. Use an RAII token shared by the Rust
  closures so the final foreign owner causes one release, dispatched onto the
  UI thread while the Jac runtime is still live.
- Explicit shutdown disables new dispatch, drains/rejects late work, drops Rune
  retained trees/closures, runs component cleanup, then releases registrations
  and the root. Specify and test the exact ordering; do not rely on process exit.
- Prevent registry → Rune value → callback → registry ownership cycles from
  becoming permanent. Count live frames, callbacks and held roots in tests.
- Catch Jac exceptions inside the trampoline and return a status/result to Rust;
  report them at the component root. Never unwind a Jac exception through C ABI.
  Likewise contain Rust panics before an `extern "C"` boundary.
- Carry event values with explicit ownership and lengths. Do not truncate text
  at embedded NULs or let event pointers survive a callback.
- For callbacks returning `&mut TextEdit`, retain a Rust-owned editor store
  indexed by a stable ID. Rust performs the borrow and returns it to Rune; Jac
  uses typed editor operations and owned change notifications. A Jac callback
  cannot manufacture a borrowed Rust reference from `any` or a raw address.
- Generalize retained closure support in the compiler only with an explicit
  ownership/exception/threading contract. It may remove adapter code later; it
  is not assumed to exist now.

</details>

<details id="section-9" markdown="1">
<summary>9. Proposed source layout and ownership</summary>

Use these package names for implementation. Keep native support reusable by another UI
backend and keep the Rune-specific Rust code outside stdjac.

| Location | Responsibility |
|---|---|
| `abstractions/ui/jac.toml` and native contract/schema additions | Native capability, adapter contract and versioning |
| `abstractions/ui/rune/jac.toml`, `archwire.jac` | Build-time selection, compatible host and library declaration |
| `libraries/rune_api/` | Native crate facade, pinned Rune/rune-kit and typed exceptional-signature adapters |
| `libraries/rune_api/native/src/` | Root/view bridge, callback tokens, editor and event adapters, lifecycle/headless integration |
| `libraries/rune_api/native/compat.c` and pinned XKB source/build metadata | Linux syscall compatibility and a neojac-built static XKB dependency |
| `libraries/rune_api/components/` | Generated/thin typed Jac exports over Rune core and rune-kit |
| `stdjac/native_ui.jac` plus impl | Backend-independent component frames, effects, dispatch and root contract |
| `examples/rune_counter/` | First full JSX/state/event/effect/native API acceptance example |
| `examples/rune_gallery/` | Broad API, controls, custom view, resources, animation and platform demonstrations |
| Compiler repository | Manifest validation, native JSX/component lowering, Rust binding improvements, runtime entry/async hooks and regression tests |
| Documentation and skills | UI binding, native component rules, packaging, Rust access and diagnostics |

The public plugin uses the same architectural boundaries as existing plugins.
If implementing the generic runtime requires a new common contract, define it
explicitly; do not make an exception permitting plugin imports of stdjac.

</details>

<details id="section-10" markdown="1">
<summary>10. Implementation sequence and gates</summary>

| Stage | Work and deliverables | Exit evidence |
|---|---|---|
| 0. Freeze inputs | Pin compiler/public runtime/Rune revisions; copy required workspace patches; record feature and target matrix; generate first API inventory | Reproducible manifests, lockfiles, version report and inventory with unresolved items visible |
| 1. Build Rune natively | Build the upstream hello-equivalent first with neojac Cargo, then as a Jac-linked crate; keep real Rune view and window/headless paths | A Rune headless image/tree from a Jac executable, and a real Linux window; no browser/Node dependency |
| 2. Prove interop boundaries | Call real Rune builders, enums, colors, `El.child`, context reads and rune-kit `Switch.build(&Kit)`; implement reexport resolution, transitive type/shim dependencies and `Into<String>` binding; implement retained handler/editor adapters and the foreign-entry lock protocol | Jac-built Rune tree matches native Rust reference; click reaches captured Jac state after registration returned; workers progress during Rune waits; balanced drops/holds; editor input passes |
| 3. Specify native contract | Implement opt-in native UI binding, adapter descriptor, launch path, typing and versioning; add negative tests | A native component root is accepted only with a valid binding; unbound native HTML and existing JS backends retain behavior |
| 4. Component runtime and JSX | Required Rune view-pass/commit hooks; typed tags, raw `El` conversion, stable component frames/keys, state, props, refs, hooks, event closures, effects, failure and shutdown | Rune counter plus nested keyed state/effect/ref suite; discarded measurement passes cause no entry effects; same lifecycle traces under existing Jac backends and native Rune |
| 5. Scheduling and services | Nonblocking async driver, runtime-lock release/reentry, wakeups, timer/I/O completion, cancellation, error propagation | UI remains responsive during awaits; completions update state without input; no reentrant render or late use-after-close |
| 6. Broad API coverage | Resolve inventory by family; generate typed exports; integrate core/rune-kit editors, tables, overlays, resources, custom paint/compositor and platform APIs | Every eligible symbol classified, every promised family exercised, no silent omissions, direct Rust escape path shown inside and outside JSX |
| 7. Packaging and portability | One-copy dependencies, feature/pin updates, assets, release builds, platform toolchains, reproducible CI | Native artifacts tested on Linux/macOS/Windows, clear target limitations, clean rebuild and Jac-only rebuild evidence |
| 8. Performance and release | Compare equivalent Rune Rust and Jac views, profile allocations/dispatch/commit, add safe memoization only if justified; update docs and skills | Measured results with hardware/features recorded; full semantic/regression suite and paired compiler CI pass |

Stages 1 and 2 are integration proofs, not a reduced replacement for stages 3–8.
If they reveal an unsupported general binding pattern, add its compiler task to
this plan; do not switch to a small C-only widget API or a JavaScript frontend
without revisiting the agreed objective.

### Suggested reviewable change sets

1. Evidence probes, upstream pin/feature/patch manifest and API inventory tooling.
2. Compiler Rust binding fixes with standalone non-UI regression tests.
3. Native Rune library adapter and Jac-linked headless/interactive proof.
4. Native UI contract and compiler lowering, paired with public package changes.
5. Generic component lifecycle/state implementation and semantic parity tests.
6. Coroutine scheduling, background delivery and shutdown integration.
7. Generated Rune/rune-kit coverage, gallery, resource/platform packaging.
8. Performance, complete CI, documentation and release pairing.

Land public changes only with the compiler version they need identified. The
compiler source is absent here; implementation stages needing it cannot be
completed solely by editing this repository. PR #77's compatibility label is not
a substitute for tests on the compiler that implements native UI.

</details>

<details id="section-11" markdown="1">
<summary>11. Acceptance test matrix</summary>

| Area | Required checks |
|---|---|
| Real engine/build | Actual pinned Rune and patches, both debug and release, default and documented minimal feature set, Jac and Rust in one executable |
| Native bindings | String conversions, borrowed string result, owned values and drops, generic instances, enums, reexports, consuming builders, meaningful diagnostics for unsupported signatures |
| Lifecycle | Mount/update/unmount, key/type replacement, reorder preserving local state, dependency cleanup snapshots, latest-state delayed callbacks, refs, typed hooks |
| Events/ownership | Retained captured closures, handler replacement/removal, typed key/pointer/text events, cloned trees, failed render, double teardown, no stale callback dispatch or retained roots |
| Text editing | Cursor/selection, Unicode/IME composition, secure input, submit, shared editor storage, lifetime checks; compare real Rune editor behavior |
| Rune capabilities | Core layout/text/color/motion, rune-kit controls/tables, root overlays escaping clip, resource loading, accessibility roles/focus, custom Rust view and drawing |
| Async | Timer and I/O awaits, worker wakeup, completion without mouse activity, unmount cancellation, app close during work, exception capture and runtime-lock contention |
| Errors | Failed callback/render/effect, invalid props and duplicate keys, panic containment, recovery/retry, no partial commit or double cleanup |
| Compatibility | React/Preact/Solid/DOM/React Native/none fixtures, native Markup/restspec HTML, native non-UI apps, multiple execution spaces and unrelated plugins |
| Platforms | Linux Wayland and X11 paths where supported; macOS actual main-thread window; Windows GNU/LLVM compatibility and its native dependencies; native accessibility smoke tests |
| Headless | Same component/event path, deterministic virtual clock, scripted input, tree and pixel assertions; separate non-GPU logic tests from actual GPU/offscreen tests |
| Performance | Startup, first draw, input-to-visible change, large keyed lists, callback counts, frame/hold allocations, native Rust reference; animation-only frames do not rerender unchanged Jac state |

Do not assert pixel equality across unpinned fonts, GPUs and platforms. Use
element/state assertions for semantic correctness and controlled visual baselines
for rendering. Do not claim cross-platform success from cross-linking alone.

Useful existing command surfaces, once the example/adapter exists:

```sh
python3 plans/rune-ui-probes.py
neojac cargo check --manifest-path <adapter>/Cargo.toml
neojac cargo test --manifest-path <adapter>/Cargo.toml
neojac arch
neojac check --space <native-ui-space>
neojac build <app>
neojac test
neojac python -I scripts/check.py
```

The verified graphics invocation is
`target/debug/rune_actual_probe --snap rune-offscreen.png`, after building the
real engine fixture with a working Vulkan adapter. Use Rune's pinned runtime
test API for direct pointer/state assertions. The component example commands
above remain future gates; the engine fixture and signature probes can run now.
Native semantic/lowering tests also belong in the compiler suite.

### Proposed internal protocol to implement in stages 2–4

This is a responsibility/signature sketch, not a stable exported ABI. Prefer
native Rust value shims; use opaque owned handles only where required by the
callback boundary. No `El` memory layout is exposed to Jac.

| Operation | Inputs | Result and ownership |
|---|---|---|
| Create root | Window/headless configuration, component factory, rooted Jac dispatch context | UI-thread-owned root; configuration owns strings/assets it keeps |
| Invoke view | Root ID, render epoch, scoped Rune context | Owned candidate native element; no live Rune mutation from component evaluation |
| Convert element | Owned `El` or typed host factory result | Native component element preserving Rust drop/move behavior |
| Register handler | Root/component identity, typed callable, event signature | Shared registration token; captures stay alive until all foreign owners retire |
| Dispatch event | Token, generation, typed event payload, scoped transaction | Handled/status result; exceptions captured at the boundary |
| Schedule work | Root ID, dirty component set or owned async completion | Coalesced Rune wakeup; no render performed recursively |
| Poll ready work | Current time, queued events/completions | Work-performed flag and next deadline; never blocks the graphics loop |
| Commit/abort | Candidate epoch and Rune commit outcome | Activate new effects/handlers, or discard candidate resources |
| Unmount/close | Root ID | Idempotent retirement, cleanup and cancellation before releasing the runtime context |

Add conformance tests for the protocol independent of Rune, then use the same
tests against the Rune adapter. Use this protocol as the version-1 contract:
the compiler emits native Rust value shims for owned `El` and typed payloads;
the callback/foreign-entry boundary uses opaque handles and named trampolines.
Reexport resolution, retained callback tokens and checked scoped-context shims
are required tasks before enabling the descriptor, rather than alternative
signatures to choose later. Conformance failures must identify the exact
operation and unsupported Rust type pattern.

</details>

<details id="section-12" markdown="1">
<summary>12. Resolved decisions and implementation prerequisites</summary>

There are no remaining product questions for the user in this plan. The selected
design is explicit below. Implementation dependencies and unexecuted acceptance
tests remain visible; research cannot establish a compiler feature or platform
result that has not been built and run.

| Earlier question | Resolution | Evidence or required deliverable |
|---|---|---|
| JavaScript bridge or direct Rust? | Native Rust bindings, plus narrowly typed exceptional-signature adapters | Builder/held-callback probes; no JavaScript runtime needed for those paths |
| Is a reexport facade sufficient? | No on 0.5.3; implement native `pub use` resolution first | E1145 probe; Rune root has 420 public reexport declarations |
| Will a root factory hide every transitive crate detail? | Not with the current shim generator; propagate type-defining crates internally | Actual VM `dep::Color` probe produced Rust E0433 and Jac E5190 |
| Small widget set or broad API? | Broad direct Rune/rune-kit API, with generated typed component exports | Coverage inventory per public API family; no silent skipped bindings |
| Component model? | Native rerender model preserving Jac state, hook and effect semantics | Rune already rebuilds views; component identity remains Jac's responsibility |
| Need another execution host? | No; opt-in native binding of the existing UI abstraction | Explicit native descriptor and checked adapter ABI above |
| Native HTML compatibility? | `Markup` stays HTML; `JsxElement` selects the bound native renderer | Contextual lowering and explicit types for ambiguous shared factories |
| Primitive names and multiargument props? | `Row`, `Col`, `Element`, `Text(content=...)`; upstream rune-kit names; tuple props for multiargument builders | Typed generator descriptor rules; direct Rust names remain accessible |
| Is view return a commit? | No; add pass-aware applied/discarded/final-commit hooks to Rune | Measurement/commit source shows repeated view evaluation; existing callbacks do not supply the needed contract |
| How to schedule timers/I/O? | UI-thread native asyncio embedding, Rune poll/deadlines/waker and a readiness-only reactor | Existing `_run_once`, `AppSpec::poll`, `Tx::wake_after` and `Waker`; embedding API is required runtime work |
| Will Jac workers run during `App::run`? | Not through the tested ordinary Rust-call path; add foreign-entry lock release and depth-aware callback reentry | Synchronized worker probe; `App::turn_scope` provides window-turn context boundaries |
| Who owns editor borrows? | Rust-owned editor store in root state, addressed by typed IDs | Rune's higher-ranked edit callbacks; no borrowed pointer escapes to Jac tasks |
| Who owns the application window? | Rune; native root launch does not use the existing URL/port window host | Existing WindowHost signatures and Rune AppSpec/App APIs |
| How are effects, failure and shutdown handled? | Staged epochs, explicit logical commit, transactional handlers and idempotent root shutdown | Lifecycle/ownership protocol and acceptance tests above |
| Can this repository implement everything? | No; public packages here plus paired compiler/runtime work by neojac compiler maintainers | CONTRIBUTING states the compiler source is external; it is absent from this checkout and source access has not been established |
| Desktop platforms? | Linux first for development; actual macOS and Windows runners gate those release claims | Target-specific graphics/accessibility/main-thread/toolchain tests; cross-linking alone is insufficient |
| iOS and Rune web? | Separate target-enablement work; neither is implied by current native Rust/WASI support | Current neojac target matrix; record as unsupported until that work passes |
| Upstream changes? | Carry a small pinned Rune commit-hook patch until equivalent APIs land upstream | Planned dependency only; no issue, PR or external message has been posted |
| Does Rune need a Rust toolchain upgrade first? | Not for the tested feature profile; 1.99.0 compiled and ran it | Actual Rune and rune-kit VM build, not an assumption from version numbers |
| Can Linux link against any installed XKB library? | No; build pinned XKB with neojac and include the Linux syscall shim | Observed glibc-version linker failure followed by a passing baseline-compatible build |
| Can Rune draw in a VM without a hardware GPU? | Yes for the tested offscreen path using Mesa's software Vulkan driver | Actual PNG from Rune's `--snap` path; interactive platform windows remain separate tests |

Implementation may start on the public adapter and reproducible native build
proof now. Full existing-syntax integration cannot start in this checkout alone:
it needs the compiler/runtime source and a build implementing the changes above.
This is an external implementation prerequisite, not a design choice left for
the user to solve. Do not advertise native JSX support before that build exists.

Material dependency policy: use the pinned Rune revision and all eight workspace
patches from its manifest (`wgpu-hal`, `naga`, `winit`, `sctk-adwaita`,
`parley_engine`, and the three AccessKit adapters). The baseline proof disables
Rune default features and enables embedded fonts; it disables rune-kit defaults.
This profile does not prove accessibility, optional syntax, media, file dialogs
or the full default-feature graph. Those remain explicit coverage/build tests.
No hosted service, subscription or cloud deployment is required by this design.

</details>

<details id="section-13" markdown="1">
<summary>13. Primary sources</summary>

All upstream implementation links are pinned to the research baseline.

- [PR #77](https://github.com/jaseci-labs/neojac/pull/77)
- [PR UI bindings](https://github.com/jaseci-labs/neojac/blob/ca35b763a3d36476cddb751c555d742995edfa9f/docs/apps/ui-bindings.md)
- [PR component/native Markup semantics](https://github.com/jaseci-labs/neojac/blob/ca35b763a3d36476cddb751c555d742995edfa9f/docs/apps/components.md)
- [Neojac Rust bindings and build rules](../docs/interop/rust-modules.md)
- [Held contexts and native lifetime support](../docs/interop/pointers-and-native-memory.md)
- [Native async](../docs/language/async.md) and [runtime threading](../docs/library/threading.md)
- [UI manifest](../abstractions/ui/jac.toml), [host contract](../stdjac/hosts.jac), [package rules](../docs/toolchain/packages.md)
- [Rune application specification](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/tooling.rs)
- [Rune elements](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/el.rs)
- [Rune retained handlers](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/el/handlers.rs)
- [Rune runtime](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/runtime.rs) and [context](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/runtime/cx.rs)
- [Rune kit public API](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune-kit/src/lib.rs), [Switch](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune-kit/src/controls/switch.rs), [editor borrow callbacks](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune-kit/src/controls/text_input/field.rs)
- [Rune dependency patches](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/Cargo.toml) and [toolchain](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/rust-toolchain.toml)
- [Rune application turn and frame hooks](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/app.rs), [commit orchestration](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/runtime/commit.rs), and [measurement retries](https://github.com/anomalyco/rune/blob/41cfc073ca5845f1d689a41535d796f37a8f7eba/crates/rune/src/runtime/commit/measure.rs)
- [libxkbcommon 1.7.0 source archive](https://xkbcommon.org/download/libxkbcommon-1.7.0.tar.xz); the verified archive hash and neojac build procedure are recorded above
- [OpenTUI host configuration](https://github.com/anomalyco/opentui/blob/a80b20d90df2d696846338f4f66998658eb50ff5/packages/react/src/reconciler/host-config.ts)
- [OpenTUI root lifecycle](https://github.com/anomalyco/opentui/blob/a80b20d90df2d696846338f4f66998658eb50ff5/packages/react/src/reconciler/renderer.ts)
- [OpenTUI React reconciler](https://github.com/anomalyco/opentui/blob/a80b20d90df2d696846338f4f66998658eb50ff5/packages/react/src/reconciler/reconciler.ts)
- [OpenTUI component catalogue](https://github.com/anomalyco/opentui/blob/a80b20d90df2d696846338f4f66998658eb50ff5/packages/react/src/components/index.ts) and [lifecycle tests](https://github.com/anomalyco/opentui/blob/a80b20d90df2d696846338f4f66998658eb50ff5/packages/react/tests/root.test.tsx)

</details>
