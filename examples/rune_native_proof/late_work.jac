"""Late work, stale handles and ending threads.

A handle is a slot and a generation. Replacing the handler (also from inside a
running handler) advances the generation: the old handle is stale and reaches
nothing, and a stale replace releases the context it was given. A handler that
raises is counted. A thread that ends without closing its registration does not
call Jac without the program lock: the release is queued and runs when a live
Jac thread drains the queue.
"""

import from desktop {
    retained_open,
    retained_click,
    retained_replace,
    retained_close,
    retained_open_and_exit_thread,
    retained_drain_releases,
    retained_pending_releases,
    retained_callback_errors,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
}

glob released: int = 0;
glob current: int = 0;
glob fresh: int = 0;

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

def explode -> int {
    raise RuntimeError("boom");
}

def answer -> int {
    return 7;
}

def replace_self -> int {
    fresh = retained_replace(
        current, hold(Handler(call=lambda -> int { return 900; })), dispatch, drop_context
    );
    if fresh <= 0 or fresh == current {
        raise RuntimeError("replacement inside the handler failed");
    }
    if released != 0 {
        raise RuntimeError("the running handler's context was released while it ran");
    }
    return 500;
}

with entry {
    # A stale handle: replace advances the generation.
    first = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    second = retained_replace(
        first, hold(Handler(call=lambda -> int { return 8; })), dispatch, drop_context
    );
    if second <= 0 or second == first or released != 1 {
        raise RuntimeError("replace did not return a new handle and release the old context");
    }
    if retained_click(first) != -2 or retained_close(first) != -2 {
        raise RuntimeError("stale handle reached the new registration");
    }
    before = released;
    if retained_replace(first, hold(Handler(call=explode)), dispatch, drop_context) != -2 {
        raise RuntimeError("stale replace was accepted");
    }
    if released != before + 1 {
        raise RuntimeError("stale replace leaked the context it was given");
    }
    if retained_click(second) != 8 or retained_close(second) != 0 or released != 3 {
        raise RuntimeError("the new handle did not reach the new handler");
    }

    # Replacement from inside the running handler: applied when it returns.
    released = 0;
    current = retained_open(hold(Handler(call=replace_self)), dispatch, drop_context);
    if retained_click(current) != 500 {
        raise RuntimeError("replacing handler did not return");
    }
    if released != 1 {
        raise RuntimeError("old context was not released when its dispatch returned");
    }
    old = current;
    current = fresh;
    if retained_click(old) != -2 {
        raise RuntimeError("old handle reached the replacement");
    }
    if retained_click(current) != 900 or retained_close(current) != 0 or released != 2 {
        raise RuntimeError("replacement made inside a handler did not take over");
    }

    # A handler that raises is counted by the dispatcher boundary.
    errors = retained_callback_errors();
    id = retained_open(hold(Handler(call=explode)), dispatch, drop_context);
    if retained_click(id) != -10 or retained_callback_errors() != errors + 1 {
        raise RuntimeError("handler error was not reported");
    }
    if retained_close(id) != 0 {
        raise RuntimeError("close after a handler error failed");
    }

    # A thread that ends without closing: the release is queued, not run off-lock.
    released = 0;
    stray = retained_open_and_exit_thread(hold(Handler(call=answer)), dispatch, drop_context);
    if stray <= 0 {
        raise RuntimeError("the other thread did not register");
    }
    if retained_click(stray) != -2 or retained_close(stray) != -2 {
        raise RuntimeError("another thread's handle was reachable from this thread");
    }
    if released != 0
        or retained_pending_releases() != 1
        or retained_live_registrations() != 0
        or retained_live_roots() != 1
    {
        raise RuntimeError("the ending thread entered Jac or did not queue its release");
    }
    if retained_drain_releases() != 1
        or released != 1
        or retained_pending_releases() != 0
        or retained_live_roots() != 0
    {
        raise RuntimeError("the queued release did not run exactly once on a live thread");
    }
    if retained_drain_releases() != 0 {
        raise RuntimeError("the queue released twice");
    }
    if retained_live_registrations() != 0 or retained_callbacks_in_flight() != 0 {
        raise RuntimeError("lifecycle counters did not return to zero");
    }
    print(
        "late_work_passed stale_rejected=1 replace_in_handler=1 callback_errors=1 "
        "foreign_thread_queued=1 drained=1 roots=0 registrations=0 in_flight=0",
    );
}
