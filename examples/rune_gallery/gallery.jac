"""The gallery's frame: a tab for each of an app's pages, and the page chosen."""

import from rune_api.ui { View, Style, Column, Row, Button, use }

glob frame = Style(grow=1.0, gap=10.0, padding=12.0),
     bar = Style(gap=8.0),
     filled = Style(grow=1.0);

def Tabs(names: list[str], show: Callable[[str], None]) -> View;

def Gallery(pages: dict[str, Callable[[], View]], first: str) -> View;
