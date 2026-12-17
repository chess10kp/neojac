# Fine-grained native NeoJac + OpenTUI

The Jac app mounts once. Individual text expressions and visibility predicates subscribe to the signals they read. Only subscribed expressions run after a change. The build uses the unmodified NeoJac 0.6.16 compiler and the OpenTUI 0.9.18 C ABI. No source transform or JavaScript runtime is involved.

## Run on Linux x86-64 with glibc

Use a terminal at least 46 columns wide and five rows high. With neojac on PATH, curl, tar and GNU checksum tools available, run these commands from the extracted directory.

```sh
sh build.sh
./counter
```

**k** increments, **j** decrements, **r** resets, **d** toggles the derived label, and **q** or **Ctrl+C** exits. Set NEOJAC to an absolute compiler path if needed.

The build downloads OpenTUI's pinned Linux archive with curl, verifies its SHA-512 digest and extracts the matching header and shared library. No npm executable is needed. For an offline build, supply the two files in ot/checksums.txt ahead of time. NeoJac reads the header through ot/cmodule.toml. Keep ot/libopentui.so alongside the executable at that relative path.

## Binding syntax

```jac
<Text>Count: {count.live}</Text>
<Text visible={lambda { details.value }}>Double: {bind(lambda { count.value * 2 })}</Text>
```

- Use **.live** for a signal shown directly. Use **bind** for a function or lambda that returns a display value.
- Use **.value** inside that function to subscribe. At the top level of the view a plain **.value** interpolation produces a snapshot, since Jac evaluates it before calling Text.
- Write to **.value** in the key handler. Multiple writes batch until the handler returns. In-place mutations do not call the setter.
- The visibility predicate can depend on a different signal. Hiding a label retains its native node, pauses its text computations and drops their subscriptions. Showing it reads fresh values.

## How to follow the code

1. Start with main.jac. Counter builds a tree once and the handler only changes application state.
2. In tui.jac, Signal.value records the current binding index on read. Each binding also remembers its sources. evaluate drops those edges before it captures the actual reads for this run. That allows branches to switch dependencies.
3. Native JSX combines children into Markup. During mounting, Text and Box resolve private markers into widget and binding indices. No handle is serialized. Dynamic results go directly to native text. Do not use unsafe_html to inject markers.
4. flush evaluates dirty visibility predicates, then the remaining dirty text expressions. It composes changed labels from cached text fragments, calls ot_scene_set_text at most once per changed label, and requests one paint if needed. OpenTUI does its own layout, painting and terminal diff.

## Verify

```sh
python3 test.py
readelf -d counter | grep NEEDED
nm -D counter | grep ot_scene
```

The optional Python 3.11+ tests compile probe.jac against the same library. The probe logs expression executions separately from terminal output. It verifies one root evaluation, independent bindings within a single label, switching dependencies, hiding and resuming a binding, batching and equal writes. The counter tests exercise terminal deltas, 200 visibility changes, exit keys and terminal restoration.

This is a single-root prototype. The tree has a fixed shape, up to 60 widgets and a 46 by 5 viewport. Supported bindings are text and text visibility. The event loop handles ASCII keys synchronously. There are no keyed lists, memo graph, arbitrary subtree disposal, asynchronous scheduler or resize handler.

[NeoJac native JSX](https://github.com/jaseci-labs/neojac/blob/main/docs/apps/components.md#jsx-in-a-native-space-markup) · [OpenTUI C ABI](https://opentui.com/docs/native/c/) · [Solid](https://docs.solidjs.com/)
