"""The themed view as a window program, for a pixel comparison with Rust.

Rune's own tooling flags (--snap, --size) render the tree it is given and exit,
so the same flags on the Rust reference and on this program give two PNGs of the
same view; verify.py requires them to be byte-identical. Unlike the
accessibility JSON, a PNG contains the fill and text colours. This repeats the
tree-building lines of all_gates.jac's themed_tree on purpose: that file checks
JSON and tokens, this one checks pixels.
"""

import from native {
    col,
    el,
    text,
    Kit,
    Switch,
    tok_theme,
    theme_bg,
    theme_text,
    tok_accent,
    on_press,
    stage_window,
    run_staged_window,
}

def noop_press -> int {
    return 0;
}

with entry {
    theme = tok_theme(True);
    accent = tok_accent(0, True);
    bg = theme_bg(theme);
    fg = theme_text(theme);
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
    stage_window(top, 5.0);
    run_staged_window();
}
