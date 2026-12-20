impl accent(lightness: f32, chroma: f32, hue: f32) -> Color {
    return oklch(lightness, chroma, hue);
}

impl palette_handle(bg: Color, fg: Color, accent: Color) -> KitHandle {
    return KitHandle.from_palette(PaletteSeed(bg=bg, fg=fg, accent=accent));
}

impl kit_button(label: str, theme: KitHandle) -> El {
    return Button.new(label).build(theme.kit());
}

impl kit_badge(label: str, theme: KitHandle) -> El {
    return Badge.new(label).build(theme.kit());
}
