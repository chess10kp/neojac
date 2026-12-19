"""The UI demo's Playground rendered with Preact, as the entry of its own browser
space."""

import from "preact" { render }

with entry {
    render(<Playground lib="Preact" />, document.getElementById("root"));
}
