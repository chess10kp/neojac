"""The gallery's basics: element events, value controls and the window."""

import from rune_api.ui { View, run_app }

with entry {
    run_app(
        lambda -> View {
            return Gallery(
                {"events": events_page, "widgets": widgets_page, "shell": shell_page},
                "widgets",
            );
        },
        title="Rune gallery: basics",
        width=1000.0,
        height=720.0,
    );
}
