impl ScheduledCell.publish(value: T) -> bool {
    if not self.active
        or not scheduler_active(self.scheduler)
        or not self.owner.mounted
    {
        return False;
    }
    schedule = self.owner.schedule;
    if schedule.closed or schedule.rendering {
        return False;
    }
    write_cell(self.cell, value);
    return True;
}

impl run_job[T](
    handle: ScheduledCell[T],
    start: Callable[[ScheduledCell[T]], Coroutine[any, any, None]],
) {
    try {
        await start(handle);
    } finally {
        handle.active = False;
    }
}

impl scheduled_effect[T](
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    scheduler: UiScheduler,
    cell: Cell[T],
    start: Callable[[ScheduledCell[T]], Coroutine[any, any, None]],
) {
    check_frame(ui, frame);
    ensure_ui(scheduler_active(scheduler), "inactive scheduler");
    owned = False;
    for key in frame.cells {
        if frame.cells[key] is cell {
            owned = True;
        }
    }
    ensure_ui(owned and cell.reactive, "scheduled effect needs local state");
    owner = frame.owner;
    enter = lambda -> Callable[[], None] {
        handle = ScheduledCell[T](scheduler=scheduler, owner=owner, cell=cell);
        job = start_job(
            scheduler,
            lambda -> Coroutine[any, any, None] { return run_job(handle, start); },
        );
        return lambda {
            handle.active = False;
            if scheduler_active(scheduler) and not job.done() {
                cancel_job(scheduler, job);
            }
        };
    };
    effect(ui, frame, name, deps, enter);
}
