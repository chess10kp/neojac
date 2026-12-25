"""The gallery's forms: fields, tables, menus and dialogs."""

import from rune_api.ui { View, run_app }

with entry {
    run_app(
        lambda -> View {
            return Gallery(
                {"inputs": inputs_page, "overlays": overlays_page}, "inputs"
            );
        },
        title="Rune gallery: forms",
        width=1000.0,
        height=720.0,
    );
}
