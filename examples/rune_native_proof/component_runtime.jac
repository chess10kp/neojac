"""Factory-driven component conformance through the native C callback boundary."""

import from headless { hl_close, hl_press, hl_pump, hl_submit }
import from native_ui {
    NativeRoot,
    Frame,
    Cell,
    native_root,
    begin_view,
    poll_view,
    component,
    state_cell,
    ref_cell,
    write_cell,
    effect,
    subtree_key,
    submit_view,
    abort_view,
    commit_view,
    dispatch,
    close_root,
}

obj Button {
    has key: str;
    has caption: str;
    has action: Callable[[], int];
}

glob ui = native_root(),
     staged: list[Button] = [],
     shown: list[Button] = [],
     events: list[str] = [];

def expect(ok: bool) -> None {
    if not ok {
        raise RuntimeError("runtime assertion");
    }
}

def counter_hook(root_ui: NativeRoot, frame: Frame) -> Cell[int] {
    return state_cell(root_ui, frame, "count", 0);
}

def counter(parent: Frame, key: str, kind: str) -> Button {
    frame = component(ui, kind, key, parent.identity);
    count = counter_hook(ui, frame);
    last = ref_cell(ui, frame, "last", "");
    caption = key + str(count.read());
    enter = lambda -> Callable[[], None] {
        events.append("+" + caption);
        return lambda -> None { events.append("-" + caption); };
    };
    effect(ui, frame, "watch", [caption], enter);
    action = lambda -> int {
        expect(last.read() == "" or last.read() == key);
        write_cell(last, key);
        write_cell(count, count.read() + 1);
        write_cell(count, count.read() + 1);
        return count.read();
    };
    return Button(key=subtree_key(ui, frame, "action"), caption=caption, action=action);
}

def installed(token: int) -> int {
    expect(token > 0 and token == ui.pending and not ui.schedule.busy);
    shown = staged;
    staged = [];
    commit_view(ui, token);
    return token;
}

def discarded(token: int) -> None {
    abort_view(ui, token);
    staged = [];
}

def press(token: int, index: int) -> int {
    if index < 0 or index >= len(shown) {
        return -1;
    }
    return dispatch(ui, token, shown[index].action);
}

def render(keys: list[str], kind: str = "Counter") -> int {
    token = begin_view(ui);
    try {
        parent = component(ui, "Panel", "", "", 0);
        buttons = [counter(parent, key, kind) for key in keys];
        submit_view(ui, token);
        staged = buttons;
        hl_submit(token, len(buttons), press, installed, discarded);
    } except Exception {
        abort_view(ui, token);
        raise RuntimeError("failed render");
    }
    return token;
}

def check_guards -> None {
    other = native_root();
    token = begin_view(other);
    frame = component(other, "Test", "key");
    value = state_cell(other, frame, "count", 0);
    note = ref_cell(other, frame, "note", "");
    submit_view(other, token);
    commit_view(other, token);
    write_cell(note, "retained");
    expect(not other.schedule.dirty);
    broken = begin_view(other);
    invalid = component(other, "Test", "key");
    ref_cell(other, invalid, "note", "");
    rejected = False;
    try {
        ref_cell(other, invalid, "count", 0);
    } except Exception {
        rejected = True;
    }
    expect(rejected);
    rejected = False;
    try {
        submit_view(other, broken);
    } except Exception {
        rejected = True;
    }
    expect(rejected);
    abort_view(other, broken);
    expect(other.installed == token and value.read() == 0);
    for i in range(51) {
        next_token = begin_view(other);
        next_frame = component(other, "Test", "key");
        current = state_cell(other, next_frame, "count", 0);
        retained = ref_cell(other, next_frame, "note", "");
        expect(retained.read() == "retained");
        submit_view(other, next_token);
        write_cell(value, i);
        commit_view(other, next_token);
        expect(other.schedule.dirty and current.read() == i);
    }
    attempt = begin_view(other);
    rejected = False;
    try {
        write_cell(value, -1);
    } except Exception {
        rejected = True;
    }
    expect(rejected and value.read() == 50);
    submit_view(other, attempt);
    nested = lambda -> int {
        try {
            abort_view(other, attempt);
        } except Exception {
            return 1;
        }
        return 0;
    };
    expect(dispatch(other, other.installed, nested) == 1);
    abort_view(other, attempt);
    close_root(other);
    rejected = False;
    try {
        write_cell(value, 1);
    } except Exception {
        rejected = True;
    }
    expect(rejected);
}

def check_feedback -> None {
    other = native_root();
    for i in range(50) {
        token = begin_view(other);
        frame = component(other, "Loop", "");
        count = state_cell(other, frame, "count", 0);
        effect(
            other,
            frame,
            "loop",
            [str(i)],
            lambda -> Callable[[], None] {
                write_cell(count, count.read() + 1);
                return lambda -> None {};
            },
        );
        submit_view(other, token);
        commit_view(other, token);
        expect(other.schedule.dirty);
    }
    rejected = False;
    try {
        begin_view(other);
    } except Exception {
        rejected = True;
    }
    expect(rejected);
    close_root(other);
}

