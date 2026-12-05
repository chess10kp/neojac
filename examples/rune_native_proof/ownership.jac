import from native { retained_open, retained_click, retained_replace, retained_close }

glob released: int = 0;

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
    if retained_replace(id, replacement, dispatch, drop_context) != 0 {
        raise RuntimeError("replacement failed");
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
}
