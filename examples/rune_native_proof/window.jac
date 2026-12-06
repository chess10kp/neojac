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
    retained_open,
    retained_click,
    retained_close,
    retained_pending_requests,
    retained_foreign_run,
    window_turn_drained,
    window_poll_drained,
    window_poll_drain,
}
import from time { sleep }

glob hits: int = 0;
glob baseline: int = 0;

glob marshalled: int = 0;
glob marshalled_result: int = -99;
glob on_owner: int = 0;
glob target: int = 0;

obj Handler {
    has call: Callable[[], int];
}

def dispatch(context: ptr) -> int {
    return held[Handler](context).call();
}

def drop_context(context: ptr) {
    release(context);
}

# A retained handler owned by the thread that runs Rune's loop. It runs only
# when the window's turn hook drains the request a Jac worker queued for it.
def owned -> int {
    marshalled += 1;
    on_owner = 1;
    return 77;
}

# A Jac worker is the foreign caller: with the poll callback's drain switched
# off, the turn hook is the only thing that can answer this click.
def caller {
    sleep(0.5);
    marshalled_result = wait flow retained_click(target);
}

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
    window_poll_drain(0);
    target = retained_open(hold(Handler(call=owned)), dispatch, drop_context);
    worker = flow ticker();
    requester = flow caller();
    sleep(0.1);
    baseline = ticks();
    print("window_open baseline=" + str(baseline));
    stage_window(button, 6.0);
    wait flow run_staged_window();
    wait worker;
    wait requester;
    if marshalled_result != 77 or marshalled != 1 or on_owner != 1 {
        raise RuntimeError("the window's turn hook did not answer the worker's click");
    }
    if window_turn_drained() != 1
        or window_poll_drained() != 0
        or retained_pending_requests() != 0
    {
        raise RuntimeError("the foreign request was not drained by the turn hook alone");
    }
    window_poll_drain(1);
    retained_close(target);
    print(
        "window_turn_drain result="
            + str(marshalled_result)
            + " turn_drained="
            + str(window_turn_drained())
            + " poll_drained="
            + str(window_poll_drained())
            + " run="
            + str(retained_foreign_run())
            + " on_owner=1",
    );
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
