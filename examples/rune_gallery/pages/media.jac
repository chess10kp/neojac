"""The gallery's media page."""

import os;
import tempfile;
import from jaclang.comptime { embed }
import from rune_api.ui { View, Style, Column, Row, Button, Text, WindowHooks, use }
import from rune_api.media {
    Image,
    Lottie,
    ImagePane,
    ImageStage,
    Preview,
    PreviewFrame,
    MediaViewer,
    Markdown,
    CodeBlock,
    AnsiText,
    Diff,
    PdfPage,
    Video,
    Audio,
    Accessible,
    playback_backend,
}

comptime PNG: bytes = embed("../assets/media/pixel.png"),
         JPG: bytes = embed("../assets/media/pixel.jpg"),
         GIF: bytes = embed("../assets/media/pixel.gif"),
         WEBP: bytes = embed("../assets/media/pixel.webp"),
         BMP: bytes = embed("../assets/media/pixel.bmp"),
         ICO: bytes = embed("../assets/media/pixel.ico"),
         SVG: bytes = embed("../assets/media/pixel.svg"),
         SQUARE: bytes = embed("../assets/media/square.json"),
         PHOTO: bytes = embed("../assets/media/photo.png"),
         CLIP: bytes = embed("../assets/media/clip.webm"),
         TONE: bytes = embed("../assets/media/tone.wav"),
         DOC: bytes = embed("../assets/media/page.pdf");

glob NOTES: str = """# Media heading

A paragraph with **bold**, a [link](https://example.com) and inline math $a^2 + b^2$.

- first item
- second item

| name | size |
|------|------|
| png  | 8x6  |

```python
def hello():
    return 1
```

```mermaid
flowchart LR
    A[Start] --> B[Finish]
```

$$\\int_0^1 x\\,dx = \\frac{1}{2}$$

![Alt photo](photo.png)
""",
     PATCH: str = """diff --git a/greet.py b/greet.py
--- a/greet.py
+++ b/greet.py
@@ -1,2 +1,2 @@
 def greet():
-    return "hi"
+    return "hello"
""",
     TERMINAL: str = "\x1b[32mgreen text\x1b[0m\nplain line";

def media_files -> str;

def media_images(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View;

def media_documents(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View;

def media_viewers(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View;

def media_playback(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View;

def media_ready(seen: dict[str, any], section: str, names: list[str]) -> View;

def media_page -> View;
