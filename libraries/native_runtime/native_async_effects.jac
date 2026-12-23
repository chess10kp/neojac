"""Async effects: asyncio tasks tied to a native component's lifetime."""

import asyncio;

obj AsyncCell[T] {
    has:priv owner: Lifetime,
             cell: Cell[T],
             host: UiLoop,
             active: bool = True,
             task: asyncio.Task | None = None;

    def publish(value: T) -> bool;
}

async def:priv run_async_effect[T](
    handle: AsyncCell[T], start: Callable[[AsyncCell[T]], Coroutine[any, any, None]]
);

def async_effect[T](
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    host: UiLoop,
    cell: Cell[T],
    start: Callable[[AsyncCell[T]], Coroutine[any, any, None]],
);
