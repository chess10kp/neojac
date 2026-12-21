"""A message list with a text box and counters, written in JSX."""

import from stdjac.native_ui { write_cell }
import from rune_api.native { EditorId, box_set }
import from rune_api.ui { View, Column, Button, TextBox, LazyList, use, text_of, run_app }

glob lines: list[str] = [f"Message {i}" for i in range(10000)];

def pick(at: int) -> int;

def Message(at: int) -> View;

def Likes(id: str) -> View;

def App -> View;

with entry {
    run_app(lambda -> View { return <App />; });
}
