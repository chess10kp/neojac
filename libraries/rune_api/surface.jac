"""Colours and Kit widgets for Rune, built from the Rune API the native crate exports."""

def accent(lightness: f32, chroma: f32, hue: f32) -> Color;
def palette_handle(bg: Color, fg: Color, accent: Color) -> KitHandle;
def kit_button(label: str, handle: KitHandle) -> El;
def kit_badge(label: str, handle: KitHandle) -> El;
def kit_slider(key: str, value: f32, handle: KitHandle, changed: Callable[[f32, bool], int]) -> El;
