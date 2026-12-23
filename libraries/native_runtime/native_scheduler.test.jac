import asyncio;

glob log: list[str] = [],
     replaced: list[int] = [],
     woke: list[int] = [];

def _sched -> UiScheduler;
def _fails(attempt: Callable[[], None]) -> bool;
async def _note(text: str);
async def _later(s: UiScheduler);
async def _forever;

impl _sched -> UiScheduler {
    return ui_scheduler(
        lambda (g: int, interests: list[SelectorInterest]) -> bool {
            replaced.append(len(interests));
            return True;
        },
        lambda (delay: int) -> bool {
            woke.append(delay);
            return True;
        },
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

impl _later(s: UiScheduler) {
    await delay_job(s, 0.0);
    log.append("woke");
}

impl _forever {
    try {
        await asyncio.sleep(3600);
    } except asyncio.CancelledError {
        log.append("cancelled");
        raise;
    }
}

test "a started job runs on the next poll and is reaped" {
    s = _sched();
    start_job(s, lambda -> Coroutine[any, any, None] { return _note("ran"); });
    assert log == [];
    assert poll_scheduler(s) == False;
    assert log == ["ran"];
    assert s.jobs == [];
    close_scheduler(s);
}

test "a delayed job finishes after its deadline and the host is woken for it" {
    s = _sched();
    start_job(s, lambda -> Coroutine[any, any, None] { return _later(s); });
    done = False;
    for _ in range(5) {
        poll_scheduler(s);
        if "woke" in log {
            done = True;
        }
    }
    assert done;
    assert len(woke) > 0;
    close_scheduler(s);
}

test "closing the scheduler cancels a running job" {
    s = _sched();
    job = start_job(s, lambda -> Coroutine[any, any, None] { return _forever(); });
    assert poll_scheduler(s) == True;
    assert cancel_job(s, job);
    poll_scheduler(s);
    assert "cancelled" in log;
    assert cancel_job(s, job) == False;
    other = start_job(s, lambda -> Coroutine[any, any, None] { return _forever(); });
    poll_scheduler(s);
    close_scheduler(s);
    assert other.done();
    assert scheduler_active(s) == False;
    assert _fails(
        lambda {
            start_job(s, lambda -> Coroutine[any, any, None] { return _note("late"); });
        },
    );
}

test "a scheduler refuses a bad generation and a descriptor wait outside its loop" {
    s = _sched();
    assert _fails(lambda { poll_scheduler(s, 7); });
    assert _fails(lambda { poll_scheduler(s, -1); });
    close_scheduler(s);
    close_scheduler(s);
}
