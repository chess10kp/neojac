"""A keyed todo list written in JSX and driven by real window input."""

import sys;

import from native_runtime.native_ui { write_cell }
import from native_runtime.native_collections { read_list, assign_list }
import from rune_api.ui { View, Style, Column, Button, use, run_app }

glob history: list[str] = [],
     testing = len(sys.argv) > 1 and sys.argv[1] == "--window",
     page = Style(grow=1.0, gap=12.0, center=True, middle=True),
     wide = Style(width=160.0, height=40.0);

def Item(name: str) -> View;

def Todo -> View;

with entry {
    run_app(
        lambda -> View { return <Todo />; },
        until=lambda -> bool { return testing and len(history) >= 6; },
    );
    if testing {
        print(history);
    }
}
