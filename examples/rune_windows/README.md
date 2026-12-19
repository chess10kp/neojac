# Rune window configuration

The [Jac example](main.jac) builds two owned application trees and attaches
one as a secondary window. It checks launcher and overlay defaults, physical
placement on a virtual display with a negative origin, minimum and maximum
sizes, taskbar count, titlebar geometry, prewarming and handle identity.
It also queues requests on a handle before startup. The default run is
headless. A separate [live fixture](../rune_native_proof/window_config_live.jac)
checks native lifecycle, geometry, and pointer input on Linux/X11.

## Run the fixture

Use the [Linux environment](../rune_native_proof/README.md) with a pinned Rune
checkout in `RUNE_SOURCE` and matching public rustdoc JSON in `DOCS`. From the
repository root, stage the expanded package and execute the verifier.

```sh
set -e
WORK=$(mktemp -d)
python3 examples/rune_native_proof/verify_window_config.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" --stage-only "$WORK/stage"
python3 examples/rune_native_proof/verify_window_config.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" --prepared "$WORK/stage" \
  --binary-out "$WORK/windows" > "$WORK/evidence.json"
```

Omit `--prepared` for a fresh temporary build. The verifier checks the source
hashes and compares the executed trace against these three lines.

```text
window chrome passed
window options passed
window handles passed
```

Run the live checks on a private X11 server with Xvfb, xfwm4, xdotool,
xprop, xwininfo and scrot installed.

```sh
examples/rune_native_proof/bounded_build.sh xvfb-run -a -s '-screen 0 1024x768x24' \
  python3 examples/rune_native_proof/verify_window_config_live.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" \
  --binary-out "$WORK/windows-live" > "$WORK/live-evidence.json"
```

The verifier checks creation and first-frame callbacks, the X11 client's
position, physical extent and advertised resize limits, button activation
by a pointer press, and a clean return after the window manager closes the
client. The live adapter keeps the owned spec on the UI thread and crosses
the foreign wait boundary with a zero-argument call.

## API boundary

The [adapter](../rune_native_proof/window_config.rs) wraps
`rune::WindowSpec<App>` in an owned `NativeWindow`. It lives in the temporary
`libraries/rune_api/native` crate alongside the generated public type
exports. Use the staged path as a local Jac package dependency. The base
checkout keeps its smaller native facade.

```jac
import from rune_api { Text }
import from rune_api.native { NativeWindow, WindowOptions }

with entry {
    panel = NativeWindow.new("search", 440.0, 240.0, Text("Search"));
    launcher = panel.configured_options(WindowOptions.launcher_panel());
    print(launcher.key());
}
```

Keys are owned strings. The window title is fixed to `Jac/Rune` because
Rune's `AppSpec` requires a static title. Methods taking ownership transfer
the spec to the returned builder. `add_child` consumes the child and returns
a real `WindowHandle`. `boxed` erases the app state type. `open` is intended
for the UI thread of a running Rune application and remains outside this
fixture. The verifier lists adapter calls separately from the directly
invoked public Rune methods in the rustdoc inventory.

## Release evidence

The [saved Linux execution](../rune_native_proof/window-config-evidence.json)
used neojac 0.6.7 and passed 41 assertions. The example called 53 public
methods on 11 Rune types directly. It also exercised 51 distinct adapter
methods, including field changes and calls to 30 identified generic
`WindowSpec` methods. These two groups are counted separately.

The verifier checks exact staged sources on either side of the build.
For future comparison the saved manifest fingerprint uses sorted JSON of
the parsed Cargo settings with local cache prefixes removed from the two
patched crate paths. Run `python3 -m unittest test_verify_window_config`
from the proof directory for the evidence and mutation tests.

The [isolated live release](../rune_native_proof/window-config-live-evidence.json)
observed a borderless 360 × 240 client at desktop position (110, 75), with
240 × 160 minimum and 500 × 360 maximum hints. A click on the painted
button called Jac once. The window manager closed the client, the display
close callback ran once, and the event loop returned.

## Direct typed window calls

The [direct fixture](../rune_native_proof/window_api_matrix.jac) uses an
owned state to call `WindowSpec::new`, `WindowSpec::from_app`, and the
font smoothing, prewarm, playground, and display-close builders. It checks
the constructed keys, taskbar progress, and the absence of a scale,
placement, or native window number before launch. The
[release record](../rune_native_proof/window_api-evidence.json) covers 17
direct calls and six assertions.

```sh
examples/rune_native_proof/bounded_build.sh python3 \
  examples/rune_native_proof/verify_window_api.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" > "$WORK/window-api-evidence.json"
```

The fixture supplies a Rust-owned `Option<Shortcut>`. neojac 0.6.7
lowered Jac `None` to a null pointer for that parameter in the first
release attempt. The live fixture uses owned zero-argument callbacks for
hooks whose direct bindings take opaque window handles. Signature probes
for those direct bindings reported E5138.

## Owned close policy

The [lifecycle module](../rune_native_proof/window_lifecycle.rs) registers
Rune callbacks on the window's owned state. Construct
`NativeLifecycleWindow.new(key, title, width, height, tree)` and return
`True` from its Jac close-request handler to accept a native close.
Return `False` to keep the current window open. The
`lifecycle_confirm_close` element builder sends a programmatic
`Tx::close_window` when pressed. It lets an explicit confirmation finish
the deferred close. The window can also notify Jac on close, quit,
readiness and display shutdown.

Prepare your expanded package with
[stage_runtime.py](../rune_native_proof/stage_runtime.py) and import
`NativeLifecycleWindow`, `lifecycle_confirm_close`,
`stage_lifecycle_window` and `run_lifecycle_window` from `rune_api.native`.
Stage the built window before invoking the blocking zero-argument run
function with `wait flow`, as in the
[standalone fixture](../rune_native_proof/window_lifecycle.jac). Handle
exceptions inside each Jac callback before it returns through Rust.

The [Linux release](../rune_native_proof/window-lifecycle-evidence.json)
verified both caller-selected titles and both native close decisions
under Xvfb with xfwm4. The deferred request preserved the mapped client
until an X11 click confirmed the close. Both cases observed one close,
quit and display-shutdown notification in order, followed by a clean
return from the event loop.

```sh
examples/rune_native_proof/bounded_build.sh xvfb-run -a -s '-screen 0 1024x768x24' \
  python3 examples/rune_native_proof/verify_window_lifecycle.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" \
  --binary-out "$WORK/windows-lifecycle" > "$WORK/window-lifecycle-evidence.json"
```

See the [application and overlay example](../rune_services/README.md)
for additional services on the same owned window type.
