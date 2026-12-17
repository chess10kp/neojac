"""Starts the interactive OpenTUI counter."""

import from "@opentui/core" { createCliRenderer }
import from "@opentui/react" { createRoot, useKeyboard }

def Counter -> JsxElement;

with entry {
    renderer = await createCliRenderer();
    createRoot(renderer).render(<Counter />);
}
