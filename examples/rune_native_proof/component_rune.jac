"""Rune headless frames, typed direct builders and a Jac counter factory."""

import sys;
import from builder_matrix { run_builders }
import from desktop {
    El,
    col,
    el,
    text,
    ComponentHost,
    ComponentScene,
    stage_component_window,
    update_window_revision,
    run_staged_window,
    on_press,
    Kit,
    Switch,
    measure,
}
import from native_ui {
    native_root,
    poll_view,
    abort_view,
    begin_view,
    component,
    state_cell,
    write_cell,
    effect,
    subtree_key,
    submit_view,
    commit_view,
    dispatch,
    close_root,
}

glob ui = native_root(),
     target: str = "",
     history: list[str] = [];

def installed(token: int) -> int {
    commit_view(ui, token);
    return token;
}

def counter(token: int) -> El {
    frame = component(ui, "Counter", "main");
    key = subtree_key(ui, frame, "switch");
    target = key;
    count = state_cell(ui, frame, "count", 0);
    caption = str(count.read());
    effect(
        ui,
        frame,
        "log",
        [caption],
        lambda -> Callable[[], None] {
            history.append("+" + caption);
            return lambda -> None { history.append("-" + caption); };
        },
    );
    increment = lambda -> int {
        write_cell(count, count.read() + 1);
        return count.read();
    };
    action = lambda -> int { return dispatch(ui, token, increment); };
    title = text(caption).nowrap().selectable(False).truncate().opacity(0.9);
    button = el().key(key).label("Count").size(120.0, 40.0).center().child(title);
    button = button.focusable(True).disabled(False).aria_disabled(False).busy(False);
    button = button.invalid(False).read_only(False).checked(False).required(False);
    button = button.radius(6.0).clip_rounded(6.0).pixel_snap(True).instant_changes();
    button = button.scale(1.0).rotate(0.0).offset(0.0, 0.0).scroll_margin(2.0);
    panel = col().w_full().h_full().items_center().justify_center().gap(4.0);
    panel = panel.px(8.0).py(8.0).min_w(160.0).min_h(80.0).child(on_press(button, action));
    submit_view(ui, token);
    return panel;
}

def editor_gate -> None {
    owner = ComponentHost.new(320.0, 240.0);
    other = ComponentHost.new(320.0, 240.0);
    id = owner.editor("a🎵z");
    ack = lambda (revision: int) -> int { return revision; };
    try {
        if other.editor_valid(id) or owner.editor_select(id, 1, 2) {
            raise RuntimeError("invalid editor access");
        }
        if not owner.editor_select(id, 1, 5) or str(owner.editor_selected(id)) != "🎵" {
            raise RuntimeError("invalid byte selection");
        }
        owner.editor_insert(id, "ø");
        if str(owner.take_editor_change(id)) != "aøz" {
            raise RuntimeError("selection replacement");
        }
        owner.editor_replace(id, "");
        if not owner.editor_changed(id) or str(owner.take_editor_change(id)) != "" {
            raise RuntimeError("missing empty update");
        }
        for revision in range(1, 3) {
            scene = ComponentScene.new(col()).input(id, "field", "Name", Kit.neutral(True));
            if not owner.install_scene(scene, revision, ack) {
                raise RuntimeError("editor install");
            }
            if revision == 1 {
                owner.focus("field");
                owner.paste("abc");
                if str(owner.take_editor_change(id)) != "abc" {
                    raise RuntimeError("paste");
                }
            }
        }
        owner.preedit("に");
        if not owner.editor_composing(id) or str(owner.editor_text(id)) != "abc" {
            raise RuntimeError("uncommitted composition");
        }
        owner.commit_text("日");
        print(owner.take_editor_change(id));
    } finally {
        owner.close();
        other.close();
    }
    if owner.editor_valid(id) {
        raise RuntimeError("editor outlived root");
    }
}

def publish_window(token: int) -> None {
    tree = counter(token);
    update_window_revision(tree, token, installed);
}

def poll_window -> int {
    if ui.installed >= 5 {
        return -1;
    }
    return poll_view(ui, publish_window);
}

def run_counter_window -> None {
    try {
        token = begin_view(ui);
        tree = counter(token);
        if not stage_component_window(tree, token, installed, poll_window) {
            raise RuntimeError("window staging failed");
        }
        wait flow run_staged_window();
    } finally {
        if ui.pending > 0 {
            abort_view(ui, ui.pending);
        }
        close_root(ui);
    }
    print(history);
}

def run_headless -> None {
    host = ComponentHost.new(320.0, 240.0);
    try {
        for turn in range(5) {
            if not ui.schedule.dirty {
                raise RuntimeError("missed update");
            }
            token = begin_view(ui);
            tree = counter(token);
            if not host.install(tree, token, installed) or ui.installed != token {
                raise RuntimeError("failed installation");
            }
            if turn < 4 {
                print(host.click(target));
            }
        }
    } finally {
        host.close();
        if ui.pending > 0 {
            abort_view(ui, ui.pending);
        }
        close_root(ui);
    }
    if host.click(target) != -1 {
        raise RuntimeError("late event");
    }
    print(history);
    kit = Kit.neutral(True);
    toggle = Switch.new(True).label("Enabled").build(kit).key("switch");
    print(measure(toggle));
    print(run_builders());
    editor_gate();
}

with entry {
    if len(sys.argv) > 1 and sys.argv[1] == "--window" {
        run_counter_window();
    } else {
        run_headless();
    }
}
