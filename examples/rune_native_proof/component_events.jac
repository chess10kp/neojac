"""Owned typed input from a retained Rune scene and its cloned handlers."""

import from desktop {
    ComponentHost,
    EventScope,
    KeySnapshot,
    PointerSnapshot,
    PasteSnapshot,
    WheelSnapshot,
    MagnifySnapshot,
    RotateSnapshot,
    FileDropSnapshot,
    El,
    clone_event_tree,
    el,
}
import from event_handlers { EventHandlers }
import from native_ui {
    NativeRoot,
    native_root,
    begin_view,
    component,
    submit_view,
    commit_view,
    close_root,
}

obj Captures {
    has keys: list[KeySnapshot],
        presses: list[PointerSnapshot],
        moves: list[PointerSnapshot],
        pastes: list[PasteSnapshot],
        wheels: list[WheelSnapshot],
        magnifications: list[MagnifySnapshot],
        rotations: list[RotateSnapshot],
        drops: list[FileDropSnapshot],
        focus: list[bool],
        errors: list[str];
}

def expect(ok: bool, message: str) -> None {
    if not ok {
        raise RuntimeError(message);
    }
}

def sensor(ui: NativeRoot, token: int, scope: EventScope, record: Captures) -> El {
    component(ui, "Sensor", "main");
    events = EventHandlers(ui, token, scope, record.errors);
    target = el().key("input").focusable(True).size(320.0, 240.0);
    key = lambda (value: KeySnapshot) -> int {
        if value.text() == "throw" {
            raise RuntimeError("handler");
        }
        record.keys.append(value);
        return 1;
    };
    down = lambda (value: PointerSnapshot) -> int {
        record.presses.append(value);
        return 1;
    };
    moved = lambda (value: PointerSnapshot) -> int {
        record.moves.append(value);
        return 1;
    };
    pasted = lambda (value: PasteSnapshot) -> int {
        record.pastes.append(value);
        return 1;
    };
    wheel = lambda (value: WheelSnapshot) -> int {
        if value.dx() < 0.0 {
            raise RuntimeError("wheel handler");
        }
        record.wheels.append(value);
        return 1;
    };
    magnify = lambda (value: MagnifySnapshot) -> int {
        record.magnifications.append(value);
        return 1;
    };
    rotate = lambda (value: RotateSnapshot) -> int {
        record.rotations.append(value);
        return 1;
    };
    drop = lambda (value: FileDropSnapshot) -> int {
        record.drops.append(value);
        return 1;
    };
    focused = lambda (value: bool) -> int {
        record.focus.append(value);
        return 1;
    };
    target = events.on_key(target, key);
    target = events.on_any_press(target, down);
    target = events.on_move(target, moved);
    target = events.on_paste(target, pasted);
    target = events.on_wheel(target, wheel);
    target = events.on_magnify(target, magnify);
    target = events.on_rotate(target, rotate);
    target = events.on_drop_files(target, drop);
    return events.on_focus(target, focused);
}

