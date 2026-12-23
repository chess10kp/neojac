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
import from native_asyncio { ui_loop, poll_async, close_async }

glob log: list[str] = [];

def _host -> UiLoop;
def _fails(attempt: Callable[[], None]) -> bool;
async def _publish(handle: AsyncCell[int]);
async def _park(handle: AsyncCell[int]);

impl _host -> UiLoop {
    return ui_loop(
        lambda (fd: int, mask: int) -> bool { return True; },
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

impl _publish(handle: AsyncCell[int]) {
    log.append("published" if handle.publish(3) else "refused");
}

impl _park(handle: AsyncCell[int]) {
    try {
        await asyncio.sleep(3600);
    } except asyncio.CancelledError {
        log.append("cancelled");
        raise;
    }
}

test "an async effect publishes into its cell after the commit" {
    ui = native_root();
    host = _host();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    cell = state_cell(ui, frame, "n", 0);
    async_effect(ui, frame, "job", [], host, cell, _publish);
    submit_view(ui, token);
    commit_view(ui, token);
    for _ in range(3) {
        poll_async(host);
    }
    assert log == ["published"];
    assert cell.read() == 3;
    close_root(ui);
    close_async(host);
}

test "removing the component cancels its async effect" {
    ui = native_root();
    host = _host();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    cell = state_cell(ui, frame, "n", 0);
    async_effect(ui, frame, "job", [], host, cell, _park);
    submit_view(ui, token);
    commit_view(ui, token);
    poll_async(host);
    gone = begin_view(ui);
    component(ui, "box", "b");
    submit_view(ui, gone);
    commit_view(ui, gone);
    for _ in range(3) {
        poll_async(host);
    }
    assert log == ["cancelled"];
    close_root(ui);
    close_async(host);
}

test "an async effect needs a cell the component owns and a live loop" {
    ui = native_root();
    host = _host();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    other = component(ui, "box", "b");
    foreign = state_cell(ui, other, "n", 0);
    assert _fails(
        lambda { async_effect(ui, frame, "job", [], host, foreign, _publish); }
    );
    close_async(host);
    assert _fails(
        lambda { async_effect(ui, frame, "job", [], host, foreign, _publish); }
    );
}
