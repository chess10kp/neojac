# Rune API for Jac

Typed Jac access to [Rune](https://github.com/anomalyco/rune), a Rust UI engine: its element builder,
its Kit widgets, windows, events and services, and a component runtime that keeps state and effects
across renders.

## Layout

- `native/`: the Rust crate Jac imports as `native`. It re-exports Rune's public types
  (`src/exports.rs`) and adds owned adapters for windows, events, context, shortcuts, services
  and a readiness reactor.
- `__init__.jac`: typed wrappers over `El`: `Col`, `Element`, `Text` and `Pressable`.
- `desktop_driver`, `desktop_asyncio`, `desktop_scheduler`, `event_handlers`: run a component in a
  window, with synchronous input, standard asyncio, or explicitly scheduled jobs.
- `markup`, `markup_tree`: read the `Markup` a native JSX element writes into Rune elements.
- The component runtime itself (state cells, effects, keyed subtrees, jobs, sockets and the
  scheduler) is `stdjac.native_*`, in this repository's `stdjac/`.

## Use

Add the package by path in `jac.toml` and import the runtime from `stdjac`:

```toml
[packages]
rune_api = { path = "../../libraries/rune_api" }
```

```jac
import from rune_api { Col, Text }
import from stdjac.native_ui { component, state_cell, write_cell }
```

[examples/rune_todo](../../examples/rune_todo) is a complete app: a keyed list in JSX with per-row state
and effects.

## Build

The runtime needs one change to Rune, the view-outcome hook in
`native/rune-view-outcomes.patch`: Rune reports whether each view pass was committed, applied or
discarded, so an effect starts only for a render that landed. A Cargo git dependency cannot carry a
patch, so `native/prepare_engine.py` applies it to a cached clone of Rune and stages a copy of the
library and an app against it:

```sh
python3 libraries/rune_api/native/prepare_engine.py --cache $CACHE stage $RUNE_CHECKOUT examples/rune_todo $OUT
cd $OUT/examples/rune_todo
NEOJAC_CARRIED=$CARRIED RUNE_PROBE_XKB_LIB_DIR=$XKB neojac build --release todo -o todo
```

`$CARRIED` is a directory whose `rt/stdjac` links to this repository's `stdjac/`, until a neojac
release carries the `native_*` modules. `$XKB` is the directory of a static `libxkbcommon.a`. Run
`python3 libraries/rune_api/native/prepare_engine.py --cache $CACHE test $RUNE_CHECKOUT` to run the
view-pass tests against the patched engine.

The markup reader is interim. It reads the HTML text a native JSX element writes, because the compiler does
not yet lower native JSX to Rune elements. It goes when the compiler does that. Registry distribution is
separate work.
