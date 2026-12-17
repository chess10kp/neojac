# Reactive NeoJac + native OpenTUI

A terminal UI library written in native Jac, on the OpenTUI 0.9.18 C ABI. No compiler changes,
preprocessor, JavaScript or C wrapper. Linux x86-64 (glibc), NeoJac 0.6.16.

```sh
sh build.sh        # fetches and verifies OpenTUI, builds ./counter and ./demo
./counter          # k/j count, d detail, r reset, q quit
./demo             # to-do list; Ctrl+O shows its keys
python3 test.py && python3 test_demo.py
```

Keep `ot/libopentui.so` at that path relative to the executables. `ot/opentui.h` is committed, unchanged from
`@opentui/core-linux-x64` 0.9.18 (MIT), so that `neojac check` works without a download; `build.sh`
fetches the library.

## API (`tui.jac`)

| Element | Attributes |
|---|---|
| `Box` | `direction` (`"column"`, `"row"`), `border`, `padding`, `gap`, `width`, `height`, `grow`, `color`, `id` |
| `Row` | `gap`, `grow`, `id` |
| `Text` | `color`, `width`, `grow`, `id` |
| `Input` | `model` (a `Signal[str]`), `placeholder`, `width`, `on_submit`, `id` |
| `Button` | `label`, `on_press`, `id` |
| `Live` | `view`, `grow`, `on_mount`, `on_cleanup`, `id` |

Colors are `white gray red green yellow blue magenta cyan` or `#rrggbb`.

- `Signal[T](x)`: read and write `.value`. After changing a list or dict in place, call `.touch()`.
- `run(view, on_key, tick=seconds, on_tick=fn)`, `quit()`, `stats()`.
- Tab and Shift+Tab move focus. Ctrl+C always quits. `on_key` gets the keys no widget used:
  a character, or `enter esc up down left right home end delete backspace pageup pagedown ctrl+x`.

## How updates work

- `<Live view={F} />` is an update boundary. A signal write re-runs only the boundaries that read
  it. A plain component call (`<F />`) belongs to the boundary around it.
- An `Input` watches its own signal, so typing re-runs no component.
- The tree on screen is retained. Nodes are matched by `id`, then by identical content, then by
  order among the same kind; give list rows an `id`.
- The screen follows the terminal size.

## Limits

- State is an explicit `Signal`. Function-local `has count: int = 0` is not possible from a library:
  NeoJac refuses `has` in a native function (E5090), so it needs a compiler change.
- One terminal root per program. No mouse, scrolling or multi-line editing.
- `run` blocks: work in a key handler or `on_tick` stalls the screen until it returns.
- Cursor movement is per code point, so multi-scalar graphemes (some emoji) take several presses.
