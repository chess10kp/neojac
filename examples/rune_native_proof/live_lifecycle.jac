"""Rune binding for the shared keyed lifecycle component."""

import from desktop {
    El,
    col,
    el,
    on_press,
    run_staged_window,
    stage_window_revision,
    text,
    update_window_revision,
    window_close_probe,
    window_press_probe,
    window_press_releases,
    window_repaint_marker,
}
import from lifecycle { Binding, Mount, acknowledge, finish, require, start }
import from lifecycle_component_generated { PressDesc, describe_lifecycle }

def binding -> Binding {
    return Binding(submit=submit, releases=window_press_releases);
}

def render_button(desc: PressDesc) -> El {
    button = el().key(desc.key).size(220.0, 40.0).center().child(text(desc.caption));
    return window_repaint_marker(button, desc.changed);
}

def submit(rows: list[Mount], revision: int, token: int) -> None {
    desc = describe_lifecycle(binding(), rows, revision, token);
    slots = col().gap(8.0);
    for row in desc.rows {
        slots = slots.child(on_press(render_button(row), row.handler));
    }
    for i in range(len(desc.rows), 2) {
        slots = slots.child(el().size(220.0, 40.0));
    }
    button = render_button(desc.control);
    handler = desc.control.handler;
    action = lambda -> int {
        require(revision != 3 or not window_close_probe(), "WM close must leave rows mounted");
        return handler();
    };
    if revision == 99 {
        button = window_press_probe(button, action);
    } else {
        button = on_press(button, action);
    }
    tree = el().w_full().h_full().center().child(slots.child(button));
    if revision == 0 {
        stage_window_revision(tree, 16.0, token, acknowledge);
    } else {
        update_window_revision(tree, token, acknowledge);
    }
}

with entry {
    start(binding());
    wait flow run_staged_window();
    finish(binding(), window_close_probe());
}