def check_failures -> None {
    other = native_root();
    token = begin_view(other);
    frame = component(other, "Test", "key");
    flag = state_cell(other, frame, "flag", True);
    title = state_cell(other, frame, "title", "hello");
    fraction = state_cell(other, frame, "ratio", 1.0);
    calls: list[str] = [];
    effect(
        other,
        frame,
        "bad",
        [],
        lambda -> Callable[[], None] {
            calls.append("bad");
            raise RuntimeError("entry failed");
        },
    );
    effect(
        other,
        frame,
        "good",
        [],
        lambda -> Callable[[], None] {
            calls.append("good");
            return lambda -> None {
                calls.append("exit");
                raise RuntimeError("cleanup failed");
            };
        },
    );
    effect(
        other,
        frame,
        "last",
        [],
        lambda -> Callable[[], None] { return lambda -> None { calls.append("last"); }; },
    );
    submit_view(other, token);
    failed = False;
    try {
        commit_view(other, token);
    } except Exception {
        failed = True;
    }
    expect(failed and calls == ["bad", "good"] and other.installed == token);
    write_cell(flag, False);
    write_cell(title, "world");
    write_cell(fraction, 2.5);
    expect(not flag.read() and title.read() == "world" and fraction.read() == 2.5);
    attempt = begin_view(other);
    candidate = component(other, "Test", "key");
    rejected = False;
    try {
        submit_view(other, attempt);
    } except Exception {
        rejected = True;
    }
    expect(rejected);
    abort_view(other, attempt);
    failed = False;
    try {
        close_root(other);
    } except Exception {
        failed = True;
    }
    close_root(other);
    expect(failed and calls == ["bad", "good", "exit", "last"]);
}

def check_namespaces -> None {
    other = native_root();
    token = begin_view(other);
    a = component(other, "Panel", "a");
    b = component(other, "Panel", "b");
    left = component(other, "Label", "", a.identity, 1);
    right = component(other, "Label", "", b.identity, 1);
    expect(subtree_key(other, left, "same") != subtree_key(other, right, "same"));
    rejected = False;
    try {
        subtree_key(other, left, "same");
    } except Exception {
        rejected = True;
    }
    expect(rejected);
    rejected = False;
    try {
        state_cell(other, left, "list", [1]);
    } except Exception {
        rejected = True;
    }
    expect(rejected);
    abort_view(other, token);
    close_root(other);
}

def check_poll -> None {
    other = native_root();
    missing = lambda (token: int) -> None {};
    failed = lambda (token: int) -> None {
        submit_view(other, token);
        raise RuntimeError("queue unavailable");
    };
    for publish in [missing, failed] {
        rejected = False;
        try {
            poll_view(other, publish);
        } except Exception {
            rejected = True;
        }
        expect(rejected and other.pending == 0 and other.schedule.dirty);
    }
    queue = lambda (token: int) -> None {
        frame = component(other, "Counter", "main");
        count = state_cell(other, frame, "count", 0);
        effect(
            other,
            frame,
            "startup",
            [],
            lambda -> Callable[[], None] {
                write_cell(count, count.read() + 1);
                write_cell(count, count.read() + 1);
                expect(poll_view(other, missing) == 0);
                return lambda -> None {};
            },
        );
        submit_view(other, token);
    };
    first = poll_view(other, queue);
    expect(first > 0 and poll_view(other, missing) == 0);
    commit_view(other, first);
    second = poll_view(other, queue);
    expect(second == first + 1);
    commit_view(other, second);
    expect(poll_view(other, missing) == 0);
    close_root(other);
    expect(poll_view(other, missing) == 0);
}

with entry {
    check_poll();
    check_failures();
    check_namespaces();
    check_guards();
    check_feedback();
    first = render(["A", "B"]);
    expect(len(events) == 0 and hl_press(0) == -1);
    expect(hl_pump() == first);
    expect(hl_press(2) == -1);
    expect(events == ["+A0", "+B0"]);
    expect(hl_press(0) == 2 and hl_press(0) == 4 and ui.schedule.dirty);
    expect(shown[0].caption == "A0");
    previous = shown[0];
    second = render(["B", "A"]);
    expect(len(events) == 2 and not ui.schedule.dirty);
    expect(hl_pump() == second);
    expect(shown[1].key == previous.key and shown[1].caption == "A4");
    expect(events == ["+A0", "+B0", "-A0", "+A4"]);
    rejected = False;
    try {
        dispatch(ui, first, previous.action);
    } except Exception {
        rejected = True;
    }
    expect(rejected);
    failed = False;
    try {
        render(["A", "A"]);
    } except Exception {
        failed = True;
    }
    expect(failed and ui.pending == 0 and hl_press(1) == 6);
    third = render(["A"], "Replacement");
    expect(hl_pump() == third and shown[0].caption == "A0");
    expect(events == ["+A0", "+B0", "-A0", "+A4", "-B0", "-A4", "+A0"]);
    render(["discard"]);
    hl_close();
    expect(ui.pending == 0 and len(events) == 7);
    close_root(ui);
    close_root(ui);
    expect(len(events) == 8 and events[7] == "-A0" and not ui.schedule.dirty);
    print(events);
    print("component runtime passed");
}
