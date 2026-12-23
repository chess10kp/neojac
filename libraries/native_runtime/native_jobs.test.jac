import asyncio;
import from native_ui {
    native_root,
    begin_view,
    component,
    state_cell,
    submit_view,
    commit_view,
    close_root,
    write_cell,
}
import from native_scheduler {
    ui_scheduler,
    poll_scheduler,
    close_scheduler,
    SelectorInterest,
}

glob started: list[str] = [];

def _sched -> UiScheduler;
def _fails(attempt: Callable[[], None]) -> bool;
async def _publish(handle: ScheduledCell[int]);
async def _park(handle: ScheduledCell[int]);

impl _sched -> UiScheduler {
    return ui_scheduler(
        lambda (g: int, interests: list[SelectorInterest]) -> bool { return True; },
        lambda (delay: int) -> bool { return True; },
    );
}

impl _fails(attempt: Callable[[], None]) -> bool {
    try {
        attempt();
    } except Exception {
        return True;
    }
    return False;
}

impl _publish(handle: ScheduledCell[int]) {
    assert handle.publish(7);
}

impl _park(handle: ScheduledCell[int]) {
    started.append("parked");
    try {
        await asyncio.sleep(3600);
    } except asyncio.CancelledError {
        started.append("cancelled");
        raise;
    }
}

test "a scheduled effect publishes into its cell once the view is committed, with "
    "nothing shown" {
    ui = native_root();
    s = _sched();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    cell = state_cell(ui, frame, "n", 0);
    scheduled_effect(ui, frame, "job", [], s, cell, _publish);
    submit_view(ui, token);
    assert cell.read() == 0;
    commit_view(ui, token);
    poll_scheduler(s);
    assert cell.read() == 7;
    assert ui.shown == 0;
    close_root(ui);
    close_scheduler(s);
}

test "removing the component cancels its job" {
    ui = native_root();
    s = _sched();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    cell = state_cell(ui, frame, "n", 0);
    scheduled_effect(ui, frame, "job", [], s, cell, _park);
    submit_view(ui, token);
    commit_view(ui, token);
    poll_scheduler(s);
    assert started == ["parked"];
    gone = begin_view(ui);
    component(ui, "box", "b");
    submit_view(ui, gone);
    commit_view(ui, gone);
    poll_scheduler(s);
    assert started == ["parked", "cancelled"];
    close_root(ui);
    close_scheduler(s);
}

test "a scheduled effect needs a cell the component owns" {
    ui = native_root();
    s = _sched();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    other = component(ui, "box", "b");
    foreign = state_cell(ui, other, "n", 0);
    assert _fails(
        lambda { scheduled_effect(ui, frame, "job", [], s, foreign, _publish); }
    );
    close_scheduler(s);
    assert _fails(
        lambda { scheduled_effect(ui, frame, "job", [], s, foreign, _publish); }
    );
}
