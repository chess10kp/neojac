"""A post's text with its links made links, internal ones by the router, and its
@mentions highlighted."""

import from "@jac/runtime" { Link }

def:pub RichText(text: str) -> JsxElement;
