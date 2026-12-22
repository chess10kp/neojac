impl ui_scheduler(
    replace: Callable[[int, list[SelectorInterest]], bool], wake: Callable[[int], bool]
) -> UiScheduler {
    return UiScheduler(
        loop=asyncio.new_event_loop(), replace=replace, wake=wake, jobs=[], waiting=[]
    );
}

impl scheduler_active(s: UiScheduler) -> bool {
    return threading.get_ident() == s.owner and not s.closed;
}

impl scheduler_owner(s: UiScheduler) {
    if not scheduler_active(s) {
        raise RuntimeError("scheduler unavailable");
    }
}

impl notify_scheduler(s: UiScheduler) {
    scheduler_owner(s);
    if not s.again {
        s.again = True;
        if s.started and not s.running {
            wake = s.wake;
            if not wake(0) {
                s.again = False;
                raise RuntimeError("scheduler wake rejected");
            }
        }
    }
}

impl start_job(
    s: UiScheduler, start: Callable[[], Coroutine[any, any, None]]
) -> asyncio.Task {
    notify_scheduler(s);
    job = s.loop.create_task(start());
    s.jobs.append(job);
    return job;
}

impl cancel_job(s: UiScheduler, job: asyncio.Task) -> bool {
    scheduler_owner(s);
    if job not in s.jobs or job.done() {
        return False;
    }
    notify_scheduler(s);
    return job.cancel();
}

impl wait_descriptor(s: UiScheduler, fd: int, write: bool = False) {
    scheduler_owner(s);
    if not s.running or asyncio.get_running_loop() is not s.loop or fd < 0 {
        raise RuntimeError("invalid scheduler descriptor");
    }
    for other in s.waiting {
        if other.fd == fd and other.write == write {
            raise RuntimeError("duplicate scheduler interest");
        }
    }
    item = SchedulerWait(event=asyncio.Event(), fd=fd, write=write);
    s.waiting.append(item);
    s.dirty = True;
    try {
        await item.event.wait();
    } finally {
        s.waiting.remove(item);
        if not item.event.is_set() {
            s.dirty = True;
        }
    }
}

impl delay_job(s: UiScheduler, seconds: float) {
    scheduler_owner(s);
    if not s.running or asyncio.get_running_loop() is not s.loop {
        raise RuntimeError("wrong scheduler loop");
    }
    deadline = s.loop.time() + seconds;
    if not math.isfinite(deadline) or seconds < 0.0 {
        raise RuntimeError("invalid scheduler delay");
    }
    item = SchedulerWait(event=asyncio.Event(), deadline=deadline);
    s.waiting.append(item);
    try {
        await item.event.wait();
    } finally {
        s.waiting.remove(item);
    }
}

impl scheduler_callback(s: UiScheduler, item: SchedulerWait) -> Callable[[], None] {
    return lambda {
        item.event.set();
        s.again = True;
    };
}

impl scheduler_interests(s: UiScheduler) {
    if not s.dirty {
        return;
    }
    pending: dict[int, SelectorInterest] = {};
    for item in s.waiting {
        if item.fd >= 0 and not item.event.is_set() {
            if item.fd not in pending {
                pending[item.fd] = SelectorInterest(fd=item.fd);
            }
            if item.write {
                pending[item.fd].write = True;
            } else {
                pending[item.fd].read = True;
            }
        }
    }
    if len(pending) > 0 or s.armed {
        replace = s.replace;
        if not replace(s.generation + 1, [pending[fd] for fd in pending]) {
            raise RuntimeError("scheduler interests rejected");
        }
        s.generation += 1;
        s.armed = len(pending) > 0;
    }
    s.dirty = False;
}

impl poll_scheduler(s: UiScheduler, generation: int = 0) -> bool {
    scheduler_owner(s);
    if s.running {
        raise RuntimeError("recursive scheduler poll");
    }
    if generation < 0 or generation > s.generation {
        raise RuntimeError("unknown scheduler generation");
    }
    s.running = True;
    s.started = True;
    s.again = False;
    try {
        ready = generation > 0 and generation == s.generation and s.armed;
        registered: list[SchedulerWait] = [];
        try {
            now = s.loop.time();
            for item in s.waiting {
                if item.fd < 0 {
                    if item.deadline <= now {
                        item.event.set();
                    }
                } elif ready and not item.event.is_set() {
                    notify = scheduler_callback(s, item);
                    if item.write {
                        s.loop.add_writer(item.fd, notify);
                    } else {
                        s.loop.add_reader(item.fd, notify);
                    }
                    registered.append(item);
                }
            }
            s.dirty = s.dirty or ready;
            s.loop.call_soon(s.loop.stop);
            s.loop.run_forever();
        } finally {
            for item in registered {
                if item.write {
                    s.loop.remove_writer(item.fd);
                } else {
                    s.loop.remove_reader(item.fd);
                }
            }
        }
        scheduler_interests(s);
        for job in [task for task in s.jobs if task.done()] {
            s.jobs.remove(job);
            if not job.cancelled() {
                job.result();
            }
        }
        wake = s.wake;
        timers = [item.deadline for item in s.waiting if item.fd < 0];
        if s.again or len(timers) > 0 {
            delay = 0
                if s.again
                else max(0, math.ceil((min(timers) - s.loop.time()) * 1000000.0));
            if not wake(delay) {
                raise RuntimeError("scheduler wake rejected");
            }
        }
        return len(s.jobs) > 0;
    } finally {
        s.running = False;
    }
}

impl close_scheduler(s: UiScheduler, detached: bool = False) {
    if s.closed {
        return;
    }
    scheduler_owner(s);
    if s.running {
        raise RuntimeError("scheduler busy");
    }
    s.closed = True;
    errors: list[str] = [];
    try {
        if s.armed and not detached {
            replace = s.replace;
            try {
                if not replace(s.generation + 1, []) {
                    errors.append("scheduler retirement rejected");
                }
            } except Exception as error {
                errors.append(str(error));
            }
        }
        for job in s.jobs {
            if not job.done() {
                job.cancel();
            }
        }
        for job in s.jobs {
            try {
                s.loop.run_until_complete(job);
            } except asyncio.CancelledError {} except Exception as error {
                errors.append(str(error));
            }
        }
    } finally {
        s.jobs.clear();
        s.waiting.clear();
        s.loop.close();
    }
    if len(errors) > 0 {
        raise RuntimeError(errors[0]);
    }
}
