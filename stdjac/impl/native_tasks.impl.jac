impl lease_matches(lease: TaskLease, ui: NativeRoot) -> bool {
    return lease.active and lease.schedule is ui.schedule;
}

impl publish_task[T](lease: TaskLease, cell: Cell[T], value: T) -> bool {
    if not lease.active or lease.schedule.closed {
        return False;
    }
    for owned in lease.cells {
        if cell is owned {
            write_cell(cell, value);
            return True;
        }
    }
    return False;
}

impl run_effect_task(
    lease: TaskLease, start: Callable[[TaskLease], Coroutine[any, any, None]]
) {
    try {
        await start(lease);
    } finally {
        lease.active = False;
    }
}

impl task_effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    group: asyncio.TaskGroup,
    start: Callable[[TaskLease], Coroutine[any, any, None]],
) {
    cells = frame.cells;
    schedule = ui.schedule;
    enter = lambda -> Callable[[], None] {
        lease = TaskLease(schedule=schedule, cells=[cells[k] for k in cells]);
        task = group.create_task(run_effect_task(lease, start));
        return lambda {
            lease.active = False;
            if not task.done() {
                task.cancel();
            }
        };
    };
    effect(ui, frame, name, deps, enter);
}
