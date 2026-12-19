"""Call re-exported Rune and Kit functions directly from Jac."""
import from desktop {
    El,
    tok_accent,
    layout_finite,
    function_kit,
    function_shape,
    function_edit,
    function_text_style,
    function_ordering_is_less,
    native_auto_grow,
    native_body_text,
    native_canvas,
    native_col,
    native_commit_generation,
    native_el,
    native_hairline,
    native_is_headless,
    native_natural_cmp,
    native_overlay_text,
    native_popup_menu_supported,
    native_quitting,
    native_row,
    native_rule,
    native_spacer,
    native_text,
    native_text_input,
    native_thread_cpu_ns,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

def finite(tree: El) -> bool {
    return layout_finite(tree.key("switch"));
}

with entry {
    check(native_commit_generation() == 0, "fresh thread");
    check(
        finite(
            native_col().child(native_row().child(native_el()).child(native_spacer())).child(
                native_text("Rune native")
            ),
        ),
        "layout factories",
    );
    check(native_commit_generation() > 0, "layout recorded a commit");
    check(finite(native_hairline(tok_accent(1, True))), "hairline");
    check(finite(native_rule(1.0, tok_accent(1, True))), "border rule");
    check(finite(native_canvas(function_shape())), "canvas");
    check(
        finite(native_auto_grow(native_text_input(function_edit(), function_text_style()), 1, 3)),
        "auto grow",
    );
    check(finite(native_body_text(function_kit(), "Body")), "body text");
    check(finite(native_overlay_text(function_kit(), "Overlay")), "overlay text");
    check(function_ordering_is_less(native_natural_cmp("item2", "item10")), "natural order");
    check(not native_is_headless(), "no tooling headless session");
    check(not native_popup_menu_supported(), "Linux native popup support");
    check(not native_quitting(), "no quit in progress");
    check(native_thread_cpu_ns().is_some(), "thread CPU clock");
    print("Rune root functions passed");
}
