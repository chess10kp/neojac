"""The gallery's events page."""

import from rune_api.ui { View, Style, Column, Row, Text, Button, use }
import from rune_api.events {
    Region,
    KeyPress,
    PointerAt,
    DragStep,
    WheelStep,
    ScrollAt,
    Bounds,
}

glob card = Style(width=300.0, height=96.0, padding=8.0, gap=4.0);

def events_page -> View;
