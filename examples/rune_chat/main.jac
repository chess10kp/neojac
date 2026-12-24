"""Runecord: channels, a long message log and a composer, written in JSX."""

import from rune_api.native { oklch }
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
    Sidebar,
    SidebarItem,
    EditorId,
    use,
    text_of,
    set_text,
    run_app,
}

obj Message {
    has author: str,
        body: str,
        likes: int = 0;
}

glob channels: list[str] = ["general", "random", "help"],
     history: dict[str, list[Message]] = seed(),
     stretch = Style(grow=1.0),
     header = Style(padding=12.0, gap=8.0, size=16.0, weight=700.0),
     entry_style = Style(pad_x=16.0, pad_y=6.0, gap=2.0),
     author = Style(weight=700.0, color=oklch(0.82, 0.1, 250.0)),
     user_bar = Style(gap=8.0, center=True),
     byline = Style(gap=8.0, center=True),
     like = Style(
         pad_x=6.0,
         radius=4.0,
         size=12.0,
         color=oklch(0.65, 0.0, 0.0),
         hover=oklch(0.3, 0.02, 270.0),
     ),
     composer = Style(padding=12.0, gap=8.0, center=True);

def seed -> dict[str, list[Message]];

def send(channel: str, box: EditorId);

def like_message(message: Message);

def UserBar -> View;

def Entry(message: Message) -> View;

def App -> View;

with entry {
    run_app(
        lambda -> View { return <App />; }, title="Runecord", width=900.0, height=600.0
    );
}
