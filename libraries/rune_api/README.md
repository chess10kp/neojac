# Rune API for Jac

Typed Jac access to [Rune](https://github.com/anomalyco/rune), a Rust UI engine: its element builder,
its Kit widgets, windows and text boxes, and components that keep state and effects across renders.

## Layout

- `ui`: what an app imports to write a window: components as JSX tags, their hooks, styles and `run_app`.
- `kit`: generated typed components for Rune Kit builders. See [Kit generation](#kit-generation).
- `events`, `widgets`, `overlays`, `panels`, `inputs`, `media` and `shell`: more components, and the
  window's commands, menus, timers and background work ([below](#more-components)).
- `desktop_driver`: runs a component in a window: submission, acknowledgement and shutdown.
- `native/`: the Rust crate Jac imports as `native`. `src/exports.rs` re-exports public items from
  `rune` and `rune_kit` for the selected features, using Linux as the reference platform. The window
  loop, component scenes and text boxes sit beside it.
- The component runtime (state cells, effects, collections and component identity) is the
  [native_runtime](../native_runtime) library.

## Use

Add this library and its JSX binding by path in `jac.toml`, then select the binding for each space that
shows a window:

```toml
[packages]
rune_api = { path = "../../libraries/rune_api" }
rune = { path = "../../abstractions/ui/rune" }

[spaces.counter.ui]
plugin = "rune"
```

A component is a function that returns a `View`, and a capitalised tag calls it. The tags written
inside a tag are its `children`. In `main.jac`:

```jac
"""A counter in a window."""

import from rune_api.ui { View, Column, Button, Text, use, run_app }

def Counter(id: str = "") -> View;

with entry {
    run_app(lambda -> View { return <Counter />; }, title="Counter");
}
```

and in `impl/main.impl.jac`:

```jac
impl Counter(id: str = "") -> View {
    with use("Counter", id) as me {
        count = me.state("count", 0);
        return <Column>
            <Text content={str(count.read())} />
            <Button text="Add" on_press={lambda { count.write(count.read() + 1); }} />
        </Column>;
    }
}
```

| Tag | What it is |
|---|---|
| `Column`, `Row`, `Spacer` | Layout. `Column` can scroll |
| `Text`, `Button`, `Pressable` | Text, a Kit button, and any boxed content that can be pressed |
| `TextBox` | One line of text, with `on_change` and `on_submit` (Enter) |
| `CodeEditor` | A code editor that fills its space |
| `LazyList` | A long list that builds only the rows on screen |
| `Sidebar`, `SidebarItem`, `SidebarSection` | A Kit sidebar with a title and footer, its selectable rows (with a badge or an indent), and a collapsible group of them |

`Style` sets size, spacing, colour, corner radius and type. What it leaves unset stays as the element
has it; a `size` or `weight` alone takes the other from the theme. Rune's own values, such as `oklch`
for a colour, are imported from `rune_api.native`.

**Theme.** `run_app` takes a Rune `Kit`, which themes the widgets, the text no style colours, and the
page behind the components. It is dark by default; `run_app(..., kit=Kit.neutral(False))` is light,
with `Kit` imported from `rune_api.native`.

- **Redraw.** The screen redraws after every handler, so app data can be ordinary variables.
- **Components.** `with use(kind, id) as me` gives a component its hooks. It is known by its kind and
  `id`, or with no `id` by its order among the components of its kind, within the component that builds
  it: give an `id` to one that can move, such as a row of a list that is reordered.
- **Hooks.** `me.state` holds a number, text or a boolean. `me.list_state` and `me.map_state` hold a list
  or a map of one of these, given a sample of it, as in `me.list_state("order", "", ["a", "b"])`. Each is
  read with `read` and set with `write`; a list also has `append`, a map `put`. A hook is known by its
  name and lives while each render asks for it, so a component may ask for different names each time.
- **Effects.** `me.effect(name, deps, enter)` runs `enter` once its revision commits, and again when
  `deps` change. `enter` returns a cleanup, or nothing. `me.layout_effect` waits until the revision is
  on screen.
- **Text boxes.** `me.text_box(name, initial)` is a handle to a box. Read it with `text_of`, set it with
  `set_text`. For a box per item, ask for each item's box on every render, as rune_chat does for its
  channels.
- **Rows** of a `LazyList` are built during layout, so a row cannot call `use`, and `row_id` must give
  each item the same number every time. A list row, a pressable and a sidebar can show and press, but
  cannot hold a `TextBox`, a `CodeEditor` or a `LazyList`.

**The binding.** A native space with no `ui` binding reads JSX as HTML markup: a nested child is
`Markup` (E1053), and `key` and `ref` are refused on a tag (E1644). The
[rune](../../abstractions/ui/rune) binding makes the space check each tag against the signature of the
component it calls. One nested tag is a `View`, several are a list, and `Column`, `Row`, `Pressable`
and the sidebar's components take either. A list built in a loop is the only child:
`<Column>{items}</Column>`. A neojac before 0.8.0 does not read the selection, so nested tags are E1053
there.

The binding supplies no lowercase tags: the components are capitalised tags that call functions.

[rune_chat](../../examples/rune_chat) is a chat client, [rune_ide](../../examples/rune_ide) a small IDE,
[rune_todo](../../examples/rune_todo) a keyed list with per-row state and effects, and
[rune_inbox](../../examples/rune_inbox) a graph of channels and posts that an effect walks.

A tour of everything below, one page per module, is
[rune_gallery](../../examples/rune_gallery): three apps, `basics`, `forms` and `views`, so that each
builds in less memory.

## More components

Each family is its own module; import what you use, as in
`import from rune_api.widgets { Slider }`. Like the tags above, a control shows the value you pass
and tells a handler, which writes your state. A control that keeps state of its own, such as a field's
text, a table's selection or a zoom, takes a handle made once inside `with use(..) as me`
(`number_state(me, ..)`, `use_nav(me, ..)`), and you read it back through that handle.

| Module | Components |
|---|---|
| `events` | `Region`: a box with typed handlers for hover, keys, focus, wheel, scroll, pointer drag, dropped files, context menu, double and long press, mount and layout |
| `widgets` | `Icon`, `SvgIcon`, `Badge`, `Note`, `Divider`, `Callout`, `Progress`, `ProgressCircle`, `Spinner`, `Loader`, `Skeleton`, `RollingText`, `Keybind`, `Link`, `IconButton`, `Toggle`, `Checkbox`, `Switch`, `RadioGroup`, `SegmentedControl`, `Tabs`, `Slider`, `RangeSlider`, `Field`, `ColorPicker`, `CopyButton`, `WheelPicker`, `DateWheel`, `TimeWheel`, `TabStrip` |
| `overlays` | `Menu`, `ContextMenu`, `Menubar`, `Popover`, `Tooltip`, `HoverCard`, `Dialog`, `AlertDialog`, `Select`, `PopupList`, `ToastRegion`, `Drawer`, `Sheet`. Pass `open`, and set it back in the dismiss handler |
| `panels` | `Card`, `ListRow`, `KitList`, `Accordion`, `Collapsible`, `DescriptionList`, `BarChart`, `LineChart`, `Page`, `Toolbar`, `WindowTitlebar`, `MasterDetail`, `ScrollOverflow`, `ScrollArea`, `SplitPane`, `SplitView`, `SortableList`, `Dock`, `DockPreview`, `NavigationStack`, `SwipeRow`, `Canvas`, `ZoomCanvas`, `NodeGraph`, `Timeline`, `LineNumberGutter`, `LogView` |
| `inputs` | `PasswordField`, `TextField`, `TextArea`, `NumberField`, `DateField`, `TimeField`, `DateTimeField`, `DatePicker`, `FindBar`, `NumberPad`, `Combobox`, `ShortcutRecorder`, `Table`, `Tree`, `EditableGrid` |
| `media` | `Image`, `Lottie`, `ImagePane`, `ImageStage`, `Preview`, `PreviewFrame`, `MediaViewer`, `Markdown` (with mermaid and math), `CodeBlock`, `AnsiText`, `Diff`, `PdfPage`, `Video`, `Audio`, `Accessible` |

`Button` also takes `variant`, `disabled` and `icon`, `TextBox` a `placeholder`, `disabled` and
`secret`, and `CodeEditor` a `language` to highlight. `TextBox`, `TextArea` and `CodeEditor` mark
misspelled words with `spellcheck=True`, using the system's dictionaries (Hunspell's on Linux).

A component that keeps state or draws above the window needs a window scene: it cannot sit inside a
`Pressable`, a list row or a sidebar. Of `media`, only `Markdown`, `CodeBlock`, `AnsiText` and
`Accessible` can.

### The window

`shell` is what a handler or effect asks of the window:

- **Commands:** `quit_app`, `focus`, `blur`, `scroll_into_view`, `scroll_to`, `scroll_to_bottom`,
  `open_url`, `set_title`, `minimize`, `toggle_maximized`, `set_full_screen`, `resize`,
  `size_limits`, `close_window`, `focus_window`, `copy_text` and `announce` (to a screen reader).
- **Answers:** `read_clipboard`, `popup_menu`, `open_files`, `open_folder` and `save_file` take `me`
  and a handler for what was read or picked.
- **App options**, before `run_app` or from an effect: `min_size`, `app_menu`, `global_shortcut` and
  `tray`. `on_menu`, `on_shortcut`, `on_tray`, `on_open_url`, `on_open_files`, `on_app_key` and
  `on_app_error` hear them. An accelerator is written as `mod+shift+h`, where `mod` is Cmd on macOS
  and Ctrl elsewhere. On Linux and Windows, links and files opened by a later launch reach the
  running app once it has called `single_instance(id)` (from `rune_api.native`) before `run_app`.
- **Timers:** `after(me, name, seconds, run)` and `every(..)` stop when the component unmounts.
- **Background work:** `run_background(me, work, done)`, or `use_background(me, name, deps, work,
  done)` as a hook. `work` runs on a `flow` thread and the window wakes when it finishes; it returns
  `any`, because neojac 0.8.3 loses a generic `flow` result (jaseci-labs/neojac#371).
- **Another window:** `Window(key, title, children, on_close=..)` is open while the view renders it.

On Linux Rune draws pop-up menus inside the window, and the app menu as a bar atop it where no
global menu shows one; macOS and Windows show their own. Video and audio play through GStreamer on
Linux (installed separately), AVFoundation on macOS (no Ogg or WebM sound) and Media Foundation on
Windows. `PdfPage` renders on macOS only.

## The exported API

`exports.rs` is generated, never edited. It comes from Rune's rustdoc JSON, so it lists what Rune
publishes, under the features in `native/Cargo.toml`. A name that two items share gets a prefix, `Rune`
or `RuneKit`, then the module path: `rune_kit::Cell` is `RuneKitCell`, and `rune::el` is `rune_el`. The
root's `el` and `text` are Rune's functions, re-exported by their own paths, because `rune::el` and
`rune::text` each name a module too and neojac cannot import such a name (jaseci-labs/neojac#272). Kit
widgets take a `Kit` for their theme, as in
`Button.new("Save").build(Kit.neutral(False))`. To refresh the exports after a Rune bump, from the
repository's root:

```sh
neojac python -I scripts/gen_rune_exports.py                  # add --check to only compare
(cd libraries/rune_api/native && neojac cargo check --release --lib)   # the exports must hold in a release build
```

The generator documents everything the crate depends on, with the features of its manifest, for Linux,
macOS and Windows, and reads the JSON of Rune's internal crates too, because Rune re-exports whole modules
of them, by glob and by name. Linux's JSON decides what is exported; an item another platform lacks, such
as `rune::wgpu::vulkan`, is kept by a `cfg` to the platforms that have it.

The JSON comes from a debug build, so the release check catches an item Rune builds only in debug. Add its
module to `DEBUG_ONLY` in the generator (`rewind` is there today).

### Kit generation

`gen_rune_exports.py` also generates [kit.jac](kit.jac), its implementations and the Kit wires in
`archwire.jac`. Use these components to access the native builder without replacing the higher-level
controls in `widgets`, `inputs` or `overlays`.

```jac
import from rune_api.kit { KitBadge }
import from rune_api.ui { View }

def Status -> View {
    return <KitBadge label="Ready" id="status" />;
}
```

The generator uses Kit builders available on all three targets. `KitHeadless*` names the
headless primitives separately from themed controls. A builder that draws into the overlay
layer runs during the window's scene pass via `native/src/kit_layers.rs`; place it in a scene
container such as `Column`, not inside a control that only accepts an element.
Simple `new` arguments become typed properties. `configure` takes
the builder and returns the configured builder. For complex constructors, pass `factory` instead:
it makes a fresh builder each time the view renders. For native values borrowed by `build`,
such as `KitTreeItem`'s row and tree style, supply zero-argument functions that return those
values at render time. Neither form manages application state.

The stateful headless tags take a persistent `state` handle. Make it once with
`input_combobox()` for `KitHeadlessCombobox`, `graph_state()` for `KitHeadlessNodeGraph`
or `KitHeadlessErasedNodeGraph`, and `input_shortcut("")` for `KitHeadlessShortcutRecorder`.
Use the matching handle: `StateId` does not encode the widget type. Pass graph viewport
dimensions as `width` and `height`.

Kit generates optional renderer props from builder setters that store `Fn(...) -> El + 'static`.
The setter must be available with the same supported signature on all targets. Renderers take
primitive values, enums or read-only references to exported native records and return a Jac `View`.
Inline lambdas infer their parameters and result from the prop, so `render_chip={lambda (st) {
return <KitBadge label={str(st.label)} />; }}` needs no state import. For explicit annotations,
import the state from `rune_api.native`. Use the builder directly for `El` transformations.

`KitHeadlessCombobox` takes selected option IDs in `selected`. Its `render_option` and `render_chip`
callbacks take `&ComboboxOptionState` and `&ComboboxChipState` respectively and return a `View`.
Use JSX for these views and for `KitHeadlessShortcutRecorder`'s `content`. The view must render to
one element without a scene or hooks. Capture values before entering the renderer. `configure`
runs last, so it can override a renderer. See the basket on the gallery's Widgets page.

[coverage.json](coverage.json) records the pinned features, per-platform counts, generated
component names, skipped builders with reasons, and the fingerprint of the rustdoc inventory before probing.
`--check` fails if these or the generated sources drift. The full inventory is written even in
check mode to `native/target/rune-api.json` (override with `--report PATH`), and published as
the `rune-api` CI artifact. To inspect it from this directory:

```sh
jq '.counts.linux.crates.rune_kit' native/target/rune-api.json
jq '.access.linux.totals' native/target/rune-api.json
jq '.access.linux.candidates["rune_el::el::El::drag_preview"]' native/target/rune-api.json
jq '.skipped_builder_routes' coverage.json
jq '.coverage.linux.total.callback_gaps' coverage.json
jq -r '.items[] | .key as $type | .members[] | .callback_gaps.linux as $gap |
  select($gap.reason == "unsupported_callback_argument") |
  [$type, .name, $gap.detail] | @tsv' native/target/rune-api.json
jq -r '.items[] | select(.platforms.windows.exported == false) | .key' native/target/rune-api.json
```

The Linux Rune check adds `--probe` to `scripts/gen_rune_exports.py --check`. It asks `neojac check`
to type-check generated calls against this checkout. Use `--probe-only rune_el::el::El::drag_preview`
instead to check one canonical key. Repeat the option for several keys. Probes do not open a window.

Under `access.<os>.candidates`, `direct` means the call type-checked, not that the event fired.
`generated_adapter` and `handwritten_adapter` identify a route through Rust, not a successful Jac
check. A direct call can still have an `adapter` or `route`; prefer it for input delivery.
`unsupported` requires a compiler diagnostic for an unsupported representation. Other failures and
unprobed signatures without a known route are `unverified`. Compiler evidence does not affect drift.

An export is a Rust re-export, not proof that Jac accepts every signature. Counts use canonical
items, not aliases; the two crates can expose the same item. A callback candidate is a signature
with a function pointer or `Fn`-family bound, not necessarily a handler that needs an adapter.
For each candidate without a generated adapter, the inventory gives the first reason the
generator stopped. Look under `members[].callback_gaps.<os>` for methods and
`platforms.<os>.callback_gap` for free functions. `detail` identifies the type or bound when
available. `callback_roles` groups gaps by the callback's purpose. For example,
`unsupported_type_generics` names the receiver's parameters; a callback on that type
may still be a synchronous operation rather than an event.

For virtual lists, `el_virtual_rows` and `el_virtual_row_labels` take callbacks of the row index.
Return `owned_string(key)` as `String` from `std.string` for keys and labels. The row builder returns
an `El`. `el_accepts_extensions` takes a `Vec[String]`, and `table_on_column_resize_end` delivers
a `Vec[ColumnWidth]` with owned `column` names and `width` values.

Component counts cover generated tags only. `skipped_builder_routes` separates builders with a
known handwritten control from `headless` primitives and `unmapped` builders. The handwritten
list maps canonical Rust paths to Jac controls, not every builder option. A headless primitive
is not counted as a missing Kit control just because it shares a name with one.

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

Event handlers receive the arguments without the state and transaction. They return an int:
1 means "handled" where Rune asks for a bool. A provider such as `on_input_copy` instead
returns an optional value. Sequences arrive as owned vectors, ranges as a pair of bounds
in a vector. Borrowed values are copied only when the conversion can preserve ownership.

Edit lenses take handles, not callbacks. Pass the `EditorId` from `text_box` to
`text_input_on_edit` to edit the same draft that `box_text` reads. For other edit states
use `EditSlot<T>` with the matching native state. `replace` returns the previous value;
`snapshot` is available for cloneable states. Rune borrows the stored state only during
the edit. No Jac function has to return a Rust reference.

## Effects and input

The runtime has two phases. Jac renders the components into staged frames, then commits them: the
cleanups of removed effects run, then the `enter` of new ones. A revision commits when Jac
publishes it to Rune, in Rune's `poll` callback. So effects start without waiting for the screen,
and a hidden window's effects run. Every effect of a commit runs; the first exception one raised then
closes the window and comes out of `run_app`.

- A layout effect suits code that reads layout, focuses or scrolls: Rune tells Jac which revision it
  shows, as an empty marker element keyed by the revision mounts, and a hidden window starts them when
  it is shown.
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
  (`revision.write(revision.read() + 1)`): the next revision shows it. Write it only on a change.
  An effect or layout effect that writes a cell on every revision stops with `effect update limit` after 50.
- **Cleanup can be a walk.** The cleanup of an old effect runs before the new effect enters, so a walk
  that closes what `enter` opened never closes the new effect's work.
- **A walk cannot publish while a view renders.** A cell's `write` then raises `inactive write`. Start
  walks in handlers and effects. A component's body can read the graph with a walk that changes nothing.
- **Effects are synchronous.** An effect runs to its end when its revision commits; `shell`'s
  `use_background` runs longer work on a `flow` thread. `can with [deps] entry`, how a browser
  component writes an effect, is E5090 in a native function.

## Build

The crate builds in place against Rune at a pinned revision, with no patch:

```sh
cd examples/rune_todo
neojac build --release todo -o todo
```

On macOS, name the Xcode SDK, whose frameworks (Metal, QuartzCore and others) neojac's own stubs do not
cover: `SDKROOT=$(xcrun --show-sdk-path) neojac build --release todo -o todo`. A build for macOS from
another platform, with no SDK, fails to link.

## Check an app with no display

A debug build takes Rune's agent flags, so an app runs headless: `./todo --tree tree.json` writes every
element with its id, text and rectangle, `--snap shot.png` draws it, and `--script steps.json` taps and
types by element id. A release build takes none of them.

```sh
neojac build todo -o todo
./todo --tree tree.json --snap shot.png
```

`scripts/verify_rune_windows.py` drives the examples this way and checks what they show and print,
the gallery one page at a time (`scripts/rune_gallery/<app>/<page>.py`).

## Tests

`neojac test` here runs this library's Jac tests, `neojac cargo test --lib` in `native/` the Rust
tests, and `neojac test` in `../native_runtime` the runtime's. The release check leaves out what
compiles Rune, for its cost; the Rune check workflow runs that, with
`neojac python -I scripts/check.py --rune`.

Registry distribution is separate work.
