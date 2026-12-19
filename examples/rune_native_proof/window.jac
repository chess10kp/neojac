"""A real Rune window: Rune's own event loop shows a tree Jac built, a real
pointer press reaches a Jac closure, and the app quits itself.

`wait flow run_staged_window` is the foreign-wait release: while Rune's loop
runs, the `flow` worker keeps advancing a Rust counter, and the callback takes
the program's lock again when Rune calls into Jac.
"""

import from desktop {
    col,
    el,
    text,
    El,
    Kit,
    Switch,
    on_press,
    window_stage_handler,
    window_stage_retained,
    update_window,
    stage_window,
    window_close_probe,
    window_queued_close_probe,
    window_repaint_requested,
    window_repaint_marker,
    window_thread,
    window_loop_thread,
    window_request_thread,
    window_request_click,
    run_staged_window,
    tick,
    ticks,
    turn_enters,
    turn_leaves,
    turn_depth,
    retained_foreign_submitted,
    retained_pending_requests,
    retained_foreign_run,
    retained_pending_releases,
    retained_live_roots,
    window_turn_drained,
    window_poll_drained,
    window_poll_drain,
}
import from time { sleep }

glob hits: int = 0;
glob count: int = 0;
glob enabled: bool = False;
glob baseline: int = 0;

glob marshalled: int = 0;
glob marshalled_result: int = -99;
glob owner_thread: int = 0;
glob callback_thread: int = 0;
glob increment_thread: int = 0;
glob switch_thread: int = 0;
glob target: int = 0;
glob released: int = 0;
glob tree_released: int = 0;
glob retired: bool = False;

obj Handler {
    has call: Callable[[], int];
}

def dispatch(context: ptr) -> int {
    return held[Handler](context).call();
}

def drop_context(context: ptr) {
    release(context);
    released += 1;
}

def drop_tree_context(context: ptr) {
    release(context);
    tree_released += 1;
}

# A retained handler owned by the thread that runs Rune's loop. It runs only
# when the window's turn hook drains the request a Jac worker queued for it.
def owned -> int {
    marshalled += 1;
    callback_thread = window_thread();
    update_window(view());
    return 77;
}

# A Jac worker is the foreign caller: with the poll callback's drain switched
# off, the turn hook is the only thing that can answer this click.
def caller {
    for i in range(600) {
        if window_loop_thread() != 0 and window_repaint_requested() {
            marshalled_result = wait flow window_request_click(target);
            return;
        }
        sleep(0.02);
    }
}

def close_caller {
    for i in range(600) {
        if retired or (window_queued_close_probe() and window_loop_thread() != 0) {
            marshalled_result = wait flow window_request_click(target);
            return;
        }
        sleep(0.02);
    }
}

def ticker {
    while not retired {
        tick();
        sleep(0.02);
    }
}

def increment -> int {
    increment_thread = window_thread();
    count += 1;
    update_window(view());
    print("jac_increment=" + str(count));
    return count;
}

def answer -> int {
    switch_thread = window_thread();
    hits += 1;
    enabled = not enabled;
    update_window(view());
    print("jac_press=" + str(hits) + " during=" + str(ticks() - baseline));
    return 40 + hits;
}

def view -> El {
    kit = Kit.neutral(True);
    value = el().size(220.0, 40.0).center().child(text("Count: " + str(count)));
    if marshalled == 1 {
        value = el().size(220.0, 40.0).center().child(text("Count: " + str(count) + " (ready)"));
    }
    value = window_repaint_marker(value, marshalled == 1);
    button = el().key("increment").label("Increment").size(220.0, 40.0);
    button = on_press(button.center().child(text("Increment")), increment);
    caption = "Rune-kit switch: off";
    if enabled {
        caption = "Rune-kit switch: on";
    }
    toggle = Switch.new(enabled).label(caption).build(kit).key("switch").size(220.0, 40.0);
    toggle = on_press(toggle, answer);
    controls = col().gap(8.0).child(value).child(button).child(toggle);
    return el().w_full().h_full().center().child(controls);
}

