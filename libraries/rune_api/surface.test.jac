test "a colour is made from lightness, chroma and hue" {
    shade = accent(0.5, 0.1, 200.0);
    assert shade == accent(0.5, 0.1, 200.0);
    assert shade != accent(0.6, 0.1, 200.0);
    assert shade != accent(0.5, 0.2, 200.0);
}
