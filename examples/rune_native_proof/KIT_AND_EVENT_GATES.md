# Extra Rune Kit and event checks

These checks use the same pinned checkout, patched engine and release environment as
the component proof. The verifiers stage private copies of the Rust host. They
leave the shared native library unchanged. On the 8 GiB VM, run one build at
a time and monitor available memory. Use the VM's supervised build queue when
available. Set `RUNE_SOURCE` to the pinned checkout and `RUSTDOC` to the directory
containing its recorded public `rune.json` and `rune_kit.json`.

## Rune Kit

From this directory, check the candidate set and run the release fixture.

```sh
python3 kit_cases.py --check "$RUSTDOC"
python3 verify_kit.py --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/kit-run.json
```

The generator emits `kit_matrix.jac` from explicit nested control expressions
and state transitions. To regenerate after changing cases, run
`python3 kit_cases.py > kit_matrix.jac`. Each control must lay out in a real
headless Rune frame with a finite keyed centre. State checks exercise pane
constraints, table selection and visibility, zoom, reorder, colour conversion
and scrollbar sizing. The checker validates each candidate against public
method names in the recorded profile. Only a successful release execution
supplies call evidence. Counts from different fixtures overlap.

To reuse the staged host from `verify_exports.py`, copy `kit_matrix.jac` into
that directory and pass `--prepared PATH`. The stage needs the generated
exports and the complete generated `import_smoke.jac`. The verifier compares
the host, lockfile, probe and matrix with the expected inputs before and after
compilation.

## Typed input

```sh
python3 verify_events.py --rune-source "$RUNE_SOURCE" > /tmp/events-run.json
python3 -m unittest test_verify_events test_kit_cases
```

The event fixture uses the smaller component host plus `event_adapter.rs`.
To keep a separate stage for repeat runs, use `--stage-only NEW_DIRECTORY`
then `--prepared NEW_DIRECTORY`. The stage includes the Jac root implementation
and private copies of `event_handlers.jac` and `component_events.jac`.

Create a fresh `EventScope` for each scene. The Jac `EventHandlers` object
connects one root and pending revision to that scope and an error list.
Handlers receive owned snapshots. A key, wheel, magnify or rotate callback
returns 1 to consume its event. The adapter catches handler exceptions in
Jac and records the error. Pointer and wheel coordinates are in Rune points. Paste text is
preserved through embedded NUL and non-ASCII characters.

Wheel handlers receive directional deltas, local coordinates, phase,
modifiers and device flags. Magnify handlers report fractional scale changes
and whether the gesture came from the wheel. Rotate handlers report
counterclockwise degrees. Both report local coordinates and gesture phase.
File-drop handlers receive a snapshot of the accepted paths. Use
`path(index)` for a lossless UTF-8 path and
`display_path(index)` for display text. A non-UTF-8 path has no lossless
string representation, and invalid indices return an empty option.

In a package staged by `stage_runtime.py`, import `EventHandlers` from
`rune_api.event_handlers` and `EventScope`, `MagnifySnapshot`,
`RotateSnapshot` and the other snapshot types from `rune_api.native`.
Bind handlers with `on_wheel`, `on_magnify`,
`on_rotate` or `on_drop_files` before installing the tree.

Install the completed tree through `scope.install(host, tree, token, ack)`.
The scope holds a weak reference to the host's acknowledged scene. A clone
installed on another host cannot dispatch through the original scope. Replacing
or closing the scene invalidates its registrations. `retire()` disables them
early. `retained()` counts registered Rust closures through the last tree
clone. It does not measure the Jac heap.

The fixture uses the synchronous headless `ComponentHost`. Window event wiring,
platform key translation, real system drag and drop, physical devices
and IME candidate behaviour require separate tests.

## Typed variants

```sh
python3 variant_cases.py "$RUSTDOC" --check
python3 -m unittest test_variant_cases
python3 verify_variants.py --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC" > /tmp/variants-run.json
```

The variant gate resolves fifteen enum definitions through public exports,
including the separately named `RuneKitState`. It generates a layout for every
unit variant of each selected definition, rejecting missing or ambiguous types
and variants carrying fields. This includes `OptionAsAlt.None`, a legal Jac
attribute spelling. The generated list also tests control styling, contrast
tokens, text wrapping and motion flags. If the set changes, regenerate with
`python3 variant_cases.py "$RUSTDOC" > variant_matrix.jac`. For a prepared run
copy this Jac file into the same export stage as the Kit gate.

The recorded release in [variant-evidence.json](variant-evidence.json)
checks 95 finite layouts, including 77 unit variants across 15 enums,
and six state assertions. The 97 distinct methods overlap previous gates.
With the original component and Kit checks this adds 61 distinct methods
and brings the three fixtures to 618.

See [direct API checks](DIRECT_API.md) for the runtime, editors, models,
view contexts, input transactions, element values and app configuration.
