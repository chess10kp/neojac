"""Runecord: channels, a long message log and a composer, written in JSX."""

import from native_runtime.native_ui { write_cell }
import from rune_api.native { EditorId, text_box, box_set, oklch }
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
    LazyList,
    use,
    text_of,
    run_app,
}

obj Message {
    has author: str,
        body: str,
        likes: int = 0;
}

glob channels: list[str] = ["general", "random", "help"],
     history: dict[str, list[Message]] = seed(),
     drafts: dict[str, EditorId] = {},
     sidebar = Style(width=200.0, padding=8.0, gap=4.0, fill=oklch(0.19, 0.01, 270.0)),
     main_pane = Style(grow=1.0, fill=oklch(0.23, 0.01, 270.0)),
     window = Style(grow=1.0),
     header = Style(
         padding=12.0, gap=8.0, color=oklch(0.95, 0.0, 0.0), size=16.0, weight=700.0
     ),
     title = Style(size=15.0, weight=700.0, color=oklch(0.95, 0.0, 0.0), padding=8.0),
     idle = Style(
         pad_x=8.0,
         pad_y=6.0,
         radius=6.0,
         color=oklch(0.7, 0.0, 0.0),
         hover=oklch(0.26, 0.01, 270.0),
     ),
     chosen = Style(
         pad_x=8.0,
         pad_y=6.0,
         radius=6.0,
         color=oklch(0.97, 0.0, 0.0),
         fill=oklch(0.32, 0.03, 270.0),
     ),
     entry_style = Style(pad_x=16.0, pad_y=6.0, gap=2.0),
     author = Style(size=13.0, weight=700.0, color=oklch(0.82, 0.1, 250.0)),
     words = Style(size=14.0, color=oklch(0.9, 0.0, 0.0)),
     user_bar = Style(gap=8.0, center=True),
     byline = Style(gap=8.0, center=True),
     like = Style(
         pad_x=6.0,
         radius=4.0,
         size=12.0,
         color=oklch(0.65, 0.0, 0.0),
         hover=oklch(0.3, 0.02, 270.0),
     ),
     composer = Style(padding=12.0, gap=8.0, center=True),
     field = Style(grow=1.0);

def seed -> dict[str, list[Message]];

def draft_for(channel: str) -> EditorId;

def send(channel: str);

def like_message(message: Message);

def ChannelItem(name: str, active: bool, on_pick: Callable[[], None]) -> View;

def UserBar -> View;

def Entry(message: Message) -> View;

def App -> View;

with entry {
    run_app(
        lambda -> View { return <App />; }, title="Runecord", width=900.0, height=600.0
    );
}
