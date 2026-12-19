# Native host checks on Linux

The [native suite](verify_native_suite.py) reuses the Rune and Rune Kit
libraries of a completed Linux release build. It compiles the host with the
same Rust compiler and the additional adapter tests. The host includes the
event, context, async window and benchmark adapters for Rust type checking.

Use `neojac store` to locate the compiler cache. Use the actual `--extern rune`,
`--extern rune_kit`, and `--sysroot` paths from the generated Rust compiler
invocation. The XKB directory contains the static archive used for the build.
From this directory run the following command.

```sh
python3 verify_native_suite.py --window --store "$STORE" --rune "$RUNE_RLIB" \
    --rune-kit "$KIT_RLIB" --sysroot "$SYSROOT" --xkb "$RUNE_PROBE_XKB_LIB_DIR"
```

[The saved result](native-suite-evidence.json) identifies the two libraries
by digest. It covers 11 view and editor tests, seven reactor tests, three
window configuration tests, three typed input tests, three multi-reader
tests, three window service tests, an editor snapshot test, one headless
controls test, three chord tests and three context tests. The dependency hashes identify cached
artifacts. Establish
source provenance separately with the pinned package build. This test never
compiles Jac. With `--window`, the verifier also runs the
[native X11 fixture](native_window_smoke.rs) three times. The recorded
runs each committed three views in five polls. The private display
gate rejects more than fourteen polls, which would indicate excessive
activity during this short, otherwise idle scenario.

## Context and transactions

[The Rust adapter](context_adapter.rs) owns a Rune runtime. The view and
input callbacks have separate permissions. Jac can keep an owned copy of
environment data, including the theme and accessibility preferences. It
can submit one element and a foreground override through its current view
scope. Input handlers can request focus or a title change. Rust applies
the requests after a successful return. A callback reports success with 1.
An unsuccessful input discards its pending commands. A failed view retires
the host. An escaped scope holds a weak reference to its original invocation,
so another render or event cannot reactivate it. Close the host to release
its retained closures.

To test the Jac boundary use
`./bounded_build.sh python3 verify_context.py --rune-source "$RUNE_SOURCE"`.
The [fixture](component_context.jac) switches the system theme, contrast
and reduced motion settings, reads earlier snapshots and dispatches two
presses into a focusable Rune tree. See the [release result](context-evidence.json).

## Native async window

Run the following command with Xvfb, xdotool and the native Linux link
environment available.

```sh
./bounded_build.sh xvfb-run -a python3 verify_async_window.py --rune-source "$RUNE_SOURCE"
```

[The window example](async_window.jac) uses public Jac loop APIs. It explicitly
tracks one timer and one socket read. Rune wakes for the requested deadline.
The [worker](REACTOR.md) tells the UI thread when the watched descriptor
is ready. Jac consumes the byte on the UI thread. The test waits for an
acknowledgement before sending the byte, verifies a visible X11 window and
records the number of polls while waiting. A successful trace requires three
acknowledged installations. The bridge cannot yet infer all outstanding
timers or descriptor changes from an arbitrary asyncio application.

## Measuring headless work

```sh
./bounded_build.sh python3 verify_bench.py --rune-source "$RUNE_SOURCE"
```

The [Rust](bench_host.rs) and [Jac](bench_host.jac) cases run in one release
executable, in fresh processes with alternating order. Each uses the same
host to install a counter, click it through Rune and install the next view.
A second workload reverses the order of 250 keyed labels each time.

The first commit includes host setup and excludes process startup. Later
phase measurements report medians, excluding the initial and terminal samples.
Click-to-commit measures elapsed time between successive installations,
including the click and sample bookkeeping. It excludes pixel presentation.
The Rust reference uses a shared counter and the Jac implementation uses
component frames and transaction checks. Peak RSS covers the whole process.
These measurements cannot isolate binding overhead or count allocations.

[Results on AMD EPYC](bench-evidence.json) use a single CPU. Each cell
is the median of four processes in microseconds. The small counter used
200 updates and the larger tree used 50.

| Extra rows | Implementation | First commit | Build | Dispatch | Install | Click to commit |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 0 | Rust | 491.12 | 0.14 | 8.11 | 14.92 | 23.21 |
| 0 | Jac | 543.40 | 1.96 | 8.77 | 16.56 | 27.35 |
| 250 | Rust | 2290.44 | 21.85 | 161.93 | 256.27 | 440.84 |
| 250 | Jac | 2476.51 | 78.31 | 163.60 | 259.10 | 502.01 |

The larger tree spent about 56 µs more building the Jac view. Dispatch
and install medians each differed by less than 3 µs. The medians describe
this VM and workload. They are unsuitable as absolute thresholds on other
machines.

## Headless controls

The [generated adapter](runtime_controls.rs) adds 84 methods to ComponentHost.
They cover viewport and environment changes, focus and pointer input,
wheel events, font selection, accessibility output and frame progression.
A mutator returns false for invalid parameters, a closed host or a recursive
call. Its success indicates delivery to Rune. Queries return Rust options,
so check `.is_some()` before `.unwrap()`. Supply an owned copy when keeping
data from a query. Use `step_frame(seconds)` to advance after a group of
input events. The Rust and [Jac release](controls-evidence.json) fixtures share the
same 93 checks plus an initial installation. These adapters are tracked separately from direct calls.

```sh
python3 runtime_controls.py --check
python3 -m unittest test_runtime_controls
./bounded_build.sh python3 verify_controls.py --rune-source "$RUNE_SOURCE"
```

## Allocation requests

On x86-64 glibc Linux, keep the executable from `verify_bench.py --binary-out PATH`.
Run `python3 verify_allocations.py PATH --benchmark FILE` with that run's
JSON. The [allocation probe](allocation_probe.c) is loaded only into the
benchmark subprocess. It counts successful calls to malloc, calloc, realloc
and posix_memalign through glibc. Each realloc contributes its full requested
size. Other allocators and private libc calls may bypass the counters.

[Allocation evidence](allocation-evidence.json) includes three runs at
each length. Subtract the median for two updates from the median for the
full workload and divide by the number of additional updates. This reduces
startup effects but still includes data collection, output and teardown.
The counts estimate allocation traffic. They cannot establish retained
memory or detect leaks.

| Rows | Implementation | Requests per update | Requested bytes per update |
| ---: | --- | ---: | ---: |
| 0 | Rust | 79.5 | 12,179 |
| 0 | Jac | 85.5 | 13,618 |
| 250 | Rust | 2,326.8 | 498,264 |
| 250 | Jac | 3,082.7 | 639,219 |
