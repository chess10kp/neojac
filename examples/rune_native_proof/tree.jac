"""A tree built in Jac, one Jac call at a time, through the crate's facade."""

import from desktop { col, el, text, w_full, h_full, gap, key, label, size, center, child, measure }

with entry {
    top = w_full(col());
    top = h_full(top);
    top = gap(top, 12.0);
    top = child(top, text("Rune: off"));

    toggle = key(el(), "switch");
    toggle = label(toggle, "Toggle");
    toggle = size(toggle, 120.0, 40.0);
    toggle = center(toggle);
    toggle = child(toggle, text("Toggle"));

    tree = child(top, toggle);
    print(measure(tree));
}
