"""A small IDE: a file tree, tabs, a code editor, a find bar and a status line."""

import from native_runtime.native_ui { write_cell }
import from rune_api.native { EditorId, text_box, oklch }
import from rune_api.ui {
    View,
    Style,
    Column,
    Row,
    Text,
    Button,
    Pressable,
    Spacer,
    TextBox,
    CodeEditor,
    use,
    text_of,
    run_app,
}

glob saved: dict[str, str] = {
         "src/main.jac": "with entry {\n    print(greet(\"rune\"));\n}\n",
         "src/util.jac": "def greet(name: str) -> str {\n"
             "    return f\"hello {name}\";\n"
             "}\n",
         "README.md": "# Demo\n\nA tiny project.\n",
     },
     buffers: dict[str, EditorId] = {},
     tabs: list[str] = ["README.md"],
     window = Style(grow=1.0),
     tree = Style(width=200.0, padding=8.0, gap=2.0, fill=oklch(0.19, 0.01, 270.0)),
     work = Style(grow=1.0, fill=oklch(0.23, 0.01, 270.0)),
     heading = Style(size=12.0, weight=700.0, color=oklch(0.65, 0.0, 0.0), padding=6.0),
     leaf = Style(
         pad_x=8.0,
         pad_y=4.0,
         radius=4.0,
         color=oklch(0.82, 0.0, 0.0),
         hover=oklch(0.27, 0.01, 270.0),
     ),
     nested = Style(
         pad_x=22.0,
         pad_y=4.0,
         radius=4.0,
         color=oklch(0.82, 0.0, 0.0),
         hover=oklch(0.27, 0.01, 270.0),
     ),
     strip = Style(
         pad_x=6.0, pad_y=4.0, gap=4.0, center=True, fill=oklch(0.2, 0.01, 270.0)
     ),
     tab = Style(
         pad_x=10.0,
         pad_y=5.0,
         radius=4.0,
         color=oklch(0.7, 0.0, 0.0),
         hover=oklch(0.27, 0.01, 270.0),
     ),
     front = Style(
         pad_x=10.0,
         pad_y=5.0,
         radius=4.0,
         color=oklch(0.97, 0.0, 0.0),
         fill=oklch(0.32, 0.03, 270.0),
     ),
     closer = Style(
         pad_x=6.0,
         pad_y=5.0,
         radius=4.0,
         color=oklch(0.6, 0.0, 0.0),
         hover=oklch(0.3, 0.01, 270.0),
     ),
     editor_area = Style(grow=1.0, padding=8.0),
     find_bar = Style(pad_x=8.0, pad_y=6.0, gap=8.0, center=True),
     find_field = Style(width=260.0),
     status = Style(
         pad_x=10.0,
         pad_y=5.0,
         gap=10.0,
         center=True,
         size=12.0,
         color=oklch(0.75, 0.0, 0.0),
         fill=oklch(0.19, 0.01, 270.0),
     );

def buffer(path: str) -> EditorId;

def changed(path: str) -> bool;

def FileItem(
    path: str, label: str, look: Style, on_open: Callable[[str], None]
) -> View;

def Folder(name: str, on_open: Callable[[str], None]) -> View;

def FindBar(path: str) -> View;

def App -> View;

def chooser(action: Callable[[str], None], name: str) -> Callable[[], None];

with entry {
    run_app(
        lambda -> View { return <App />; }, title="Rune IDE", width=900.0, height=600.0
    );
}
