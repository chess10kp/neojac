impl AsyncCell.publish(value: T) -> bool {
    if not self.active or not async_active(self.host) or not self.owner.mounted {
        return False;
    }
    task = self.task;
    if task is None or task.done() or task.cancelling() > 0 {
        return False;
    }
    schedule = self.owner.schedule;
    if schedule.closed or schedule.rendering {
        return False;
    }
    write_cell(self.cell, value);
    return True;
}

impl run_async_effect[T](
    handle: AsyncCell[T], start: Callable[[AsyncCell[T]], Coroutine[any, any, None]]
) {
    handle.task = asyncio.current_task();
    try {
        await start(handle);
    } finally {
        handle.active = False;
        handle.task = None;
    }
}

impl async_effect[T](
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    host: UiLoop,
    cell: Cell[T],
    start: Callable[[AsyncCell[T]], Coroutine[any, any, None]],
) {
    check_frame(ui, frame);
    ensure_ui(async_active(host), "inactive UI loop");
    owned = False;
    for key in frame.cells {
        if frame.cells[key] is cell {
            owned = True;
        }
    }
    ensure_ui(owned and cell.reactive, "async effect needs local state");
    owner = frame.owner;
    enter = lambda -> Callable[[], None] {
        handle = AsyncCell[T](owner=owner, cell=cell, host=host);
        job = spawn_async(
            host,
            lambda -> Coroutine[any, any, None] {
                return run_async_effect(handle, start);
            },
        );
        return lambda {
            handle.active = False;
            if async_active(host) and not job.done() {
                cancel_async(host, job);
            }
        };
    };
    effect(ui, frame, name, deps, enter);
}
