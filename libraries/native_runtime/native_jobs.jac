"""Jobs a native component starts and cancels with its lifetime."""

obj ScheduledCell[T] {
    has:priv scheduler: UiScheduler,
             owner: Lifetime,
             cell: Cell[T],
             active: bool = True;

    def publish(value: T) -> bool;
}

async def:priv run_job[T](
    handle: ScheduledCell[T],
    start: Callable[[ScheduledCell[T]], Coroutine[any, any, None]],
);

def scheduled_effect[T](
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    scheduler: UiScheduler,
    cell: Cell[T],
    start: Callable[[ScheduledCell[T]], Coroutine[any, any, None]],
);
