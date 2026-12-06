"""The headless tree and wait cases in one program: the facade tree, the direct
`El` builders, a rune-kit `Kit`/`Switch` built from Jac, worker progress during
a foreign wait (a barrier on the worker's own counter), and a themed tree whose
accessibility JSON must equal the Rust view's byte-for-byte.

Callback ownership lives in `ownership.jac` and `late_work.jac`, nested waits
in `nested_wait.jac`, pixels in `snap_tree.jac`. One build per program keeps the
cache small on a 20 GiB machine; `verify.py` reads the lines each prints.
`tree.jac`, `direct_tree.jac` and `foreign_wait.jac` remain as separate repros.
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
    pump_until,
    tick,
    ticks,
}
import from time { sleep }


obj Handler {
    has call: Callable[[], int];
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
    # Barrier, not a sleep: Rune pumps until the worker's own counter has
    # advanced five times, and fails on a bounded timeout.
    frames = wait flow pump_until(before + 5, u64(5000));
    during = ticks() - before;
    wait worker;
    if frames < 0 or during < 5 {
        raise RuntimeError("worker did not progress during the Rune wait");
    }
    print("foreign_wait_passed frames=" + str(frames) + " ticks_during=" + str(during));

}
