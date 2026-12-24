"""An inbox: channels hold posts as a graph; opening a channel marks its posts seen."""

import from rune_api.native { oklch }
import from rune_api.ui {
    View,
    Style,
    Column,
    Row,
    Text,
    Button,
    Sidebar,
    SidebarItem,
    use,
    run_app,
}

glob inbox: Inbox = seeded(),
     arrivals: list[int] = [0],
     stretch = Style(grow=1.0),
     pane = Style(grow=1.0, padding=12.0, gap=6.0),
     title = Style(size=15.0, weight=700.0, padding=8.0),
     entry_style = Style(gap=2.0),
     author = Style(weight=700.0, color=oklch(0.82, 0.1, 250.0));

def seeded -> Inbox;

def receive;

def Entry(post: Post) -> View;

def App -> View;

with entry {
    run_app(
        lambda -> View { return <App />; }, title="Inbox", width=720.0, height=420.0
    );
}
