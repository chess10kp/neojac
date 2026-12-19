#!/usr/bin/env python3
"""Regenerate rune-ui.html from its canonical Markdown source and reading template.

Requires Python-Markdown (already available in this workspace).
"""

import html
import hashlib
import base64
import mimetypes
from pathlib import Path
import re

import markdown


def main():
    directory = Path(__file__).resolve().parent
    source = (directory / "rune-ui.md").read_text()
    introduction, detail = source.split("## Technical detail", 1)
    options = {"extensions": ["tables", "fenced_code", "md_in_html", "sane_lists"]}
    brief = markdown.markdown(introduction, **options)
    technical = markdown.markdown("## Technical detail" + detail, **options)
    technical = technical.replace(
        "<table>",
        '<div class="table-wrap" tabindex="0" role="region" '
        'aria-label="Scrollable data table"><table>',
    ).replace("</table>", "</table></div>")

    def embed_image(match):
        relative = html.unescape(match.group(1))
        path = (directory / relative).resolve()
        if not path.is_relative_to(directory) or not path.is_file():
            raise ValueError(f"Cannot embed local evidence image: {relative}")
        media = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
        encoded = base64.b64encode(path.read_bytes()).decode()
        return match.group(0).replace(match.group(1), f"data:{media};base64,{encoded}")

    technical = re.sub(r'<img\b[^>]*\bsrc="([^"]+)"[^>]*>', embed_image, technical)
    titles = re.findall(
        r'<details id="([^"]+)" markdown="1">\n<summary>(.*?)</summary>', source
    )
    navigation = '<div class="toc"><ul><li><a href="#content">Five-question brief</a></li>'
    navigation += "".join(
        f'<li><a href="#{html.escape(key)}">{html.escape(title)}</a></li>'
        for key, title in titles
    )
    navigation += "</ul></div>"
    body = (
        f'<section class="brief" aria-label="Plan brief">{brief}</section>'
        '<section class="technical" aria-label="Implementation details">'
        '<div class="actions"><button id="expand" type="button">Expand details</button>'
        '<button id="collapse" type="button">Collapse details</button></div>'
        f"{technical}</section>"
    )
    template = (directory / "rune-ui-template.html").read_text()
    output = directory / "rune-ui.html"
    document = template.replace("{{NAV}}", navigation).replace("{{BODY}}", body)
    digest = hashlib.sha256(source.encode()).hexdigest()
    document = document.replace(
        "<head>", f'<head><meta name="source-sha256" content="{digest}">', 1
    )
    output.write_text(document)
    print(f"Rendered {output}: {len(titles)} collapsed detail sections")


if __name__ == "__main__":
    main()
