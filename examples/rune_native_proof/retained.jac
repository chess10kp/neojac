"""A handler Rune keeps: the Jac closure runs on a real pointer press, after
everything that registered it has returned."""

import from desktop { el, text, key, label, size, center, child, on_press, press }

glob calls: int = 0;

def answer -> int {
    calls += 1;
    return 41 + calls;
}

with entry {
    button = label(key(el(), "switch"), "Toggle");
    button = size(button, 120.0, 40.0);
    button = center(button);
    button = child(button, text("Toggle"));
    button = on_press(button, answer);
    print(press(button, "switch"));
    print("calls=" + str(calls));
}
