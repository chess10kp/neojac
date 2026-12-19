# Portable JSX bindings for Jac

**Draft proposal.** Rune is the first native binding. The same compiler contract should support adapters implemented in other languages, provided the selected Jac host can call them.

## First-class implementation path

First-class support requires `neojac check` and `neojac build` to accept bound native JSX directly. [neojac #245](https://github.com/jaseci-labs/neojac/issues/245) tracks that compiler work. The current delivery path uses two build steps: lower opted-in JSX to typed Jac factory calls, then build ordinary Jac with the released compiler.

```text
Author-written Jac + JSX → our JSX lowering tool → ordinary Jac factory calls
    → installed neojac → native executable
    → our Jac component runtime → renderer adapter → toolkit
```

- **Lowering tool:** Parse JSX and embedded Jac expressions in explicitly opted-in desktop inputs. Preserve ordinary Jac and leave explicit HTML `Markup` JSX on neojac’s existing path. Lower supported tags, props, children, keys, and handlers to regular calls and typed values. Start with one counter component and a documented syntax subset; reject unsupported syntax with original file/line spans. Keep a generated-to-original span map for diagnostics from `neojac check`. Select the schema in the external tool’s build configuration; don’t pass proposed plugin keys to 0.6.6.
- **Runtime:** Provide the element factories and component lifecycle in ordinary Jac. The renderer adapter consumes committed host descriptions. For Rune, use the existing typed `import from desktop` Rust interop for building `El` values, dispatching callbacks, and operating the window. Reuse the direct demo as the baseline for those calls and use the retained-handle path where ownership needs explicit control.
- **Portability:** Use the same lowering tool and runtime contract with a second renderer. Put bridge details behind an ordinary Jac-facing interface and use only interop supported by the installed compiler for that target. Generating Rust, C++, or Java glue from adapter declarations is an optional build step; changing the renderer does not require adding a language backend to the JSX tool.

## The model

Each UI-bound space selects a binding. The compiler checks JSX against the binding’s schema and lowers it to calls that construct typed element descriptions. At runtime, the component runtime reconciles those descriptions; the renderer adapter turns host elements into toolkit objects and commits them. Element types are binding-specific, but the lowering and runtime contract are shared.

| Space | Binding | Where the JSX goes |
|---|---|---|
| Browser | React | Existing JavaScript `jsx-runtime` calls |
| Native | Rune | Typed element descriptions; the renderer uses Rust interop to build Rune `El` values |
| Native | Example C-family toolkit | Typed element descriptions; the renderer uses a C ABI bridge to mount toolkit objects |
| Native, unbound | Default | Existing HTML `Markup` |

A future Python or other managed host could use the same binding contract with its own call mechanism. Adding support requires that host to implement the mechanism; a manifest alone cannot add a foreign toolchain or bridge.

## Binding selection and types

This section describes the desired contract. The external tool enforces binding selection and JSX-specific checks for its supported subset; neojac checks the generated Jac and its native imports. Proposed manifest syntax, implicit `JsxElement` resolution, and cross-space specialization are upstream integration ideas unless implemented explicitly by the external tool.

1. Select the binding per space using the existing `[spaces.<name>.ui] plugin = "…"` shape. Validate the binding against the host before type checking components.
2. Preserve HTML lowering for explicit `Markup` contexts, even in a UI-bound native space. In an unbound native context, preserve the current `Markup` default. In a bound component context, `JsxElement` resolves to the selected binding’s element type; elements from different bindings are not interchangeable. Diagnose ambiguous shared code rather than silently selecting HTML or a UI binding.
3. Resolve uppercase tags as Jac components or imported typed host-component declarations. Resolve lowercase tags through the selected binding’s intrinsic schema. The schema declares host tag identities, props, callback signatures, and allowed children. A binding can choose to support `button`; JSX does not imply a universal widget list.
4. Type check ordinary props, event arguments, children, `key`, and `ref` before generating code. Reject unknown tags and props, invalid callback signatures, and unsupported binding/host combinations with source locations.

## JSX lowering, rendering, and bridge codegen

**Compile time:** Use a typed representation inside the compiler for resolved tags, props, children, keys, refs, and source spans. Keep the existing JS lowering forms and add a form that emits calls to a shared element factory for the host. There is no required serialized tree or cross-language wire format.

The descriptor needs a versioned contract, a host/call mechanism, an element type, and typed entry points. The following is illustrative syntax:

```toml
[ui.jsx]
form = "elements"

[ui.adapter]
abi_version = 1
host = "native"
interop = "rust-module"
module = "desktop"
```

For example, `<button onClick={increment}>Increment</button>` could lower to `host_element(ButtonTag, ButtonProps(onClick=increment), [text_element("Increment")])` (pseudocode). Child and prop expressions follow Jac’s evaluation order and are evaluated once. Keys and refs are element metadata. Evaluating JSX prepares descriptions without mounting widgets, attaching refs, or running effects.

**Runtime:** The component runtime owns identity, state, and reconciliation. The adapter maps host tags and typed props into toolkit objects. The Rune adapter might call `desktop.button` at this stage; other adapters can patch retained views or submit a complete tree. The commit protocol below gives both the same observable lifecycle.

**Bridge build step:** A binding may generate interop glue from typed host-component declarations or supply it by hand. This is independent of compiling an app’s JSX. React Native illustrates the split: JSX becomes React element factory calls; Fabric renders them at runtime; [Codegen](https://reactnative.dev/docs/the-new-architecture/what-is-codegen) separately generates C++ and platform glue from native component specs.

The versioned contract describes operations and their semantics. It does not impose a binary layout across languages. A C ABI adapter, for example, can represent elements and callbacks with opaque handles and use explicit retain/release; a Rust adapter can use typed values and compiler-generated shims. Each host bridge defines argument conversion, ownership, error propagation, and callback entry into Jac. Foreign exceptions or unwinds must be contained at that boundary.

## Component and window lifecycle

**Module boundaries.** Code defined in a bound space has a concrete binding; importing it does not rebind its element type. A shared component explicitly returning `JsxElement` is specialized and checked per consuming binding, including its transitive JSX calls. Explicit `Markup` sets the expected type for that JSX expression and its intrinsic descendants. An unannotated shared export that could denote either representation must declare which it returns.

**Minimum adapter schema.** Each intrinsic declares a stable host tag, named typed props and defaults, child types and cardinality, and event callback signatures. The adapter supplies a mapping from that schema to toolkit operations, checked against bridge declarations at build time. Any retained callback must stay valid through use, become non-dispatchable on retirement, and release its context once it is no longer reachable and in-flight calls have returned. Bridges choose their own handle layout and retention mechanism.

**Commit protocol.** The runtime opens a root, assigns a monotonically increasing revision to each staged update, and submits `(root, revision, element)` to the renderer. The renderer balances each accepted submission with a committed or discarded result. It releases discarded renderer resources; the runtime releases staged callback contexts, refs, and effects that never committed. Only the current live root and revision can publish refs or effects. Close invalidates the root before cleanup; stale acknowledgements can release resources but cannot publish anything. On a replacement commit, clean up retired effects while old refs remain valid, detach those refs, attach new refs, then run new effects. Callbacks carry a registration tied to the committed root and component identity and are rejected once retired.

- Generated Jac component code uses a host component runtime for identity, state slots, effects, and cleanup. The renderer adapter stages the tree and reports when it has been committed. The initial prototype may implement both interfaces together, but a widget adapter should not have to reimplement Jac hook semantics.
- Preserve component identity across sibling reorder by key and component type within the same parent. Unkeyed siblings use position. Removing a component or replacing its type retires that identity.
- Rendering can stage work without committing it. Attach refs and run effects only after commit; discard staged refs and effects on an abandoned update. Run an effect’s previous cleanup before replacing it and run remaining cleanups exactly once on unmount or root close.
- Commit and callbacks that touch UI state run on the root’s owner thread. Background work can enqueue a completion and wake the owner without input. On close, reject new deliveries and invalidate pending work before releasing callback contexts. Native launch takes a component root and adapter, not a URL.

## Implementation and acceptance

**Proof status:** `factory_counter.jac` and `verify_factory_counter.py` in
`examples/rune_native_proof` exercise the factory-to-renderer path on neojac
0.6.6. The Xvfb check verifies one pointer click, a visible repaint, and clean
exit. `keyed_lifecycle.jac` separately checks keyed reorder, discarded updates,
and exactly-once removal cleanup in a headless Jac fixture. The live Rune gate
(`verify_live_lifecycle.py`) verifies keyed state through reorder, removal and
remount, and release of a queued revision superseded before installation. Ref
bookkeeping and effects run on adapter installation acknowledgment without needing
a click; independent pixel checks verify visible output. The acknowledgment does
not signal paint or presentation, and the fixture does not expose native node refs.
The live gate also verifies exactly-once cleanup of still-mounted rows on WM close.
`verify_window.py --close-only` verifies automatic retirement of window-owned
handlers and rejection of queued and late requests without callback dispatch.
The portable lifecycle gate runs the unchanged `lifecycle.jac` through two thin
entrypoints: Rune and a headless C ABI adapter. With `--headless`, the verifier
compares the complete event traces after checking Rune's visible output. On
neojac 0.6.6, explicit unmount matched 35 events and window close with rows still
mounted matched 32. The C adapter uses scripted input and simulated close; the
Rune run covers real pointer input and window-manager close. Native JSX remains
gated on #245. In the meantime the counter uses two explicit build steps:
`lower_jsx.py` turns the opt-in `factory_counter.jac.jsx` source into ordinary
Jac factory calls, then `neojac build` compiles the result. The lowerer tests
and a standalone evaluation-order and type-check probe passed on 0.6.7; a
fresh desktop link and click run from the generated source remains unverified.

Both lifecycle entrypoints now import Jac generated from the same
`lifecycle_component.jac.jsx`. The C ABI adapter passes explicit unmount and
close with mounted rows; both traces match the previously captured Rune traces.
Fresh Rune counter builds fail with `E5190` on 0.6.6 and 0.6.7 even with free
disk space: Rust cannot locate the `psm` and `blake3` static archives produced
by build scripts. A fresh live Rune run is still needed for JSX parity.

From `examples/rune_native_proof`, run the portable checks incrementally:

```sh
python3 -B -m unittest test_lower_jsx
python3 -B verify_live_lifecycle.py --headless-only
python3 -B verify_live_lifecycle.py --headless-only --wm-close
```

For live acceptance, run `verify_factory_counter.py` and
`verify_live_lifecycle.py --headless` under Xvfb with `--xkb-lib-dir` pointing
to the directory containing `libxkbcommon.a`. Repeat the lifecycle command
with `--wm-close` on an X11 display running an EWMH window manager.

1. **Lowering slice:** run the external tool on one opted-in input with a typed intrinsic and click handler. Check the generated ordinary Jac with the released compiler. Assert that creating the description does not invoke toolkit operations. Test source diagnostics and run existing browser JSX and native `Markup` controls.
2. **Rune slice:** render the counter in `desktop`, compare its initial view and clicks with the direct builder, and verify state retention, keyed reorder/removal, ref timing, effect cleanup, discarded updates, and close with completions pending.
3. **Portability proof:** compile the same unchanged shared Jac component against Rune and a second adapter using a different interop mechanism. A headless C ABI fixture is sufficient. Change only binding and build configuration. In both runs, assert the same observed props, one callback per delivered event, state preserved after keyed reorder, no effects from a discarded revision, and no callback after retirement. Assert eventual release of each context exactly once; bridges need not have identical retain/release sequences. If the second binding needs a special compiler branch for its toolkit, the abstraction is incomplete.

The remaining design decision for the first compiler patch is where to put the intrinsic schema: generated from typed adapter declarations, or supplied by the plugin and checked against those declarations. Either way, the compiler should validate signatures at build time.
