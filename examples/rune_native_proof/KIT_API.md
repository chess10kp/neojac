# Rune Kit controls from Jac

The [base control and event checks](KIT_AND_EVENT_GATES.md) cover common
builders and callback dispatch. These additional headless fixtures exercise
layer composition, editor chrome, virtual views and navigation. Each one
ran through neojac 0.6.7 in Linux x86-64 release mode using a private copy
of the native host, the generated exports and a small Rust helper module.

| Fixture | Recorded run | Direct methods | Families | Layouts | Other assertions |
| --- | --- | ---: | ---: | ---: | ---: |
| [Menus, dialogs and choices](OVERLAYS.md) | [Evidence](overlays-evidence.json) | 119 | 12 | 12 | 13 |
| [Tabs, commands and data views](WORKSPACE.md) | [Evidence](workspace-evidence.json) | 114 | 21 | 14 | 17 |

In the [layer fixture](overlays_matrix.jac), Jac passes a mutable vector
of elements to Rune Kit. A helper reads its length after construction.
Opening a dialog adds a scrim and panel. A disabled select contributes
no layers, even when asked to open. Layout checks require finite coordinates
for a keyed element. They do not measure pixel fidelity, run input callbacks
or create desktop overlay windows.
