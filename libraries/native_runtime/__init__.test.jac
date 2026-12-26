import from stdjac { Source }

glob log: list[str] = [];

def _draw(ui: NativeRoot, reads: list[Source]);

def _publish(ui: NativeRoot, label: str, layout: bool) -> int;
def _refusal(attempt: Callable[[], None]) -> str;
def _box(ui: NativeRoot, key: str = "a") -> Hooks;
def _count_up(ui: NativeRoot, layout: bool);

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
        self.cell.write(7);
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
    me = _box(ui);
    enter = lambda -> Callable[[], None] {
        log.append("+" + label);
        return lambda { log.append("-" + label); };
    };
    if layout {
        me.layout_effect("fx", [label], enter);
    } else {
        me.effect("fx", [label], enter);
    }
    submit_view(ui, token);
    return token;
}

impl _refusal(attempt: Callable[[], None]) -> str {
    try {
        attempt();
    } except Exception as error {
        return str(error);
    }
    return "";
}

impl _box(ui: NativeRoot, key: str = "a") -> Hooks {
    return Hooks(ui=ui, frame=component(ui, "box", key));
}

impl _count_up(ui: NativeRoot, layout: bool) {
    token = begin_view(ui);
    me = _box(ui);
    count = me.state("count", 0);
    enter = lambda -> Callable[[], None] | None {
        count.write(count.read() + 1);
        return None;
    };
    if layout {
        me.layout_effect("up", [count.read()], enter);
    } else {
        me.effect("up", [count.read()], enter);
    }
    submit_view(ui, token);
    commit_view(ui, token);
    mark_shown(ui, token);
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
    assert _refusal(lambda { dispatch(ui, second + 1, handler); })
        == "inactive handler";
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
    assert _refusal(lambda { dispatch(ui, first, handler); }) == "inactive handler";
    assert _refusal(lambda { dispatch(ui, second, handler); }) == "inactive handler";
    assert dispatch(ui, third, handler) == 7;
}

test "a dispatched handler makes the next poll render again" {
    ui = native_root();
    first = _publish(ui, "a", False);
    commit_view(ui, first);
    assert not ui.schedule.dirty;
    dispatch(ui, first, lambda -> int { return 1; });
    assert ui.schedule.dirty;
}

test "a write to a removed frame does nothing, and to one never mounted fails" {
    ui = native_root();
    token = begin_view(ui);
    cell = _box(ui).state("n", 0);
    submit_view(ui, token);
    assert _refusal(lambda { cell.write(1); }) == "inactive write";
    commit_view(ui, token);
    cell.write(2);
    assert cell.read() == 2;
    gone = begin_view(ui);
    component(ui, "box", "b");
    submit_view(ui, gone);
    commit_view(ui, gone);
    cell.write(3);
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
        cell = _box(ui).lazy("v", make);
        submit_view(ui, token);
        commit_view(ui, token);
        assert cell.read() == [1];
    }
    gone = begin_view(ui);
    submit_view(ui, gone);
    commit_view(ui, gone);
    token = begin_view(ui);
    cell = _box(ui).lazy("v", make);
    submit_view(ui, token);
    commit_view(ui, token);
    assert cell.read() == [2];
}

test "a revision that is not installed cannot be marked shown" {
    ui = native_root();
    token = _publish(ui, "a", False);
    assert _refusal(lambda { mark_shown(ui, token); }) == "unknown revision";
    commit_view(ui, token);
    mark_shown(ui, token);
    assert ui.shown == token;
}

test "an effect's failure is raised as it was, after the other effects ran" {
    ui = native_root();
    token = begin_view(ui);
    broken = _box(ui);
    broken.effect(
        "fx", [], lambda -> Callable[[], None] { raise ValueError("enter"); }
    );
    broken.layout_effect(
        "layout", [], lambda -> Callable[[], None] { raise ValueError("layout"); }
    );
    _box(ui, "b").effect(
        "fx",
        [],
        lambda -> Callable[[], None] {
            log.append("+b");
            return lambda { raise ValueError("cleanup"); };
        },
    );
    submit_view(ui, token);
    assert _refusal(lambda { commit_view(ui, token); }) == "enter";
    assert log == ["+b"];
    assert _refusal(lambda { mark_shown(ui, token); }) == "layout";
    assert _refusal(lambda { close_root(ui); }) == "cleanup";
}

