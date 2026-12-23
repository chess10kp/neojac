glob log: list[str] = [];

def _fails(attempt: Callable[[], None]) -> bool;

impl _fails(attempt: Callable[[], None]) -> bool {
    try {
        attempt();
    } except Exception {
        return True;
    }
    return False;
}

test "a driver is ready only while its root is dirty, and stops for good" {
    driver = view_driver();
    notify_view(driver);
    assert driver.ready.is_set();
    driver.ready.clear();
    driver.ui.schedule.dirty = False;
    notify_view(driver);
    assert not driver.ready.is_set();
    stop_views(driver);
    assert driver.stopping;
    assert driver.ready.is_set();
}

test "a handler cannot be bound outside a render, nor dispatched after stop" {
    driver = view_driver();
    assert _fails(lambda { bind_input(driver, lambda -> int { return 1; }); });
    driver.ui.schedule.rendering = True;
    handler = bind_input(driver, lambda -> int { return 1; });
    driver.ui.schedule.rendering = False;
    stop_views(driver);
    assert _fails(lambda { dispatch_input(driver, handler); });
    assert _fails(lambda { resolve_view(driver, 1, True); });
}

test "a handler from another root is refused" {
    one = view_driver();
    two = view_driver();
    one.ui.schedule.rendering = True;
    handler = bind_input(one, lambda -> int { return 1; });
    one.ui.schedule.rendering = False;
    assert _fails(lambda { dispatch_input(two, handler); });
}

test "a started driver cannot start twice" {
    driver = view_driver();
    stop_views(driver);
    asyncio.run(
        drive_views(
            driver, lambda (token: int, group: asyncio.TaskGroup) { log.append("x"); }
        ),
    );
    assert driver.started;
    assert driver.ui.schedule.closed;
    assert _fails(
        lambda {
            asyncio.run(
                drive_views(
                    driver,
                    lambda (token: int, group: asyncio.TaskGroup) { log.append("y"); },
                ),
            );
        },
    );
    assert log == [];
}
