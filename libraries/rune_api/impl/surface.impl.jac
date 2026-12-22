impl accent(lightness: f32, chroma: f32, hue: f32) -> Color {
    return oklch(lightness, chroma, hue);
}

impl palette_kit(bg: Color, fg: Color, accent: Color) -> Kit {
    return Kit.from_palette(PaletteSeed(bg=bg, fg=fg, accent=accent));
}

impl kit_button(label: str, kit: Kit) -> El {
    return Button.new(label).build(kit);
}

impl kit_badge(label: str, kit: Kit) -> El {
    return Badge.new(label).build(kit);
}

impl kit_slider(
    key: str, value: f32, kit: Kit, changed: Callable[[f32, bool], int]
) -> El {
    return slider_on_change_tx(Slider.new(key, value), changed).build(kit);
}
