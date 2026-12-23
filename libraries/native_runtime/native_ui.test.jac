glob log: list[str] = [];

def _publish(ui: NativeRoot, label: str, layout: bool) -> int;
def _fails(attempt: Callable[[], None]) -> bool;

node Room {
    has name: str;
}

node Note {
    has text: str,
        seen: bool = False;
}

walker Tally {
    has unseen: int = 0;

    can enter_room with Room entry {
        visit [-->];
    }

    can count_note with Note entry {
        if not here.seen {
            here.seen = True;
            self.unseen += 1;
        }
    }
}

walker Publish {
    has cell: Cell[int];

    can post with Note entry {
        write_cell(self.cell, 7);
    }
}

node Dock {}

node Pipe {
    has name: str,
        open: bool = True;
}

walker Shut {
    can enter_dock with Dock entry {
        visit [-->];
    }

    can close_pipe with Pipe entry {
        if here.open {
            here.open = False;
            log.append("shut " + here.name);
        }
    }
}

def _room_view(ui: NativeRoot, room: Room, token: int) -> int;
def _dock_view(ui: NativeRoot, dock: Dock, label: str, token: int);

impl _publish(ui: NativeRoot, label: str, layout: bool) -> int {
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    enter = lambda -> Callable[[], None] {
        log.append("+" + label);
        return lambda { log.append("-" + label); };
    };
    if layout {
        layout_effect(ui, frame, "fx", [label], enter);
    } else {
        effect(ui, frame, "fx", [label], enter);
    }
    submit_view(ui, token);
    return token;
}

impl _fails(attempt: Callable[[], None]) -> bool {
    try {
        attempt();
    } except Exception {
        return True;
    }
    return False;
}

test "an effect starts at its commit, before anything is shown" {
    ui = native_root();
    token = _publish(ui, "a", False);
    commit_view(ui, token);
    assert log == ["+a"];
    assert ui.shown == 0;
    assert ui.installed == token;
}

test "a changed effect cleans up, then enters" {
    ui = native_root();
    commit_view(ui, _publish(ui, "a", False));
    commit_view(ui, _publish(ui, "b", False));
    assert log == ["+a", "-a", "+b"];
}

test "an unchanged effect keeps running" {
    ui = native_root();
    commit_view(ui, _publish(ui, "a", False));
    commit_view(ui, _publish(ui, "a", False));
    assert log == ["+a"];
}

test "a layout effect waits for its revision to show, then runs once" {
    ui = native_root();
    token = _publish(ui, "x", True);
    commit_view(ui, token);
    assert log == [];
    mark_shown(ui, token);
    assert log == ["+x"];
    mark_shown(ui, token);
    assert log == ["+x"];
}

test "a layout effect of a replaced revision never runs" {
    ui = native_root();
    first = _publish(ui, "a", True);
    commit_view(ui, first);
    second = _publish(ui, "b", True);
    commit_view(ui, second);
    mark_shown(ui, first);
    assert log == [];
    mark_shown(ui, second);
    assert log == ["+b"];
}

test "close runs the cleanup of a shown layout effect and drops one that never showed" {
    ui = native_root();
    shown = _publish(ui, "a", True);
    commit_view(ui, shown);
    mark_shown(ui, shown);
    close_root(ui);
    assert log == ["+a", "-a"];
    other = native_root();
    commit_view(other, _publish(other, "b", True));
    close_root(other);
    assert log == ["+a", "-a"];
    assert other.waiting == [];
}

test "a handler of the shown revision and of the installed one both run" {
    ui = native_root();
    first = _publish(ui, "a", False);
    commit_view(ui, first);
    mark_shown(ui, first);
    second = _publish(ui, "b", False);
    commit_view(ui, second);
    handler = lambda -> int { return 7; };
    assert dispatch(ui, first, handler) == 7;
    assert dispatch(ui, second, handler) == 7;
    assert _fails(lambda { dispatch(ui, second + 1, handler); });
}

test "a handler of a revision that never showed and was replaced does not run" {
    ui = native_root();
    first = _publish(ui, "a", False);
    commit_view(ui, first);
    second = _publish(ui, "b", False);
    commit_view(ui, second);
    third = _publish(ui, "c", False);
    commit_view(ui, third);
    handler = lambda -> int { return 7; };
    assert _fails(lambda { dispatch(ui, first, handler); });
    assert _fails(lambda { dispatch(ui, second, handler); });
    assert dispatch(ui, third, handler) == 7;
}

