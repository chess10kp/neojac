"""A real Rune window: Rune's own event loop shows a tree Jac built, a real
pointer press reaches a Jac closure, and the app quits itself.

`wait flow run_staged_window` is the foreign-wait release: while Rune's loop
runs, the `flow` worker keeps advancing a Rust counter, and the callback takes
the program's lock again when Rune calls into Jac.
"""

import from native {
    el,
    text,
    key,
    label,
    size,
    center,
    child,
    on_press,
    stage_window,
    run_staged_window,
    tick,
    ticks,
    turn_enters,
    turn_leaves,
    turn_depth,
}
import from time { sleep }

glob hits: int = 0;
glob baseline: int = 0;

def ticker {
    for i in range(400) {
        tick();
        sleep(0.02);
    }
}

def answer -> int {
    hits += 1;
    print("jac_press=" + str(hits) + " during=" + str(ticks() - baseline));
    return 40 + hits;
}

with entry {
    button = key(el(), "switch");
    button = label(button, "Toggle");
    button = size(button, 300.0, 200.0);
    button = center(button);
    button = child(button, text("Press me"));
    button = on_press(button, answer);
    worker = flow ticker();
    sleep(0.1);
    baseline = ticks();
    print("window_open baseline=" + str(baseline));
    stage_window(button, 6.0);
    wait flow run_staged_window();
    wait worker;
    print(
        "window_turns enters="
            + str(turn_enters())
            + " leaves="
            + str(turn_leaves())
            + " depth="
            + str(turn_depth()),
    );
    print(
        "window_closed hits="
            + str(hits)
            + " during="
            + str(ticks() - baseline)
            + " ticks="
            + str(ticks()),
    );
}
