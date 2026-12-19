"""The source browser in a code window that floats when its place scrolls away, and is
dragged, resized or expanded."""

import from "@hugeicons/react" { HugeiconsIcon }
import from "@hugeicons/core-free-icons" {
    ArrowExpand01Icon,
    ArrowShrink01Icon,
    Cancel01Icon,
}

def:pub FloatingSource(
    always_float: bool = False, closable: bool = False, initial_path: str = "web.jac"
) -> JsxElement;
