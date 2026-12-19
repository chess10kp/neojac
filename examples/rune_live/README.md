# Interactive Rune counter

This Linux example uses a Jac component factory. Click the button to
increment its state. Close the window to release the root. The optional
`--window` argument enables the four-click test and prints the effect log.

Follow the [native setup](../rune_native_proof/README.md) to prepare XKB,
the patched Rune checkout and the two Rustdoc JSON files. Set
`RUNE_SOURCE` and `RUSTDOC` to those directories. From the repository root,
choose a new output directory and stage the runtime with the app.

```sh
proof="$PWD/examples/rune_native_proof"
stage="$PWD/.cache/rune-frames/live"
python3 "$proof/stage_runtime.py" --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" --output "$stage"
cd "$stage/examples/rune_live"
"$proof/bounded_build.sh" neojac build --release live -o "$stage/counter"
"$stage/counter"
```

For the automated test, run this from the same shell with Xvfb, xdotool and
scrot installed. The verifier regenerates the source tree, compares it with
the prepared project, builds the executable and checks the four captions
and the mount and cleanup history. It then runs the same executable with
`--async-demo`. Two ordinary asyncio sleeps advance the timer view from 0
to 1 to 2. Shutdown must cancel the pending third sleep.

```sh
"$proof/bounded_build.sh" xvfb-run -a python3 "$proof/stage_runtime.py" \
    --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" --test-live --prepared "$stage"
```

To use another project in this repo, pass `--consumer PATH` at staging
time. Keep the relative dependency in [jac.toml](jac.toml). Import
`run_component` from `rune_api.desktop_driver` and pass a function taking
a root and revision and returning an El, plus a closure that returns true
to request shutdown. The driver owns submission, acknowledgement and
cleanup. Use the supplied revision with `dispatch` in input callbacks.
The synchronous driver does not run asyncio tasks.

For ordinary asyncio timers and nonblocking sockets on Linux, import
`run_async_component`. Its third view argument is a `UiLoop`. The
[timer view](impl/main.impl.jac) uses `async_effect` to start work on
commit and publish through an `AsyncCell`. When the component leaves the
tree, the effect cancels its job and rejects late updates.

For explicit scheduling of timer and socket tasks, import
`run_scheduled_component` from the same driver. Its view receives a third
argument of type `UiScheduler`. Start work from a committed effect or input
callback. The driver advances jobs on the UI thread, closes the scheduler
and then tears down the component root. See the [scheduler contract](../rune_native_proof/SCHEDULER.md)
for supported waits and cancellation.

## Linux checks

The [release test](../rune_native_proof/live-evidence.json) recorded four
different captions and all five entry and cleanup pairs. The
[window manager test](../rune_native_proof/live-close-evidence.json)
launched the same binary without arguments, sent six clicks, checked seven
distinct captions, then sent `_NET_CLOSE_WINDOW` through XFWM. Its first
four captions match the automated test. The recorded time to a visible
window includes process startup and X11 discovery on the test VM.

To check the same binary under an EWMH window manager, run
`python3 examples/rune_native_proof/verify_live_close.py /path/to/counter`
from the repository root. This check compares the executable fingerprint
and caption pixels with the saved run. Use the same fonts and a 24-bit RGB Xvfb display with XTest enabled.
The [sampler](../rune_native_proof/x11_caption.py) times each synthetic
button press and release through the first changed X11 caption readback.
It waits one millisecond between unsuccessful reads. Each result must
match an independent scrot screenshot. This measures client pixels on
the virtual display and includes polling delay. Physical display latency
and compositor timing remain unmeasured.
