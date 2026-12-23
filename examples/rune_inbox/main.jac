"""An inbox: channels hold posts as a graph; opening a channel marks its posts seen."""

import from native_runtime.native_ui { write_cell, noop_cleanup }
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
    use,
    run_app,
}

glob inbox: Inbox = seeded(),
     arrivals: list[int] = [0],
     window = Style(grow=1.0),
     sidebar = Style(width=200.0, padding=8.0, gap=4.0, fill=oklch(0.19, 0.01, 270.0)),
     pane = Style(grow=1.0, padding=12.0, gap=6.0, fill=oklch(0.23, 0.01, 270.0)),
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
     entry_style = Style(gap=2.0),
     author = Style(size=13.0, weight=700.0, color=oklch(0.82, 0.1, 250.0)),
     words = Style(size=14.0, color=oklch(0.9, 0.0, 0.0));

def seeded -> Inbox;

def receive;

def Tab(channel: Channel, active: bool, on_pick: Callable[[], None]) -> View;

def Entry(post: Post) -> View;

def App -> View;

with entry {
    run_app(
        lambda -> View { return <App />; }, title="Inbox", width=720.0, height=420.0
    );
}
