impl accent(lightness: f32, chroma: f32, hue: f32) -> Color {
    return oklch(lightness, chroma, hue);
}

impl palette_handle(bg: Color, fg: Color, accent: Color) -> KitHandle {
    return KitHandle.from_palette(PaletteSeed(bg=bg, fg=fg, accent=accent));
}

impl kit_button(label: str, handle: KitHandle) -> El {
    return Button.new(label).build(handle.kit());
}

impl kit_badge(label: str, handle: KitHandle) -> El {
    return Badge.new(label).build(handle.kit());
}

impl kit_slider(
    key: str, value: f32, handle: KitHandle, changed: Callable[[f32, bool], int]
) -> El {
    return slider_on_change_tx(Slider.new(key, value), changed).build(handle.kit());
}
