import asyncio;
import from native_ui {
    native_root,
    begin_view,
    component,
    state_cell,
    submit_view,
    commit_view,
    close_root,
}

glob log: list[str] = [];

def _fails(attempt: Callable[[], None]) -> bool;
async def _put(lease: TaskLease);
async def _wait(lease: TaskLease);
async def _scenario;

impl _fails(attempt: Callable[[], None]) -> bool {
    try {
        attempt();
    } except Exception {
        return True;
    }
    return False;
}

impl _put(lease: TaskLease) {
    log.append("ran");
}

impl _wait(lease: TaskLease) {
    try {
        await asyncio.sleep(3600);
    } except asyncio.CancelledError {
        log.append("cancelled");
        raise;
    }
}

impl _scenario {
    ui = native_root();
    async with asyncio.TaskGroup() as group {
        token = begin_view(ui);
        frame = component(ui, "box", "a");
        cell = state_cell(ui, frame, "n", 0);
        other = state_cell(ui, frame, "m", 0);
        task_effect(ui, frame, "work", [], group, _put);
        submit_view(ui, token);
        commit_view(ui, token);
        await asyncio.sleep(0);
        await asyncio.sleep(0);
        assert log == ["ran"];
        lease = TaskLease(schedule=ui.schedule, cells=[cell]);
        assert lease_matches(lease, ui);
        assert publish_task(lease, cell, 5);
        assert cell.read() == 5;
        assert not publish_task(lease, other, 1);
        lease.active = False;
        assert not lease_matches(lease, ui);
        assert not publish_task(lease, cell, 6);
        assert cell.read() == 5;
        again = begin_view(ui);
        frame2 = component(ui, "box", "a");
        state_cell(ui, frame2, "n", 0);
        state_cell(ui, frame2, "m", 0);
        task_effect(ui, frame2, "work", ["x"], group, _wait);
        submit_view(ui, again);
        commit_view(ui, again);
        await asyncio.sleep(0);
        gone = begin_view(ui);
        component(ui, "box", "b");
        submit_view(ui, gone);
        commit_view(ui, gone);
        await asyncio.sleep(0);
        assert log == ["ran", "cancelled"];
        close_root(ui);
    }
}

test "a task effect runs with the commit, publishes only to its own cells, and is "
    "cancelled on removal" {
    asyncio.run(_scenario());
}
