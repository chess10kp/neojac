# Rune Kit layer checks

[The Jac program](overlays_matrix.jac) builds menus, a dialog, a hover
card, a popover, tooltips, selects and a popup list. It keeps each control's
trigger in the tree and checks how many elements Rune Kit appends above it.
An open menu at a point needs an extra anchor. A closed dialog adds nothing.
Opening the same dialog adds a scrim and panel. A disabled select stays
closed even when asked to open.

The [Rust helpers](overlays_adapter.rs) create the owned layer vector and
compose the trigger with a snapshot of its contents. This preserves the
vector for readback. A fixed options slice supplies the select and the
popup list uses integer state. Helper operations, including constructing
those two controls and supplying the first popup item, receive no direct
Jac method credit.

The release gate checks 12 finite keyed layouts and 13 state assertions.
It does not drive input handlers, compare rendered screenshots or exercise
operating system overlay windows. Use the [Linux setup](README.md) with
the pinned Rune checkout and matching public Rustdoc JSON files. Run
from this directory.

```sh
WORK=$(mktemp -d)
python3 -m unittest test_overlays_cases
./bounded_build.sh python3 verify_overlays.py \
    --rune-source "$RUNE_SOURCE" --rustdoc "$DOCS" \
    --binary-out "$WORK/overlays" > "$WORK/overlays-evidence.json"
```

[The Linux release run](overlays-evidence.json) passed all 25 checks and
exercised 119 direct methods in 12 families, including one method on
`rune::El`. See [Rune Kit coverage](KIT_API.md) for the combined count.
