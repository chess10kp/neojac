"""A keyed todo list in JSX: rows keep their own state and log mount and unmount."""

import from rune_api.ui { View, Style, Column, Button, use, run_app }

glob page = Style(grow=1.0, gap=12.0, center=True, middle=True),
     wide = Style(width=160.0, height=40.0);

def Item(name: str) -> View;

def Todo -> View;

with entry {
    run_app(lambda -> View { return <Todo />; });
}