test "effects that write at every view stop at the update limit, layout ones too" {
    for layout in [False, True] {
        ui = native_root();
        for _ in range(50) {
            _count_up(ui, layout);
        }
        assert _refusal(lambda { _count_up(ui, layout); }) == "effect update limit";
        dispatch(ui, ui.installed, lambda -> int { return 1; });
        _count_up(ui, layout);
    }
}

test "a component is known by its parent and its key or order, and keeps a hook while "
    "renders ask for it" {
    ui = native_root();
    token = begin_view(ui);
    left = component(ui, "panel", "left");
    right = component(ui, "panel", "right");
    keyed = [
        component(ui, "item", "x", left.identity),
        component(ui, "item", "x", right.identity),
    ];
    item = component(ui, "item", "", left.identity);
    other = component(ui, "item", "", left.identity);
    assert len({f.identity for f in keyed + [item, other]}) == 4;
    assert _refusal(lambda { component(ui, "item", "x", left.identity); })
        == "duplicate sibling";
    me = Hooks(ui=ui, frame=item);
    kept = me.state("kept", "");
    gone = me.state("gone", "");
    submit_view(ui, token);
    commit_view(ui, token);
    kept.write("k");
    gone.write("g");
    token = begin_view(ui);
    item = component(ui, "item", "", component(ui, "panel", "left").identity);
    me = Hooks(ui=ui, frame=item);
    assert me.state("kept", "").read() == "k";
    me.state("new", "");
    submit_view(ui, token);
    commit_view(ui, token);
    token = begin_view(ui);
    item = component(ui, "item", "", component(ui, "panel", "left").identity);
    me = Hooks(ui=ui, frame=item);
    assert me.state("gone", "").read() == "";
    assert _refusal(lambda { me.effect("new", [], lambda { log.append("never"); }); })
        == "changed hook";
    assert _refusal(lambda { me.effect("gone", [], lambda { log.append("never"); }); })
        == "duplicate hook";
}

impl _room_view(ui: NativeRoot, room: Room, token: int) -> int {
    me = _box(ui);
    unseen = me.state("unseen", -1);
    me.effect(
        "tally",
        [],
        lambda {
            log.append("walk");
            walk = room spawn Tally();
            unseen.write(walk.unseen);
        },
    );
    submit_view(ui, token);
    return unseen.read();
}

