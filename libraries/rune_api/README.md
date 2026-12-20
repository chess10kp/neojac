# Rune API for Jac

Typed Jac access to [Rune](https://github.com/anomalyco/rune), a Rust UI engine: its element builder,
its Kit widgets, windows, events and services, and a component runtime that keeps state and effects
across renders.

## Layout

- `native/`: the Rust crate Jac imports as `native`. `src/exports.rs` re-exports every public item of
  Rune (`rune` and `rune_kit`): structs, enums, traits, functions, constants and type aliases. Neojac binds
  them, with their methods, so Jac calls Rune's own API and needs no wrapper per item. Owned adapters
  for windows, events, context, shortcuts, services and a readiness reactor sit beside it.
- `surface`: Jac helpers over the exported API, such as `accent`, which makes a colour.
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

## The exported API

`exports.rs` is generated, never edited. It comes from Rune's rustdoc JSON, so it lists what Rune
publishes, under the features in `native/Cargo.toml`. A name that two items share gets a prefix, `Rune`
or `RuneKit`, then the module path: `rune_kit::Cell` is `RuneKitCell`, and `rune::col` is `rune_col` because
the crate has its own `col`. To refresh it after a Rune bump, from `native/`:

```sh
RUSTC_BOOTSTRAP=1 RUSTDOCFLAGS="-Z unstable-options --output-format json" neojac cargo doc --lib --keep-going
python3 scripts/gen_rune_exports.py --doc target/doc          # add --check to only compare
neojac cargo check --release --lib                            # the exports must hold in a release build
```

The first command documents the crate and everything it depends on with the features of its manifest. The generator
reads the JSON of Rune's internal crates too, because Rune re-exports whole modules of them with globs.

The JSON comes from a debug build, so the release check catches an item Rune builds only in debug. Add its
module to `DEBUG_ONLY` in the generator (`rewind` is there today).

### Handlers

Rune's builders take handlers generic over the application state, such as
`Slider::on_change_tx<S>(impl Fn(&mut S, f32, bool, &mut Tx))`, and Jac cannot bind a method with a type
parameter of its own. The generator also writes `native/src/callbacks.rs`: one adapter per such method, with
the state fixed to this crate's `App`, named `<type>_<method>`:

```jac
slider = slider_on_change_tx(Slider.new("vol", 0.2), lambda (value: f32, done: bool) -> int { return 1; });
```

The Jac function gets the handler's arguments without the state and the transaction, and returns an int, as
`on_press` handlers do: it is recorded as the answer, and 1 means "handled" where Rune asks for a bool. Only
arguments Jac can take are passed (numbers, bool, strings, Options of those and exported Rune types), so a
handler with any other argument has no adapter.

Known limit: the compiler fails on a struct with 64 or more public fields (jaseci-labs/neojac#348),
and Rune's `Kit` holds one (its `Palette` has 68), so Jac cannot name `Kit` or `Palette`. `KitHandle` holds
a `Kit` in a private field and hands out `&Kit` to the builders, so widgets work without naming it:

```jac
handle = KitHandle.neutral(False);
el = Button.new("Save").build(handle.kit());
```

Remove `KitHandle` when the compiler can bind `Kit`.

## Effects and input

The runtime has two phases. Jac renders the components into staged frames, then commits them: the
cleanups of removed effects run, then the `enter` of new ones. A revision commits when Jac
publishes it to Rune, in Rune's `poll` callback. So effects start without waiting for the screen,
and a hidden window's effects run.

- `effect` starts when its revision commits.
- `layout_effect` starts when its revision is on screen, for code that reads layout, focuses or scrolls.
  Rune tells Jac which revision it shows: an empty marker element keyed by the revision mounts, and
  `mark_shown` runs. A hidden window starts its layout effects when it is shown.
- A handler of the shown revision and of the newest one both run, so a click is not lost while a new
  revision lands. A write to a cell of a removed component does nothing.
- A visible window shows a revision before Jac renders the next, so it renders at most once per frame.
  A hidden window keeps polling, because its effects live in components that render.

## Build

The crate builds in place against Rune at a pinned revision, with no patch:

```sh
cd examples/rune_todo
NEOJAC_CARRIED=$CARRIED neojac build --release todo -o todo
```

Until a neojac release carries the `native_*` modules of `stdjac`, `$CARRIED` is a directory whose
`rt/stdjac` links to this repository's `stdjac/`. Set `RUNE_PROBE_XKB_LIB_DIR` to the directory of a
static `libxkbcommon.a` to link it; else the system library is linked.
`cargo test --lib` in `native/` runs the Rust tests. `neojac test native_ui.jac` in `stdjac/` runs the
runtime's tests.

The markup reader is interim. It reads the HTML text a native JSX element writes, because the compiler does
not yet lower native JSX to Rune elements. It goes when the compiler does that. Registry distribution is
separate work.
