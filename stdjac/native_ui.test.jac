glob log: list[str] = [];

def _publish(ui: NativeRoot, label: str, layout: bool) -> int;
def _fails(attempt: Callable[[], None]) -> bool;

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

test "a revision that is not installed cannot be marked shown" {
    ui = native_root();
    token = _publish(ui, "a", False);
    assert _fails(lambda { mark_shown(ui, token); });
    commit_view(ui, token);
    mark_shown(ui, token);
    assert ui.shown == token;
}
