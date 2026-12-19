impl check_layout(name: str, view: El) {
    if not layout_finite(Col().w_full().child(view.key("switch"))) {
        raise RuntimeError("layout failed for " + name);
    }
    print(name);
}
