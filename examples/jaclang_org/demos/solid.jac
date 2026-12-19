"""The UI demo's Playground rendered with Solid, as the entry of its own browser
space."""

import from "solid-js/web" { render }

with entry {
    render(
        lambda -> any { return <Playground lib="Solid" />; },
        document.getElementById("root"),
    );
}
