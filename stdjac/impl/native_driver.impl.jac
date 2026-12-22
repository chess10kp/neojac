impl view_driver -> ViewDriver {
    return ViewDriver(ui=native_root(), ready=asyncio.Event());
}

impl notify_view(driver: ViewDriver) {
    ui = driver.ui;
    if not driver.stopping
        and not ui.schedule.closed
        and ui.schedule.dirty
        and ui.pending == 0
    {
        driver.ready.set();
    }
}

impl stop_views(driver: ViewDriver) {
    driver.stopping = True;
    driver.ready.set();
}

impl publish_update[T](
    driver: ViewDriver, lease: TaskLease, cell: Cell[T], value: T
) -> bool {
    if driver.stopping
        or not lease_matches(lease, driver.ui)
        or not publish_task(lease, cell, value)
    {
        return False;
    }
    notify_view(driver);
    return True;
}

impl bind_input(driver: ViewDriver, handler: Callable[[], int]) -> InputHandler {
    ui = driver.ui;
    if driver.stopping or not ui.schedule.rendering {
        raise RuntimeError("handler outside render");
    }
    return InputHandler(schedule=ui.schedule, token=ui.pending, invoke=handler);
}

impl dispatch_input(driver: ViewDriver, handler: InputHandler) -> int {
    if driver.stopping {
        raise RuntimeError("driver stopping");
    }
    if handler.schedule is not driver.ui.schedule {
        raise RuntimeError("foreign handler");
    }
    try {
        return dispatch(driver.ui, handler.token, handler.invoke);
    } finally {
        notify_view(driver);
    }
}

impl resolve_view(driver: ViewDriver, token: int, installed: bool) {
    if driver.stopping {
        raise RuntimeError("driver stopping");
    }
    try {
        if installed {
            commit_view(driver.ui, token);
        } else {
            abort_view(driver.ui, token);
        }
    } finally {
        notify_view(driver);
    }
}

impl drive_views(
    driver: ViewDriver, publish: Callable[[int, asyncio.TaskGroup], None]
) {
    if driver.started {
        raise RuntimeError("driver already started");
    }
    driver.started = True;
    async with asyncio.TaskGroup() as group {
        try {
            queue = lambda (token: int) { publish(token, group); };
            notify_view(driver);
            while not driver.stopping {
                await driver.ready.wait();
                driver.ready.clear();
                if driver.stopping {
                    break;
                }
                driver.turns += 1;
                poll_view(driver.ui, queue);
                notify_view(driver);
                if driver.ready.is_set() {
                    await asyncio.sleep(0);
                }
            }
        } finally {
            driver.stopping = True;
            close_root(driver.ui);
        }
    }
}
