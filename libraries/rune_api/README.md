# Rune API for Jac

Typed Jac access to [Rune](https://github.com/anomalyco/rune), a Rust UI engine: its element builder,
its Kit widgets, windows, events and services, and a component runtime that keeps state and effects
across renders.

## Layout

- `native/`: the Rust crate Jac imports as `native`. `src/exports.rs` re-exports every public item of
  Rune (`rune` and `rune_kit`): structs, enums, traits, functions, constants and type aliases. Neojac binds
  them, with their methods, so Jac calls Rune's own API and needs no wrapper per item. Owned adapters
  for windows, events, context, services and a readiness reactor sit beside it.
- `surface`: Jac helpers over the exported API, such as `accent`, which makes a colour.
- `__init__.jac`: typed wrappers over `El`: `Col`, `Element`, `Text` and `Pressable`.
- `desktop_driver`, `desktop_asyncio`, `desktop_scheduler`, `event_handlers`: run a component in a
  window, with synchronous input, standard asyncio, or explicitly scheduled jobs.
- `ui`: the components you write a window with, as JSX tags.
- The component runtime itself (state cells, effects, keyed subtrees, jobs, sockets and the
  scheduler) is `stdjac.native_*`, in this repository's `stdjac/`.

## Use

Add the package and its JSX binding by path in `jac.toml`, and select the binding for each space that
shows a window:

```toml
[packages]
rune_api = { path = "../../libraries/rune_api" }
rune_jsx = { path = "../../libraries/rune_jsx" }

[spaces.counter.ui]
plugin = "rune_jsx"
```

A component is a function that returns a `View`, and a capitalised tag calls it. The tags written
inside a tag are its `children`:

```jac
import from stdjac.native_ui { write_cell }
import from rune_api.ui { View, Column, Button, Text, use, run_app }

def Counter(id: str = "") -> View {
    me = use("Counter", id);
    count = me.state("count", 0);
    return <Column>
        <Text content={str(count.read())} />
        <Button text="Add" on_press={lambda { write_cell(count, count.read() + 1); }} />
    </Column>;
}

with entry {
    run_app(lambda -> View { return <Counter />; }, title="Counter");
}
```

| Tag | What it is |
|---|---|
| `Column`, `Row`, `Spacer` | Layout. `Column` can scroll |
| `Text`, `Button`, `Pressable` | Text, a Kit button, and any boxed content that can be pressed |
| `TextBox` | One line of text, with `on_change` and `on_submit` (Enter) |
| `CodeEditor` | A code editor that fills its space |
| `LazyList` | A long list that builds only the rows on screen |

`Style` sets size, spacing, colour, corner radius and type.

- **Redraw.** The screen redraws after every handler, so app data can be ordinary variables.
- **State.** `use(kind, id)` gives a component state, effects and text boxes that live as long as it
  is shown. State holds numbers, text and booleans. Two components of one kind need different ids.
- **Text boxes.** A box is a handle. Make one with `me.text_box(name)`, or with `text_box` for app data,
  and `clone()` it for each closure that reads it.
- **List rows** are built during layout. A row can show and press, but cannot call `use` or hold a
  `TextBox`. `row_id` must give each item the same number every time.

**The binding.** A native space with no `ui` binding reads JSX as HTML markup: a nested child is
`Markup` (E1053), and `key` and `ref` are refused on a tag (E1644). `rune_jsx` makes the
space check each tag against the signature of the component it calls. One nested tag is a `View`,
several are a list, and `Column`, `Row` and `Pressable` take either. A list built in a loop is the
only child: `<Column>{items}</Column>`. A neojac before 0.8.0 does not read the selection, so nested
tags are E1053 there.

The binding supplies no lowercase tags. A binding cannot import stdjac (E2233), and every component
reads the runtime in `stdjac.native_*`, so the components stay functions that a capitalised tag calls.

[rune_chat](../../examples/rune_chat) is a chat client, [rune_ide](../../examples/rune_ide) a small IDE,
[rune_todo](../../examples/rune_todo) a keyed list with per-row state and effects, and
[rune_inbox](../../examples/rune_inbox) a graph of channels and posts that an effect walks.

## The exported API

`exports.rs` is generated, never edited. It comes from Rune's rustdoc JSON, so it lists what Rune
publishes, under the features in `native/Cargo.toml`. A name that two items share gets a prefix, `Rune`
or `RuneKit`, then the module path: `rune_kit::Cell` is `RuneKitCell`, and `rune::el` is `rune_el` because
the crate has its own `el`. The crate's `el` and `text` stand in for Rune's: neojac cannot import those,
since each names a module too (jaseci-labs/neojac#272). Kit widgets take a `Kit` for their theme, as in
`Button.new("Save").build(Kit.neutral(False))`. To refresh the exports after a Rune bump, from `native/`:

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
`Slider::on_change_tx<S>(impl Fn(&mut S, f32, bool, &mut Tx))`. Jac can attach one itself, naming the type
(`on_change_tx[App](...)`; neojac does not infer it, jaseci-labs/neojac#271), but such a handler skips the
runtime's input rule: the window's text boxes read as empty in it, and it does not wake the next redraw. So the
generator writes `native/src/callbacks.rs`: one adapter per such method, with the state fixed to this crate's
`App`, named `<type>_<method>`:

```jac
slider = slider_on_change_tx(Slider.new("vol", 0.2), lambda (value: f32, done: bool) -> int { return 1; });
```

The Jac function gets the handler's arguments without the state and the transaction, and returns an int, as
`on_press` handlers do: it is recorded as the answer, and 1 means "handled" where Rune asks for a bool. Only
arguments Jac can take are passed (numbers, bool, strings, Options of those and exported Rune types), so a
handler with any other argument has no adapter.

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

### Graphs and walks

App data can be a graph, and a walker can be an effect's work. A walk is one synchronous turn: an
`async walker` is E5090. [rune_inbox](../../examples/rune_inbox) keeps its channels and posts as nodes.

- **A handler redraws, an effect does not.** The screen redraws after every handler, so a handler can
  walk the graph and write no cell. An effect runs after its revision commits, so a walk it starts
  changes the graph and redraws nothing. When the walk changed something, write a state cell
  (`write_cell(revision, revision.read() + 1)`): the next revision shows it. Write it only on a change.
  An effect that writes a cell on every commit stops with `effect update limit` after 50 revisions.
- **Cleanup can be a walk.** The cleanup of an old effect runs before the new effect enters, so a walk
  that closes what `enter` opened never closes the new effect's work.
- **A walk cannot publish while a view renders.** `write_cell` then raises `inactive write`. Start
  walks in handlers and effects. A component's body can read the graph with a walk that changes nothing.
- **Effects are synchronous here.** `run_app` starts no scheduler and no asyncio host, so `Hooks` starts
  synchronous effects only. `can with [deps] entry`, how a browser component writes an effect, is E5090
  in a native function.

## Build

The crate builds in place against Rune at a pinned revision, with no patch:

```sh
cd examples/rune_todo
NEOJAC_CARRIED=$CARRIED neojac build --release todo -o todo
```

Until a neojac release carries the `native_*` modules of `stdjac`, `$CARRIED` is a directory whose
`rt/stdjac` links to this repository's `stdjac/`. Set `RUNE_PROBE_XKB_LIB_DIR` to the directory of a
static `libxkbcommon.a` to link it; else the system library is linked.
`CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_LINKER=cc neojac cargo test --lib` in `native/` runs the Rust
tests, linked by the system compiler because neojac's linker does not search the system library
directories. `neojac test native_ui.jac` in `stdjac/` runs the runtime's tests.

Registry distribution is separate work.
