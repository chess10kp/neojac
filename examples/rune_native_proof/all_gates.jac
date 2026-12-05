"""The headless #90 cases in one program: the facade tree, the direct `El`
builders, worker progress during a foreign wait, and retained-callback
ownership including replacement and an exception.

One build keeps the cache small on a 20 GiB machine; `verify.py` reads the
lines below. `tree.jac`, `direct_tree.jac`, `foreign_wait.jac` and
`ownership.jac` remain as separate, minimal repros.
"""

import from native {
    col,
    el,
    text,
    w_full,
    h_full,
    gap,
    key,
    label,
    size,
    center,
    child,
    measure,
    retained_open,
    retained_click,
    retained_replace,
    retained_close,
    pump,
    tick,
    ticks,
}
import from time { sleep }

glob released: int = 0;
glob ticks_seen: int = 0;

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

def ticker {
    for i in range(100) {
        tick();
        sleep(0.02);
    }
}

def facade_tree {
    top = w_full(col());
    top = h_full(top);
    top = gap(top, 12.0);
    top = child(top, text("Rune: off"));
    toggle = key(el(), "switch");
    toggle = label(toggle, "Toggle");
    toggle = size(toggle, 120.0, 40.0);
    toggle = center(toggle);
    toggle = child(toggle, text("Toggle"));
    print("facade_" + str(measure(child(top, toggle))));
}

def direct_tree {
    top = col().w_full().h_full().gap(12.0);
    top = top.child(text("Rune: off"));
    toggle = el().key("switch").label("Toggle").size(120.0, 40.0);
    toggle = toggle.center().child(text("Toggle"));
    print("direct_" + str(measure(top.child(toggle))));
}

def ownership_gates {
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

with entry {
    facade_tree();
    direct_tree();

    worker = flow ticker();
    sleep(0.05);
    before = ticks();
    frames = wait flow pump(u64(1000));
    during = ticks() - before;
    wait worker;
    if during <= 0 {
        raise RuntimeError("worker did not progress during the Rune wait");
    }
    print("foreign_wait_passed frames=" + str(frames) + " ticks_during=" + str(during));

    ownership_gates();
}
