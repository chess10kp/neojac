test "a colour is made from lightness, chroma and hue" {
    shade = accent(0.5, 0.1, 200.0);
    assert shade == accent(0.5, 0.1, 200.0);
    assert shade != accent(0.6, 0.1, 200.0);
    assert shade != accent(0.5, 0.2, 200.0);
}

test "a Kit handle builds widgets without naming Kit" {
    for dark in [False, True] {
        handle = KitHandle.neutral(dark);
        assert kit_button("Save", handle) is not None;
        assert kit_badge("New", handle) is not None;
    }
}

test "a handle comes from a palette" {
    handle = palette_handle(
        accent(0.2, 0.01, 250.0), accent(0.95, 0.01, 250.0), accent(0.7, 0.15, 30.0)
    );
    assert kit_button("Save", handle) is not None;
}

test "a Kit slider takes a Jac handler" {
    seen: list[float] = [];
    slider = kit_slider(
        "vol",
        0.2,
        KitHandle.neutral(False),
        lambda (value: f32, done: bool) -> int {
            seen.append(value);
            return 1;
        },
    );
    assert slider is not None;
}
