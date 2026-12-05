"""A tree built in Jac with Rune's own typed `El` methods, not only the
crate's facade functions. `el()` and `text()` are the crate's; every builder
below is `El`'s method, bound directly through the returned type."""

import from native { col, el, text, measure }

with entry {
    top = col().w_full().h_full().gap(12.0);
    top = top.child(text("Rune: off"));

    toggle = el().key("switch").label("Toggle").size(120.0, 40.0);
    toggle = toggle.center().child(text("Toggle"));

    tree = top.child(toggle);
    print(measure(tree));
}
