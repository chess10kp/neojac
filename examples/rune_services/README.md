# App and overlay services

The [Jac example](main.jac) configures an overlay, attaches an owned view to
a [native window](../rune_windows/README.md), queues requests and releases
the window. The [extension](../rune_native_proof/window_services.rs)
wraps Rune's `AppHandle<App>`, `ConfiguredOverlay<App>` and
`OverlayHandle<App>`. All three use the library's existing view state.
The overlay title is fixed to
`Jac/Rune overlay` to satisfy the static Rust string requirement.

```jac
import from rune_api { Text }
import from rune_api.native { NativeWindow, NativeOverlay, OverlayInput }

with entry {
    editor = NativeWindow.new("editor", 800.0, 600.0, Text("Editor"));
    config = NativeOverlay.new(300.0, 80.0).input(OverlayInput.Regions);
    banner = editor.add_overlay(config, Text("Saving"));
    banner.show();
    banner.replace_text("Saved");
    banner.fade_out(200);
}
```

`replace_text` copies the string before queuing the update. Rune creates
the replacement view on its own UI thread when it processes the request.
The example keeps the application unlaunched, so these requests remain
queued. It checks state that is observable before startup, including
overlay input, keyboard and display settings, absent surface information,
and the change from unknown to unavailable when the owner is dropped.
It makes no assertions about on-screen behavior or native platform support.
The [Rust tests](../rune_native_proof/window_services_tests.rs) also check
callback release with retained handles and posting from a worker.

## Run or stage the package

Set up the [Linux environment](../rune_native_proof/README.md) with
`RUNE_SOURCE` pointing to the pinned Rune checkout and `DOCS` to the public
Rustdoc JSON directory. Run from the repository root.

```sh
WORK=$(mktemp -d)
python3 examples/rune_native_proof/verify_services.py \
  --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" --binary-out "$WORK/services" \
  > "$WORK/evidence.json"
```

To keep a standalone app and its expanded `rune_api` package, use
`--stage-only "$WORK/stage"` in place of `--binary-out`. The app lives
in `$WORK/stage/examples/rune_services` and resolves the package by its
relative path. The verifier reports calls through the adapters separately
from direct coverage. Run `python3 -m unittest test_verify_services`
from the proof directory to check method accounting and the release gate.

The [saved Linux release](../rune_native_proof/services-evidence.json)
passed 28 state assertions. The example calls 71 adapter methods and the
verifier identifies 53 distinct forwarded Rune methods. These counts
describe pre-launch service behavior and are separate from direct imports.
