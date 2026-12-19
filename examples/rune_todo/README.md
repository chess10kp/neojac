# Todo list

A keyed list in JSX: Add, Reverse and Drop first, with per-row state and effects. Each row is its own
component, so it keeps its state when the list is reordered.

`scripts/verify_rune_todo.py` runs the built app under Xvfb: it clicks the buttons with xdotool and checks row
state, layout and the effect log from screenshots.

```sh
xvfb-run -a -s "-screen 0 1280x800x24" python3 scripts/verify_rune_todo.py ./todo
```

It needs `xdotool` and `scrot`. Build steps are in the [library README](../../libraries/rune_api/README.md#build).
