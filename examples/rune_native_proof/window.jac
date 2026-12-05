"""A real Rune window: Rune's own event loop shows a tree Jac built, a real
pointer press reaches a Jac closure, and the app quits itself."""

import from native { el, text, key, label, size, center, child, on_press, run_window }

glob hits: int = 0;

def answer -> int {
    hits += 1;
    print("jac_press=" + str(hits));
    return 40 + hits;
}

with entry {
    button = key(el(), "switch");
    button = label(button, "Toggle");
    button = size(button, 300.0, 200.0);
    button = center(button);
    button = child(button, text("Press me"));
    button = on_press(button, answer);
    print("window_open");
    run_window(button, 6.0);
    print("window_closed hits=" + str(hits));
}
