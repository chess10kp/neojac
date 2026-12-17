# Reactive NeoJac + native OpenTUI

This Linux x86-64 (glibc) demo uses the unmodified NeoJac 0.6.16 release and the OpenTUI 0.9.18 C ABI. Both the app and UI library are native Jac. No preprocessor, JavaScript, C wrapper or browser is involved.

## Run

Use a terminal at least 46 columns wide and five rows high. Install neojac on PATH, curl, tar and GNU checksum tools. From this folder run

```sh
sh build.sh
./counter
```

Press **k** or **j** to increment or decrement, **d** to show or hide the doubled count, **r** to reset, and **q** or **Ctrl+C** to exit.

The build downloads the pinned OpenTUI Linux archive with curl, verifies its digest and extracts the matching header and shared library. It does not run npm. You can also put the two files listed in `ot/checksums.txt` in place for an offline build. NeoJac reads the header through `ot/cmodule.toml`. Keep `ot/libopentui.so` alongside the executable at that relative path.

## How it works

Read `main.jac` first. The outer function owns two signals. Its view and key handler close over them. The view returns nested uppercase JSX. The key handler changes signal values without calling any rendering functions.

The reusable part lives in `tui.jac`.

1. Native NeoJac collects JSX children into a Markup value. Text and Box register widget descriptions and return short markers containing a render number and index. Box uses those markers to recover the order of its children. Live native handles stay in the runtime. Plain text goes inside Text and is unescaped once. The private markers are an internal protocol. Do not pass raw HTML into this API.
2. A signal read during rendering records the current render number. A changed write to a signal that the last view read marks the root dirty. With no change the runtime skips the view. The input loop flushes at most once after each key handler returns.
3. A dirty root reevaluates the whole view. If the widget structure matches, the runtime compares text and calls OpenTUI only for changed labels. If structure changes it recreates the widgets under the existing scene root. OpenTUI paints and computes terminal cell differences.

## Limits

This prototype supports one active root, bordered boxes and text, a fixed 46 by 5 viewport, up to 60 widgets, and ASCII keyboard commands. It has no keyed reconciliation, automatic resize, asynchronous event scheduling or component lifecycle hooks. State uses explicit Signal values. Keep them outside the view and assign through the value property. In-place changes to a mutable value cannot trigger its setter.

## Verify

```sh
python3 test.py
readelf -d counter | grep NEEDED
nm -D counter | grep ot_scene
```

The optional test uses Python 3.11 or later. It checks single-digit diffs, no-op writes, derived values, conditional rendering, repeated tree changes, both exit keys and terminal restoration.

[Native JSX in NeoJac](https://github.com/jaseci-labs/neojac/blob/main/docs/apps/components.md#jsx-in-a-native-space-markup) · [Jac properties](https://github.com/jaseci-labs/neojac/blob/main/docs/language/fields.md#properties) · [OpenTUI C API](https://opentui.com/docs/native/c/)
