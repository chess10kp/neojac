"""The native root's schedule, view submission and commit, and dispatch of input."""

import asyncio;

obj ViewDriver {
    has ui: NativeRoot,
        ready: asyncio.Event,
        started: bool = False,
        stopping: bool = False,
        turns: int = 0;
}

def view_driver -> ViewDriver;

def notify_view(driver: ViewDriver);

def stop_views(driver: ViewDriver);

def publish_update[T](
    driver: ViewDriver, lease: TaskLease, cell: Cell[T], value: T
) -> bool;

obj InputHandler {
    has:priv schedule: Schedule,
             token: int,
             invoke: Callable[[], int];
}

def bind_input(driver: ViewDriver, handler: Callable[[], int]) -> InputHandler;

def dispatch_input(driver: ViewDriver, handler: InputHandler) -> int;

def resolve_view(driver: ViewDriver, token: int, installed: bool);

async def drive_views(
    driver: ViewDriver, publish: Callable[[int, asyncio.TaskGroup], None]
);