def test_events -> None {
    ui = native_root();
    owner = ComponentHost.new(320.0, 240.0);
    other = ComponentHost.new(320.0, 240.0);
    ack = lambda (revision: int) -> int {
        commit_view(ui, revision);
        return revision;
    };
    independent = lambda (revision: int) -> int { return revision; };
    record = Captures([], [], [], [], [], [], [], [], [], []);
    original = EventScope.new();
    replacement = EventScope.new();
    sample = "a\x00日🎵";
    path = "/tmp/rune-input-日本語.txt";
    try {
        token = begin_view(ui);
        tree = sensor(ui, token, original, record);
        copy = clone_event_tree(tree);
        submit_view(ui, token);
        expect(original.install(owner, tree, token, ack), "install");
        expect(original.active() and original.retained() == 9, "retained handlers");
        expect(not original.install(other, el(), token, independent), "single use");
        expect(other.install(copy, token, independent), "clone");
        expect(other.focus("input"), "clone focus");
        other.send_text_key("leak", False);
        expect(other.send_wheel(64.0, 72.0, 2.0, 3.0, True, "Moved"), "clone wheel");
        expect(other.send_drop_file(64.0, 72.0, path), "clone drop");
        expect(other.send_magnify(64.0, 72.0, 0.125, "Began"), "clone pinch");
        expect(other.send_rotate(64.0, 72.0, 15.0, "Began"), "clone rotation");
        expect(
            len(record.magnifications) == 0 and len(record.rotations) == 0, "gesture clone rejected"
        );
        expect(len(record.keys) == 0 and len(record.focus) == 0, "wrong host");
        expect(len(record.wheels) == 0 and len(record.drops) == 0, "spatial clone rejected");
        expect(owner.move_pointer(64.0, 72.0), "move before focus");
        expect(owner.send_wheel(64.0, 72.0, 2.0, 3.0, True, "Moved"), "wheel before focus");
        expect(owner.send_drop_file(64.0, 72.0, path), "drop before focus");
        expect(not owner.send_drop_file(64.0, 72.0, ""), "empty path rejected");
        expect(len(record.wheels) == 1 and len(record.drops) == 1, "spatial input");
        wheel = record.wheels[0];
        expect(wheel.dx() == 2.0 and wheel.dy() == 3.0, "wheel delta");
        expect(wheel.x() == 64.0 and wheel.y() == 72.0, "wheel local coordinates");
        expect(wheel.phase() == "Moved" and wheel.precise(), "wheel metadata");
        expect(record.drops[0].count() == 1, "drop path count");
        expect(str(record.drops[0].path(0).unwrap()) == path, "drop path");
        expect(
            record.drops[0].path(-1).is_none() and record.drops[0].path(1).is_none(), "drop bounds"
        );
        expect(owner.send_magnify(64.0, 72.0, 0.125, "Began"), "pinch began");
        expect(owner.send_rotate(64.0, 72.0, 15.0, "Began"), "rotation began");
        expect(owner.send_magnify(96.0, 60.0, -0.25, "Moved"), "pinch moved");
        expect(owner.send_rotate(96.0, 60.0, -30.0, "Moved"), "rotation moved");
        expect(owner.send_magnify(96.0, 60.0, 0.0, "Ended"), "pinch ended");
        expect(owner.send_rotate(96.0, 60.0, 0.0, "Ended"), "rotation ended");
        expect(
            len(record.magnifications) == 3 and len(record.rotations) == 3,
            "gesture phases delivered",
        );
        expect(
            record.magnifications[0].phase() == "Began"
                and record.magnifications[2].phase() == "Ended",
            "pinch phases",
        );
        expect(
            record.rotations[0].phase() == "Began" and record.rotations[2].phase() == "Ended",
            "rotation phases",
        );
        expect(
            record.magnifications[1].phase() == "Moved"
                and record.magnifications[1].delta() == -0.25,
            "pinch delta",
        );
        expect(
            record.rotations[1].phase() == "Moved" and record.rotations[1].degrees() == -30.0,
            "rotation delta",
        );
        expect(
            record.magnifications[1].x() == 96.0 and record.magnifications[1].y() == 60.0,
            "pinch coordinates",
        );
        expect(
            record.rotations[1].x() == 96.0 and record.rotations[1].y() == 60.0,
            "rotation coordinates",
        );
        expect(not record.magnifications[0].wheel(), "pinch source");
        expect(owner.focus("input"), "focus");
        expect(owner.send_text_key("throw", False), "inject failure");
        expect(len(record.errors) == 1 and not ui.schedule.busy, "failure boundary");
        expect("handler" in record.errors[0], "reported exception");
        expect(owner.send_text_key("日", True), "inject key");
        expect(owner.paste(sample), "paste");
        owner.click("input");
        expect(owner.send_wheel(64.0, 72.0, -2.0, 3.0, True, "Moved"), "inject wheel failure");
        expect(len(record.errors) == 2 and "wheel handler" in record.errors[1], "wheel error");
        expect(not ui.schedule.busy, "wheel error clears dispatch");
        expect(len(record.focus) > 0 and record.focus[0], "focus event");
        expect(len(record.keys) == 1 and record.keys[0].kind() == "Text", "key event");
        expect(record.keys[0].shift() and not record.keys[0].repeat(), "modifiers");
        expect(len(record.moves) > 0 and record.moves[0].window_x() == 64.0, "local move");
        expect(len(record.presses) == 1 and record.presses[0].primary(), "button");
        expect(record.presses[0].pressing() and record.presses[0].x() == 160.0, "press");
        expect(len(record.pastes) == 1 and record.pastes[0].byte_len() == 9, "paste length");
        print("typed events passed");
        next_token = begin_view(ui);
        next_tree = sensor(ui, next_token, replacement, record);
        submit_view(ui, next_token);
        expect(replacement.install(owner, next_tree, next_token, ack), "replace");
        expect(not original.active() and original.retained() == 9, "clone ownership");
        other.close();
        expect(original.retained() == 0, "last clone");
        expect(owner.focus("input") and owner.send_text_key("next", False), "replacement");
        expect(len(record.keys) == 2 and record.keys[1].text() == "next", "next handler");
        expect(owner.send_wheel(20.0, 30.0, 5.0, 6.0, False, "Began"), "replacement wheel");
        expect(owner.send_drop_file(20.0, 30.0, path), "replacement drop");
        expect(len(record.wheels) == 2, "replacement wheel delivered");
        expect(record.wheels[1].phase() == "Began", "replacement gesture started");
        expect(len(record.drops) == 2, "replacement drop delivered");
        expect(owner.send_magnify(64.0, 72.0, 0.5, "Began"), "replacement pinch");
        expect(owner.send_rotate(64.0, 72.0, 45.0, "Began"), "replacement rotation");
        expect(
            len(record.magnifications) == 4 and len(record.rotations) == 4, "replacement gestures"
        );
        replacement.retire();
        owner.send_magnify(64.0, 72.0, 0.0, "Ended");
        owner.send_rotate(64.0, 72.0, 0.0, "Ended");
        expect(
            len(record.magnifications) == 4 and len(record.rotations) == 4, "gesture retirement"
        );
        owner.send_text_key("late", True);
        owner.send_wheel(20.0, 30.0, 0.0, 0.0, False, "Ended");
        owner.send_drop_file(20.0, 30.0, path);
        expect(len(record.keys) == 2 and len(record.errors) == 2, "retirement");
        expect(len(record.wheels) == 2 and len(record.drops) == 2, "spatial retirement");
        withdrawn = EventScope.new();
        cancel_ack = lambda (revision: int) -> int {
            withdrawn.retire();
            return revision;
        };
        expect(not withdrawn.install(owner, el(), next_token + 1, cancel_ack), "ack revoked");
        expect(not owner.move_pointer(10.0, 10.0), "revoked install closes host");
        expect(not owner.send_wheel(10.0, 10.0, 1.0, 2.0, False, "Moved"), "closed wheel");
        expect(not owner.send_drop_file(10.0, 10.0, path), "closed drop");
        expect(not owner.send_magnify(10.0, 10.0, 0.25, "Began"), "closed pinch");
        expect(not owner.send_rotate(10.0, 10.0, 15.0, "Began"), "closed rotation");
    } finally {
        owner.close();
        other.close();
        close_root(ui);
    }
    expect(replacement.retained() == 0 and not replacement.active(), "teardown");
    expect(record.keys[0].text() == "日" and record.pastes[0].text() == sample, "owned text");
    expect(record.presses[0].window_y() == 120.0, "owned pointer");
    expect(record.wheels[0].dy() == 3.0, "owned wheel");
    expect(str(record.drops[0].display_path(0).unwrap()) == path, "owned file drop");
    expect(record.magnifications[0].delta() == 0.125, "owned pinch");
    expect(record.rotations[0].degrees() == 15.0, "owned rotation");
    print("event lifetime passed");
}

with entry {
    test_events();
}
