import from desktop {
    retained_open,
    retained_click,
    retained_replace,
    retained_close,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
    retained_token_clones,
    retained_token_final_drops,
}

glob released: int = 0;
glob reentry_id: int = 0;
glob nested_id: int = 0;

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

def register -> int {
    captured = 41;
    return retained_open(
        hold(Handler(call=lambda -> int { return captured + 1; })), dispatch, drop_context
    );
}

def explode -> int {
    raise RuntimeError("boom");
}

def close_self -> int {
    if retained_live_registrations() != 1 {
        raise RuntimeError("live registration counter wrong inside callback");
    }
    if retained_live_roots() != 1 {
        raise RuntimeError("live root counter wrong inside callback");
    }
    if retained_callbacks_in_flight() != 1 {
        raise RuntimeError("in-flight counter wrong inside callback");
    }
    return retained_close(reentry_id);
}

def nested_callback -> int {
    if retained_live_registrations() != 2
        or retained_live_roots() != 2
        or retained_callbacks_in_flight() != 2
    {
        raise RuntimeError("depth-two lifecycle counters are not 2/2/2");
    }
    return 73;
}

def outer_nested_callback -> int {
    return retained_click(nested_id);
}

with entry {
    for cycle in range(8) {
        id = register();
        if id <= 0 {
            raise RuntimeError("registration failed");
        }
        try {
            if released != cycle {
                raise RuntimeError("context released before dispatch");
            }
            if retained_click(id) != 42 {
                raise RuntimeError("retained callback failed");
            }
        } finally {
            if retained_close(id) != 0 {
                raise RuntimeError("close failed");
            }
        }
        if released != cycle + 1 {
            raise RuntimeError("final owner did not release context");
        }
        if retained_click(id) != -2 {
            raise RuntimeError("late callback accepted");
        }
        if retained_close(id) != -2 {
            raise RuntimeError("duplicate close accepted");
        }
    }
    print("ownership_baseline_passed registrations=8 releases=8 late_rejected=8");

    # Replacing a handler on a live registration releases the old context at
    # the swap; the handle then reaches only the new handler.
    value = 100;
    id = register();
    if retained_click(id) != 42 {
        raise RuntimeError("replacement setup failed");
    }
    replacement = hold(Handler(call=lambda -> int { return value + 1; }));
    old_handle = id;
    id = retained_replace(id, replacement, dispatch, drop_context);
    if id <= 0 or id == old_handle {
        raise RuntimeError("replacement did not return a new handle");
    }
    if retained_click(old_handle) != -2 {
        raise RuntimeError("the old handle reached the replacement");
    }
    if released != 9 {
        raise RuntimeError("old context was not released at the swap");
    }
    if retained_click(id) != 101 {
        raise RuntimeError("replacement handler did not run");
    }
    if retained_close(id) != 0 {
        raise RuntimeError("close after replacement failed");
    }
    if released != 10 {
        raise RuntimeError("replacement context was not released");
    }
    if retained_click(id) != -2 {
        raise RuntimeError("late replacement callback accepted");
    }

    # A handler that raises is contained by the dispatcher; the registration
    # still closes and releases its context.
    boom = hold(Handler(call=explode));
    id = retained_open(boom, dispatch, drop_context);
    if retained_click(id) != -10 {
        raise RuntimeError("exception escaped the dispatcher");
    }
    if retained_close(id) != 0 {
        raise RuntimeError("close after exception failed");
    }
    if released != 11 {
        raise RuntimeError("exception context was not released");
    }
    print("ownership_replacement_passed replacement=1 exception=1 late=1");

    # A handler may close its own handle: the registration retires, and its
    # context is released exactly once when the dispatch returns.
    reentry_id = retained_open(hold(Handler(call=close_self)), dispatch, drop_context);
    if retained_click(reentry_id) != 0 {
        raise RuntimeError("self-close inside the handler was not accepted");
    }
    if released != 12 {
        raise RuntimeError(
            "self-close context was not released exactly once when the dispatch returned"
        );
    }
    if retained_close(reentry_id) != -2 or retained_click(reentry_id) != -2 {
        raise RuntimeError("handle survived its own close");
    }
    if retained_live_registrations() != 0
        or retained_live_roots() != 0
        or retained_callbacks_in_flight() != 0
    {
        raise RuntimeError("retained lifecycle counters did not return to zero");
    }
    print(
        "ownership_reentry_passed self_close_deferred=1 releases=1 roots=0 registrations=0 "
        "in_flight=0",
    );

    # A callback can call into a second live Rune runtime, whose retained
    # callback re-enters Jac again. Counters expose the nested depth as 2.
    nested_id = retained_open(hold(Handler(call=nested_callback)), dispatch, drop_context);
    outer_id = retained_open(hold(Handler(call=outer_nested_callback)), dispatch, drop_context);
    if retained_click(outer_id) != 73 {
        raise RuntimeError("depth-two nested callback did not return its value");
    }
    if retained_callbacks_in_flight() != 0
        or retained_live_roots() != 2
        or retained_live_registrations() != 2
    {
        raise RuntimeError("nested callback counters did not unwind to 0/2/2");
    }
    if retained_close(outer_id) != 0 or retained_close(nested_id) != 0 {
        raise RuntimeError("could not close both nested runtimes");
    }
    if released != 14
        or retained_callbacks_in_flight() != 0
        or retained_live_roots() != 0
        or retained_live_registrations() != 0
    {
        raise RuntimeError("nested callback ownership did not balance");
    }
    print(
        "ownership_nested_passed depth=2 callbacks=2 releases=2 roots=0 registrations=0 in_flight=0"
    );

    # Every dispatch took one share of its token (8 + 2 + 1 + 1 + 2 = 14 callbacks
    # fired) and every registration's last owner dropped exactly once (14 contexts).
    if retained_token_clones() != 14 or retained_token_final_drops() != 14 {
        raise RuntimeError("token clones/final drops are not 14/14");
    }
    print("ownership_tokens_passed clones=14 final_drops=14");
}
