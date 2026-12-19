"""Leases that let tasks publish results into a native root."""

import asyncio;

obj TaskLease {
    has:priv schedule: Schedule,
             cells: list[any],
             active: bool = True;
}

def lease_matches(lease: TaskLease, ui: NativeRoot) -> bool;

def publish_task[T](lease: TaskLease, cell: Cell[T], value: T) -> bool;

async def run_effect_task(
    lease: TaskLease, start: Callable[[TaskLease], Coroutine[any, any, None]]
);

def task_effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    group: asyncio.TaskGroup,
    start: Callable[[TaskLease], Coroutine[any, any, None]],
);
