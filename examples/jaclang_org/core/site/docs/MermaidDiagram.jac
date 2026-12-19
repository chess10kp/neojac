"""A Mermaid diagram rendered to SVG in the site's dark theme, or shown as its source
when it fails to render."""

import from "@jac/runtime" { unsafe_html }
import from "mermaid" { default as mermaid }
import type from "mermaid" { Mermaid }

glob _mm: Mermaid = mermaid as Mermaid,
     _mm_ready: bool = False,
     _mm_seq: int = 0;

def:pub MermaidDiagram(code: str) -> JsxElement;