def interactive_probe {
    window_poll_drain(0);
    owner_thread = window_thread();
    target = window_stage_retained(hold(Handler(call=owned)), dispatch, drop_context);
    worker = flow ticker();
    requester = flow caller();
    sleep(0.1);
    baseline = ticks();
    print("window_open baseline=" + str(baseline));
    stage_window(view(), 12.0);
    wait flow run_staged_window();
    retired = True;
    wait worker;
    wait requester;
    if marshalled_result != 77 or marshalled != 1 {
        raise RuntimeError("the window's turn hook did not answer the worker's click");
    }
    if window_loop_thread() != owner_thread
        or callback_thread != owner_thread
        or increment_thread != owner_thread
        or switch_thread != owner_thread
        or window_request_thread() <= 0
        or window_request_thread() == owner_thread
    {
        raise RuntimeError(
            "window callbacks did not run on the owner or requester was not foreign"
        );
    }
    if window_turn_drained() != 1
        or window_poll_drained() != 0
        or retained_pending_requests() != 0
        or released != 1
    {
        raise RuntimeError("the foreign request was not drained by the turn hook alone");
    }
    window_poll_drain(1);
    print(
        "window_turn_drain result="
            + str(marshalled_result)
            + " turn_drained="
            + str(window_turn_drained())
            + " poll_drained="
            + str(window_poll_drained())
            + " run="
            + str(retained_foreign_run()),
    );
    print(
        "window_threads owner="
            + str(owner_thread)
            + " loop="
            + str(window_loop_thread())
            + " requester="
            + str(window_request_thread())
            + " callback="
            + str(callback_thread)
            + " increment="
            + str(increment_thread)
            + " switch="
            + str(switch_thread),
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
    print("window_state count=" + str(count) + " switch=" + str(enabled));
}

def close_probe {
    queued = window_queued_close_probe();
    window_poll_drain(0);
    owner_thread = window_thread();
    target = window_stage_retained(hold(Handler(call=owned)), dispatch, drop_context);
    requester_after_close = flow close_caller();
    window_stage_handler(hold(Handler(call=owned)), dispatch, drop_tree_context);
    stage_window(view(), 0.0);
    wait flow run_staged_window();
    # Inspect before letting the late caller try. Jac does not cancel or drain.
    pending = 0;
    if queued {
        pending = 1;
    }
    if tree_released != 1
        or released != 1
        or retained_live_roots() != 0
        or retained_pending_releases() != 0
        or retained_pending_requests() != 0
        or retained_foreign_submitted() != pending
    {
        raise RuntimeError("WM exit returned before the bridge released and drained the window");
    }
    retired = True;
    wait requester_after_close;
    if marshalled_result != -2
        or marshalled != 0
        or released != 1
        or tree_released != 1
        or retained_live_roots() != 0
        or retained_pending_releases() != 0
        or retained_pending_requests() != 0
        or retained_foreign_submitted() != pending
        or retained_foreign_run() != 0
        or window_turn_drained() != 0
        or window_poll_drained() != 0
        or window_loop_thread() != owner_thread
        or window_request_thread() <= 0
        or window_request_thread() == owner_thread
    {
        raise RuntimeError("late delivery reached the closed window or leaked its handler");
    }
    if turn_enters() <= 0 or turn_enters() != turn_leaves() or turn_depth() != 0 {
        raise RuntimeError("WM exit left the turn hooks unbalanced");
    }
    print(
        "window_close_cancels result=-2 callbacks=0 released=1 tree_released=1 roots=0 "
        "pending_releases=0 pending_at_return=0 manual_cancel=0 submitted="
            + str(pending),
    );
}

with entry {
    if window_close_probe() {
        close_probe();
    } else {
        interactive_probe();
    }
}
