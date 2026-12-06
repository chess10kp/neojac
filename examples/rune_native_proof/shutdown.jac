"""Ordered shutdown and work that arrives after it.

retained_shutdown refuses while a dispatch is running (BUSY, nothing changes),
and otherwise rejects new work, drops every retained runtime with its handler
and tree, and runs the releases an ended thread queued. Work after shutdown is
answered with a named status (-3) and never queued; a late open or replace
releases the context it was given. A second shutdown does nothing.
"""

import from native {
    retained_open,
    retained_click,
    retained_replace,
    retained_close,
    retained_shutdown,
    retained_open_and_exit_thread,
    retained_pending_releases,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
}

glob released: int = 0;
glob busy_status: int = 0;

obj Handler {
    has call: Callable[[], int];
}

def dispatch(context: ptr) -> int {
    try {
        return held[Handler](context).call();
    } except Exception {
        return -10;
    }
}

def drop_context(context: ptr) {
    release(context);
    released += 1;
}

def answer -> int {
    return 7;
}

def try_shutdown -> int {
    busy_status = retained_shutdown();
    return 11;
}

with entry {
    # Shutdown from inside a running handler is refused and changes nothing.
    inside = retained_open(hold(Handler(call=try_shutdown)), dispatch, drop_context);
    if retained_click(inside) != 11 or busy_status != -4 {
        raise RuntimeError("shutdown inside a dispatch was not refused as busy");
    }
    if released != 0 or retained_live_registrations() != 1 or retained_live_roots() != 1 {
        raise RuntimeError("a refused shutdown changed state");
    }
    if retained_click(inside) != 11 {
        raise RuntimeError("a refused shutdown rejected later work");
    }
    if retained_close(inside) != 0 or released != 1 {
        raise RuntimeError("close after a refused shutdown failed");
    }

    # Live state: a registration, a replaced one, and an ended thread's queued release.
    released = 0;
    live = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    other = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    other = retained_replace(
        other, hold(Handler(call=lambda -> int { return 8; })), dispatch, drop_context
    );
    stray = retained_open_and_exit_thread(hold(Handler(call=answer)), dispatch, drop_context);
    if live <= 0 or other <= 0 or stray <= 0 or released != 1 {
        raise RuntimeError("the live state was not set up");
    }
    if retained_click(live) != 7 or retained_click(other) != 8 {
        raise RuntimeError("live handles did not dispatch");
    }
    if retained_live_registrations() != 2
        or retained_pending_releases() != 1
        or retained_live_roots() != 3
    {
        raise RuntimeError("the live state counters differ");
    }

    # Ordered shutdown: two registrations and one queued release run, once each.
    ran = retained_shutdown();
    if ran != 3 or released != 4 {
        raise RuntimeError("shutdown did not release every hold exactly once");
    }
    if retained_live_roots() != 0
        or retained_live_registrations() != 0
        or retained_pending_releases() != 0
        or retained_callbacks_in_flight() != 0
    {
        raise RuntimeError("shutdown left state behind");
    }

    # Late work is rejected with the named status; late contexts are released.
    before = released;
    if retained_click(live) != -3 or retained_click(other) != -3 {
        raise RuntimeError("a late click was not rejected");
    }
    if retained_replace(other, hold(Handler(call=answer)), dispatch, drop_context) != -3
        or released != before + 1
    {
        raise RuntimeError("a late replace was not rejected or leaked its context");
    }
    if retained_open(hold(Handler(call=answer)), dispatch, drop_context) != -3
        or released != before + 2
    {
        raise RuntimeError("a late open was not rejected or leaked its context");
    }
    if retained_close(live) != -3 {
        raise RuntimeError("a late close was not rejected");
    }
    if retained_live_roots() != 0
        or retained_live_registrations() != 0
        or retained_pending_releases() != 0
    {
        raise RuntimeError("late work was queued or retained");
    }

    # Idempotent: a second shutdown runs nothing.
    after = released;
    if retained_shutdown() != 0 or released != after or retained_live_roots() != 0 {
        raise RuntimeError("a second shutdown was not a no-op");
    }
    print(
        "shutdown_passed refused_busy=1 released=3 late_click=-3 late_replace=-3 late_open=-3 "
        "late_close=-3 repeat=0 roots=0 registrations=0 pending=0 in_flight=0",
    );
}
