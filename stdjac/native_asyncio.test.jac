import asyncio;

glob log: list[str] = [];

def _host -> UiLoop;
def _fails(attempt: Callable[[], None]) -> bool;
async def _note(text: str);
async def _forever;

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

impl _note(text: str) {
    log.append(text);
}

impl _forever {
    try {
        await asyncio.sleep(3600);
    } except asyncio.CancelledError {
        log.append("cancelled");
        raise;
    }
}

test "a spawned task runs on the next poll" {
    host = _host();
    spawn_async(host, lambda -> Coroutine[any, any, None] { return _note("ran"); });
    assert log == [];
    poll_async(host);
    assert log == ["ran"];
    close_async(host);
}

test "a cancelled task stops, and a second cancel does nothing" {
    host = _host();
    task = spawn_async(
        host, lambda -> Coroutine[any, any, None] { return _forever(); }
    );
    poll_async(host);
    assert cancel_async(host, task);
    poll_async(host);
    assert log == ["cancelled"];
    assert cancel_async(host, task) == False;
    close_async(host);
}

test "closing the loop cancels what runs and refuses new work" {
    host = _host();
    task = spawn_async(
        host, lambda -> Coroutine[any, any, None] { return _forever(); }
    );
    poll_async(host);
    close_async(host);
    assert task.done();
    assert async_active(host) == False;
    close_async(host);
    assert _fails(
        lambda {
            spawn_async(
                host, lambda -> Coroutine[any, any, None] { return _note("late"); }
            );
        },
    );
}

test "a poll refuses a generation it never issued" {
    host = _host();
    assert _fails(lambda { poll_async(host, 9); });
    close_async(host);
}
