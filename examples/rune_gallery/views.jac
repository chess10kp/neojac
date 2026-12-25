"""The gallery's views: containers, charts, documents and media."""

import from rune_api.ui { View, run_app }

with entry {
    run_app(
        lambda -> View {
            return Gallery({"panels": panels_page, "media": media_page}, "panels");
        },
        title="Rune gallery: views",
        width=1000.0,
        height=720.0,
    );
}
