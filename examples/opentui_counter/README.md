# NeoJac + OpenTUI counter

A terminal UI built entirely in Jac with NeoJac's existing Node host and React UI plugin. No
compiler changes, custom plugins, or handwritten JavaScript are needed. React JSX is compiled to
`react/jsx-runtime`, while OpenTUI supplies the terminal renderer and keyboard hook.

## Requirements

- NeoJac 0.6.15 or later
- Node.js (NeoJac bundles Node in built app artifacts)

## Run

From this directory:

```sh
neojac install
neojac run tui
```

Use `k` to increment, `j` to decrement, `r` to reset, and Ctrl+C to exit.

The UI plugin is selected for the Node space in `jac.toml`. The `useKeyboard()` result is assigned
to `_keyboard`; a bare hook call is currently rejected by NeoJac's E1216 unused-value check.

To inspect the generated JSX calls without launching the terminal UI:

```sh
neojac emit-js tui -o /tmp/opentui-js
```