test "a write to a removed frame does nothing, and to one never mounted fails" {
    ui = native_root();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    cell = state_cell(ui, frame, "n", 0);
    submit_view(ui, token);
    assert _fails(lambda { write_cell(cell, 1); });
    commit_view(ui, token);
    write_cell(cell, 2);
    assert cell.read() == 2;
    gone = begin_view(ui);
    other = component(ui, "box", "b");
    submit_view(ui, gone);
    commit_view(ui, gone);
    write_cell(cell, 3);
    assert cell.read() == 2;
}

test "a lazy cell is made once for each mount and kept across renders" {
    ui = native_root();
    made: list[str] = [];
    make = lambda -> list[int] {
        made.append("x");
        return [len(made)];
    };
    for _ in range(2) {
        token = begin_view(ui);
        cell = lazy_cell(ui, component(ui, "box", "a"), "v", make);
        submit_view(ui, token);
        commit_view(ui, token);
        assert cell.read() == [1];
    }
    gone = begin_view(ui);
    submit_view(ui, gone);
    commit_view(ui, gone);
    token = begin_view(ui);
    cell = lazy_cell(ui, component(ui, "box", "a"), "v", make);
    submit_view(ui, token);
    commit_view(ui, token);
    assert cell.read() == [2];
}

test "a revision that is not installed cannot be marked shown" {
    ui = native_root();
    token = _publish(ui, "a", False);
    assert _fails(lambda { mark_shown(ui, token); });
    commit_view(ui, token);
    mark_shown(ui, token);
    assert ui.shown == token;
}

impl _room_view(ui: NativeRoot, room: Room, token: int) -> int {
    frame = component(ui, "box", "a");
    unseen = state_cell(ui, frame, "unseen", -1);
    effect(
        ui,
        frame,
        "tally",
        [],
        lambda -> Callable[[], None] {
            log.append("walk");
            walk = room spawn Tally();
            write_cell(unseen, walk.unseen);
            return noop_cleanup;
        },
    );
    submit_view(ui, token);
    return unseen.read();
}

impl _dock_view(ui: NativeRoot, dock: Dock, label: str, token: int) {
    frame = component(ui, "box", "a");
    effect(
        ui,
        frame,
        "pipe",
        [label],
        lambda -> Callable[[], None] {
            log.append("open " + label);
            dock ++> Pipe(name=label);
            return lambda { dock spawn Shut(); };
        },
    );
    submit_view(ui, token);
}

test "a walk an effect starts changes the graph, and its count shows in the next "
    "revision" {
    room = Room(name="a");
    first_note = Note(text="x");
    second_note = Note(text="y");
    root ++> room;
    room ++> first_note;
    room ++> second_note;
    ui = native_root();
    first = begin_view(ui);
    assert _room_view(ui, room, first) == -1;
    commit_view(ui, first);
    assert log == ["walk"];
    assert ui.schedule.dirty;
    shown: list[int] = [];
    next = poll_view(
        ui,
        lambda (token: int) {
            shown.append(_room_view(ui, room, token));
            commit_view(ui, token);
        },
    );
    assert next > first;
    assert shown == [2];
    assert log == ["walk"];
    assert first_note.seen and second_note.seen;
}

test "a walk that publishes while a view renders is refused, and the cell keeps its "
    "value" {
    note = Note(text="x");
    root ++> note;
    ui = native_root();
    first = begin_view(ui);
    shown = state_cell(ui, component(ui, "box", "a"), "n", 0);
    submit_view(ui, first);
    commit_view(ui, first);
    second = begin_view(ui);
    state_cell(ui, component(ui, "box", "a"), "n", 0);
    assert _fails(lambda { note spawn Publish(cell=shown); });
    assert shown.read() == 0;
    submit_view(ui, second);
    commit_view(ui, second);
    note spawn Publish(cell=shown);
    assert shown.read() == 7;
}

test "an effect's cleanup can be a walk, and it runs before the next effect opens" {
    dock = Dock();
    root ++> dock;
    ui = native_root();
    for label in ["x", "y"] {
        token = begin_view(ui);
        _dock_view(ui, dock, label, token);
        commit_view(ui, token);
    }
    assert log == ["open x", "shut x", "open y"];
    gone = begin_view(ui);
    submit_view(ui, gone);
    commit_view(ui, gone);
    assert log == ["open x", "shut x", "open y", "shut y"];
}
