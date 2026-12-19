"""Common headless calls for the Rust and Jac conformance tests."""
from runtime_controls import FLAGS, COUNTS, SWITCHES, ROOT, bindings
import re


def cases():
    yield "set_viewport(0.0, 100.0, 1.0)", False
    yield "set_viewport(360.0, 180.0, 1.5)", True
    yield "set_safe_area(0.0, 0.0, 0.0, 0.0)", True
    yield "set_safe_area(0.0, -1.0, 0.0, 0.0)", False
    for name in SWITCHES:
        yield name + "(true)", True
    for name in ("set_titlebar_inset", "set_native_titlebar_band", "set_reveal_fps"):
        yield name + "(10.0)", True
    yield 'set_language("de-DE")', True
    yield 'set_emoji_family("Symbols")', True
    yield 'set_font_families("Sans", "Mono")', True
    yield "invalidate()", True
    yield "step_frame(-1.0)", False
    yield "step_frame(0.0)", True
    yield "settle_all()", True
    for name, value in {
        "window_width": "360.0", "window_height": "180.0", "window_scale": "1.5",
        "zoom": "1.0", "input_scale": "1.5", "reveal_fps": "10.0",
        "font_sans": '"Sans"', "font_mono": '"Mono"', "emoji_family": '"Symbols"',
    }.items():
        yield name + "()", value
    yield "clear_emoji_family()", True
    yield "emoji_family()", '""'
    for name in FLAGS + ["has_popup", "has_file_dialog", "has_selection", "has_tooltip"]:
        if name in ("overlay_scroll_bars", "live_pending", "tracing", "has_pending_input"):
            yield name + "()", None
        else:
            yield name + "()", "true" if "set_" + name in SWITCHES else "false"
    for name in COUNTS:
        yield name + "_count()", None
    yield "has_deadline()", None
    yield "content_height()", None
    yield "a11y_json()", None
    yield 'has_element("box")', "true"
    yield 'has_element("missing")', "false"
    yield 'contains_point("box", 80.0, 60.0)', "true"
    yield 'contains_point("box", -1.0, -1.0)', "false"
    yield "pointer_move(80.0, 60.0)", True
    yield "has_pointer()", "true"
    for op in ("pointer_down", "pointer_up", "secondary_down", "secondary_up", "smart_magnify"):
        yield op + "(80.0, 60.0)", True
    for op in ("pointer_motion(0.0, 0.0)", "cancel_pointer()", "wheel_began()",
               "wheel(80.0, 60.0, 1.0)", "wheel_xy(80.0, 60.0, 0.0, 1.0)", "wheel_ended()",
               "fling(80.0, 60.0, 1.0)", "fling_xy(80.0, 60.0, 0.0, 1.0)",
               "pointer_leave()", "finish_composition()", "drag_files_leave()"):
        yield op, True
    yield "close()", True
    yield "step_frame(0.0)", False
    yield "window_width()", "closed"


def generate():
    rust = ['''#[test]
fn headless_controls() {
    let host = ComponentHost::new(320., 160.);
    assert!(host.install(el().key("box").w_full().h_full(), 1, |id| id));''']
    jac = ['''import from desktop { ComponentHost, el }

def require(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

with entry {
    host = ComponentHost.new(320.0, 160.0);
    tree = el().key("box").w_full().h_full();
    require(host.install(tree, 1, lambda (token: int) -> int { return token; }), "install");''']
    seen = set()
    for i, (op, value) in enumerate(cases()):
        name = op.split("(")[0]
        seen.add(name)
        call = "host." + op
        native = call
        source = call.replace("(true)", "(True)")
        if isinstance(value, bool):
            expr = source if value else "not " + source
            check = f'assert!({"" if value else "!"}{native});'
        elif value is None or value == "closed":
            expr = source + (".is_some()" if value is None else ".is_none()")
            check = f'assert!({native}.is_{"some" if value is None else "none"}());'
        else:
            result = source + ".unwrap()"
            if value.startswith('"'):
                result = f"str({result})"
            expr = result + " == " + {"true": "True", "false": "False"}.get(value, value)
            literal = value + ".to_owned()" if value.startswith('"') else value
            check = f'assert_eq!({native}, Some({literal}));'
        rust.append("    " + check)
        jac.append(f'    require({expr}, "{i} {name}");')
    required = set(re.findall(r"pub fn (\w+)\(", bindings()))
    if seen != required | {"close"}:
        raise ValueError(seen ^ required)
    jac.append(f'    print("{len(required)} component host controls passed");')
    return {"controls.jac": "\n".join(jac) + "\n}\n", "controls_test.rs": "\n".join(rust) + "\n}\n"}


if __name__ == "__main__":
    for name, data in generate().items():
        (ROOT / name).write_text(data)
