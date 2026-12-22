"""Colours and Kit widgets, built from the Rune API the native crate exports."""

def accent(lightness: f32, chroma: f32, hue: f32) -> Color;
def palette_kit(bg: Color, fg: Color, accent: Color) -> Kit;
def kit_button(label: str, kit: Kit) -> El;
def kit_badge(label: str, kit: Kit) -> El;
def kit_slider(
    key: str, value: f32, kit: Kit, changed: Callable[[f32, bool], int]
) -> El;