impl _dock_view(ui: NativeRoot, dock: Dock, label: str, token: int) {
    _box(ui).effect(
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
    shown = _box(ui).state("n", 0);
    submit_view(ui, first);
    commit_view(ui, first);
    second = begin_view(ui);
    _box(ui).state("n", 0);
    assert _refusal(lambda { note spawn Publish(cell=shown); }) == "inactive write";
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

test "a list cell keeps scalars of one type and copies what it is given" {
    ui = native_root();
    token = begin_view(ui);
    me = _box(ui);
    source = [1, 2];
    items = me.list_state("xs", 0, source);
    source.append(3);
    assert items.read() == [1, 2];
    submit_view(ui, token);
    commit_view(ui, token);
    items.append(3);
    assert items.read() == [1, 2, 3];
    items.write([9]);
    assert items.read() == [9];
    assert _refusal(lambda { me.list_state("ys", [1], [[1]]); })
        == "list requires scalar type";
}

test "a map cell keeps string keys and scalars of one type" {
    ui = native_root();
    token = begin_view(ui);
    items = _box(ui).map_state("m", 0, {"a": 1});
    submit_view(ui, token);
    commit_view(ui, token);
    items.put("b", 2);
    assert items.read() == {"a": 1, "b": 2};
    items.write({"z": 5});
    assert items.read() == {"z": 5};
    view = items.read();
    view["q"] = 1;
    assert items.read() == {"z": 5};
}

test "a list or map cell cannot change its type between renders" {
    ui = native_root();
    first = begin_view(ui);
    box = _box(ui);
    box.list_state("xs", 0, [1]);
    box.map_state("m", 0, {"a": 1});
    submit_view(ui, first);
    commit_view(ui, first);
    second = begin_view(ui);
    again = _box(ui);
    assert _refusal(lambda { again.list_state("xs", "s", ["a"]); })
        == "changed cell type";
    assert _refusal(lambda { again.map_state("m", "s", {"a": "a"}); })
        == "changed map type";
}

impl _draw(ui: NativeRoot, reads: list[Source]) {
    token = begin_view(ui);
    for source in reads {
        source.read();
    }
    submit_view(ui, token);
    commit_view(ui, token);
}

test "each root wakes once for a change to what its own view read" {
    shared = Source();
    local_source = Source();
    left = native_root();
    right = native_root();
    woken: list[str] = [];
    on_wake(left, lambda { woken.append("left"); });
    on_wake(right, lambda { woken.append("right"); });
    _draw(left, [shared, local_source]);
    _draw(right, [shared]);
    local_source.invalidate();
    local_source.invalidate();
    assert woken == ["left"];
    assert not right.schedule.dirty;
    shared.invalidate();
    assert woken == ["left", "right"];
}

test "a render replaces what the root depends on" {
    first = Source();
    second = Source();
    ui = native_root();
    _draw(ui, [first]);
    _draw(ui, [second]);
    first.invalidate();
    assert not ui.schedule.dirty;
    second.invalidate();
    assert ui.schedule.dirty;
}

test "an aborted render keeps the dependencies of the committed one" {
    kept = Source();
    dropped = Source();
    ui = native_root();
    _draw(ui, [kept]);
    token = begin_view(ui);
    dropped.read();
    abort_view(ui, token);
    _draw(ui, [kept]);
    token = begin_view(ui);
    dropped.read();
    submit_view(ui, token);
    abort_view(ui, token);
    ui.schedule.dirty = False;
    dropped.invalidate();
    assert not ui.schedule.dirty;
    kept.invalidate();
    assert ui.schedule.dirty;
}

test "a change between a read and its commit makes the root render again" {
    source = Source();
    ui = native_root();
    token = begin_view(ui);
    source.read();
    submit_view(ui, token);
    source.invalidate();
    commit_view(ui, token);
    assert ui.schedule.dirty;
}

test "an effect that changes what the view read renders again, up to the limit" {
    source = Source();
    ui = native_root();
    publish = lambda (token: int) {
        source.read();
        _box(ui).effect("bump", [token], lambda { source.invalidate(); });
        submit_view(ui, token);
        commit_view(ui, token);
    };
    for _ in range(50) {
        assert poll_view(ui, publish) > 0;
        assert ui.schedule.effect_wrote;
    }
    assert _refusal(lambda { poll_view(ui, publish); }) == "effect update limit";
}

test "a handler's changes reach the root after it returns" {
    source = Source();
    ui = native_root();
    _draw(ui, [source]);
    woken: list[str] = [];
    on_wake(ui, lambda { woken.append("wake"); });
    dispatch(
        ui,
        ui.installed,
        lambda -> int {
            source.invalidate();
            source.invalidate();
            assert woken == [];
            return 1;
        },
    );
    assert woken == ["wake"];
}

test "a closed root hears no more changes" {
    source = Source();
    ui = native_root();
    woken: list[str] = [];
    _draw(ui, [source]);
    on_wake(ui, lambda { woken.append("wake"); });
    close_root(ui);
    source.invalidate();
    assert woken == [];
    assert not ui.schedule.dirty;
}

test "a root left dirty by an abandoned render is woken by the next change" {
    source = Source();
    ui = native_root();
    woken: list[str] = [];
    _draw(ui, [source]);
    on_wake(ui, lambda { woken.append("wake"); });
    token = begin_view(ui);
    abort_view(ui, token);
    assert woken == [];
    source.invalidate();
    source.invalidate();
    assert woken == ["wake"];
}

test "closing one root leaves another's subscription to the same source" {
    shared = Source();
    left = native_root();
    right = native_root();
    woken: list[str] = [];
    on_wake(left, lambda { woken.append("left"); });
    on_wake(right, lambda { woken.append("right"); });
    _draw(left, [shared]);
    _draw(right, [shared]);
    close_root(left);
    shared.invalidate();
    assert woken == ["right"];
    assert len(shared.watchers) == 1;
    close_root(right);
    assert shared.watchers == {};
}
