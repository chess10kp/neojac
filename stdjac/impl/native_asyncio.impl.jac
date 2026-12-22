impl TurnSelector.init {
    super.init();
}

impl TurnSelector.select(
    timeout: float | None = None
) -> list[tuple[selectors.SelectorKey, int]] {
    if not self.enabled {
        return super.select(timeout);
    }
    if self.selected {
        self.delay = timeout;
        raise EndTurn();
    }
    self.selected = True;
    return super.select(0.0);
}

impl ui_loop(watch: Callable[[int, int], bool], wake: Callable[[int], bool]) -> UiLoop {
    selector = TurnSelector();
    try {
        return UiLoop(
            selector=selector,
            loop=asyncio.SelectorEventLoop(selector),
            watch=watch,
            wake=wake,
            jobs=[],
        );
    } except Exception {
        selector.close();
        raise;
    }
}

impl async_active(host: UiLoop) -> bool {
    return threading.get_ident() == host.owner and not host.closed;
}

impl check_ui_loop(host: UiLoop) {
    if not async_active(host) {
        raise RuntimeError("UI loop unavailable");
    }
}

impl reap_async(host: UiLoop) {
    errors: list[Exception] = [];
    for task in [item for item in host.jobs if item.done()] {
        host.jobs.remove(task);
        if not task.cancelled() {
            try {
                task.result();
            } except Exception as err {
                errors.append(err);
            }
        }
    }
    if len(errors) > 0 {
        raise errors[0];
    }
}

impl spawn_async(
    host: UiLoop, start: Callable[[], Coroutine[any, any, None]]
) -> asyncio.Task {
    check_ui_loop(host);
    wake = host.wake;
    if host.generation > 0 and not host.running and not wake(0) {
        raise RuntimeError("UI wake rejected");
    }
    task = host.loop.create_task(start());
    host.jobs.append(task);
    return task;
}

impl cancel_async(host: UiLoop, task: asyncio.Task) -> bool {
    check_ui_loop(host);
    if task not in host.jobs or task.done() {
        return False;
    }
    wake = host.wake;
    if host.generation > 0 and not host.running and not wake(0) {
        raise RuntimeError("UI wake rejected");
    }
    return task.cancel();
}

impl poll_async(host: UiLoop, generation: int = 0) -> bool {
    check_ui_loop(host);
    if host.running {
        raise RuntimeError("recursive UI loop poll");
    }
    if generation < 0 or generation > host.generation {
        raise RuntimeError("unknown UI generation");
    }
    host.running = True;
    try {
        selector = host.selector;
        selector.enabled = True;
        selector.selected = False;
        selector.delay = 0.0;
        try {
            host.loop.run_forever();
        } except EndTurn {} finally {
            selector.enabled = False;
        }
        if host.generation == 0 or generation == host.generation {
            watch = host.watch;
            if not watch(host.generation + 1, selector.fileno()) {
                raise RuntimeError("UI selector rejected");
            }
            host.generation += 1;
        }
        delay = selector.delay;
        if delay is not None {
            wake = host.wake;
            if not wake(math.ceil(delay * 1000000.0)) {
                raise RuntimeError("UI deadline rejected");
            }
        }
        reap_async(host);
        return len(host.jobs) > 0;
    } finally {
        host.running = False;
    }
}

impl close_async(host: UiLoop, detached: bool = False) {
    if host.closed {
        return;
    }
    check_ui_loop(host);
    if host.running {
        raise RuntimeError("UI loop busy");
    }
    host.closed = True;
    errors: list[str] = [];
    try {
        if host.generation > 0 and not detached {
            watch = host.watch;
            try {
                if not watch(host.generation + 1, -1) {
                    errors.append("UI retirement rejected");
                }
            } except Exception as err {
                errors.append(str(err));
            }
        }
        try {
            reap_async(host);
        } except Exception as err {
            errors.append(str(err));
        }
        pending = asyncio.all_tasks(host.loop);
        for task in pending {
            task.cancel();
        }
        if len(pending) > 0 {
            host.loop.run_until_complete(
                asyncio.gather(*pending, return_exceptions=True)
            );
        }
        for task in pending {
            if not task.cancelled() and task.exception() is not None {
                errors.append(str(task.exception()));
            }
        }
        host.loop.run_until_complete(host.loop.shutdown_asyncgens());
        host.loop.run_until_complete(host.loop.shutdown_default_executor());
    } finally {
        host.jobs.clear();
        host.loop.close();
    }
    if len(errors) > 0 {
        raise RuntimeError(errors[0]);
    }
}
