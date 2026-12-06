"""The headless #90 cases in one program: the facade tree, the direct `El`
builders, a rune-kit `Kit`/`Switch` built from Jac, worker progress during a
foreign wait, a themed tree whose accessibility JSON must equal the Rust view's
byte-for-byte, and retained-callback ownership including replacement and an
exception.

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
    Kit,
    Switch,
    Color,
    Theme,
    tok_theme,
    theme_bg,
    theme_text,
    tok_accent,
    themed_reference_json,
    themed_reference_tokens,
    themed_jac_json,
    on_press,
    retained_open,
    retained_click,
    retained_replace,
    retained_close,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
    retained_token_clones,
    retained_token_final_drops,
    pump,
    tick,
    ticks,
}
import from time { sleep }

glob released: int = 0;
glob reentry_id: int = 0;
glob nested_id: int = 0;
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
    if retained_live_registrations() != 2 or retained_live_roots() != 2 or retained_callbacks_in_flight() != 2 {
        raise RuntimeError("depth-two lifecycle counters are not 2/2/2");
    }
    return 73;
}

def outer_nested_callback -> int {
    return retained_click(nested_id);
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

    # During dispatch, retained_click has removed this runtime from the
    # registry. A callback attempting to close itself must be rejected; the
    # outer owner still closes it and releases the held Jac context exactly once.
    reentry_id = retained_open(hold(Handler(call=close_self)), dispatch, drop_context);
    if retained_click(reentry_id) != -2 {
        raise RuntimeError("reentrant self-close was not rejected");
    }
    if released != 11 {
        raise RuntimeError("reentrant self-close released context early");
    }
    if retained_close(reentry_id) != 0 {
        raise RuntimeError("outer close after reentrant self-close failed");
    }
    if released != 12 {
        raise RuntimeError("reentrant self-close context was not released exactly once");
    }
    if retained_live_registrations() != 0 or retained_live_roots() != 0 or retained_callbacks_in_flight() != 0 {
        raise RuntimeError("retained lifecycle counters did not return to zero");
    }
    print("ownership_reentry_passed self_close_rejected=1 releases=1 roots=0 registrations=0 in_flight=0");

    # A callback can call into a second live Rune runtime, whose retained
    # callback re-enters Jac again. Counters expose the nested depth as 2.
    nested_id = retained_open(hold(Handler(call=nested_callback)), dispatch, drop_context);
    outer_id = retained_open(hold(Handler(call=outer_nested_callback)), dispatch, drop_context);
    if retained_click(outer_id) != 73 {
        raise RuntimeError("depth-two nested callback did not return its value");
    }
    if retained_callbacks_in_flight() != 0 or retained_live_roots() != 2 or retained_live_registrations() != 2 {
        raise RuntimeError("nested callback counters did not unwind to 0/2/2");
    }
    if retained_close(outer_id) != 0 or retained_close(nested_id) != 0 {
        raise RuntimeError("could not close both nested runtimes");
    }
    if released != 14 or retained_callbacks_in_flight() != 0 or retained_live_roots() != 0 or retained_live_registrations() != 0 {
        raise RuntimeError("nested callback ownership did not balance");
    }
    print("ownership_nested_passed depth=2 callbacks=2 releases=2 roots=0 registrations=0 in_flight=0");

    # Every dispatch took one share of its token (8 + 2 + 1 + 1 + 2 = 14 callbacks
    # fired) and every registration's last owner dropped exactly once (14 contexts).
    if retained_token_clones() != 14 or retained_token_final_drops() != 14 {
        raise RuntimeError("token clones/final drops are not 14/14");
    }
    print("ownership_tokens_passed clones=14 final_drops=14");
}

def switch_tree {
    kit = Kit.neutral(True);
    toggle = Switch.new(True).label("Rune-kit switch").build(kit).key("switch");
    print("switch_" + str(measure(toggle)));
}

def noop_press -> int {
    return 0;
}

# The Rust view over State::default(), rebuilt from Jac. Typed Color/Theme values
# from rune::tok cross the builder boundary (El.fill / El.color). Theme fields are
# not bound in neojac 0.6.1 (E1030), so theme_bg/theme_text getters stand in.
# Cx is not constructed here: Rune has no public constructor for it.
def themed_tree {
    theme = tok_theme(True);
    accent = tok_accent(0, True);
    bg = theme_bg(theme);
    fg = theme_text(theme);
    tokens = "bg=" + str(bg.hex()) + " text=" + str(fg.hex()) + " accent=" + str(accent.hex());
    reference_tokens = str(themed_reference_tokens());
    if tokens != reference_tokens {
        raise RuntimeError("theme tokens differ: " + tokens + " vs " + reference_tokens);
    }

    pressed = on_press(
        el().key("switch")
            .label("Toggle")
            .size(120.0, 40.0)
            .center()
            .fill(accent)
            .child(text("Toggle").color(fg)),
        noop_press
    );
    top = col().w_full().h_full().gap(12.0).fill(bg);
    top = top.child(text("Rune: off").color(fg));
    top = top.child(pressed);
    top = top.child(Switch.new(False).label("Rune-kit switch").build(Kit.neutral(True)));

    jac_json = str(themed_jac_json(top));
    reference_json = str(themed_reference_json());
    if jac_json != reference_json {
        print("jac_json=" + jac_json);
        print("reference_json=" + reference_json);
        raise RuntimeError("themed accessibility JSON differs from the Rust view");
    }
    print("themed_tree_parity_passed json_bytes=" + str(len(jac_json)) + " " + tokens);
}

with entry {
    facade_tree();
    direct_tree();
    switch_tree();
    themed_tree();

    worker = flow ticker();
    ready_before = ticks();
    ready = 0;
    for attempt in range(50) {
        if ticks() > ready_before {
            ready = 1;
        }
        if ready == 0 {
            sleep(0.01);
        }
    }
    if ready == 0 {
        raise RuntimeError("worker did not reach the pre-wait readiness barrier");
    }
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
