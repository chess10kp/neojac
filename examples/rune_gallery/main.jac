"""A tour of what Rune gives a Jac program, one page per area."""

import from rune_api.ui { View, Style, Column, Row, Button, use, run_app }

glob frame = Style(grow=1.0, gap=10.0, padding=12.0),
     bar = Style(gap=8.0),
     names: list[str] = [
         "events",
         "widgets",
         "overlays",
         "panels",
         "inputs",
         "shell",
         "media",
     ];

def Tabs(show: Callable[[str], None]) -> View;

def Gallery -> View;

with entry {
    run_app(
        lambda -> View { return Gallery(); },
        title="Rune gallery",
        width=1000.0,
        height=720.0,
    );
}
