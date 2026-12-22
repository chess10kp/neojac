test "a colour is made from lightness, chroma and hue" {
    shade = accent(0.5, 0.1, 200.0);
    assert shade == accent(0.5, 0.1, 200.0);
    assert shade != accent(0.6, 0.1, 200.0);
    assert shade != accent(0.5, 0.2, 200.0);
}

test "a Kit builds widgets in both modes" {
    for dark in [False, True] {
        kit = Kit.neutral(dark);
        assert kit_button("Save", kit) is not None;
        assert kit_badge("New", kit) is not None;
    }
}

test "a Kit comes from a palette" {
    kit = palette_kit(
        accent(0.2, 0.01, 250.0), accent(0.95, 0.01, 250.0), accent(0.7, 0.15, 30.0)
    );
    assert kit_button("Save", kit) is not None;
}

test "a Kit slider takes a Jac handler" {
    seen: list[float] = [];
    slider = kit_slider(
        "vol",
        0.2,
        Kit.neutral(False),
        lambda (value: f32, done: bool) -> int {
            seen.append(value);
            return 1;
        },
    );
    assert slider is not None;
}
