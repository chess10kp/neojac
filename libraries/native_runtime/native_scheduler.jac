"""The scheduler that runs a native root's jobs and socket waits."""

import asyncio;
import math;
import threading;

obj SelectorInterest {
    has fd: int,
        read: bool = False,
        write: bool = False;
}

obj SchedulerWait {
    has event: asyncio.Event,
        fd: int = -1,
        write: bool = False,
        deadline: float = 0.0;
}

obj UiScheduler {
    has:priv loop: asyncio.AbstractEventLoop,
             replace: Callable[[int, list[SelectorInterest]], bool],
             wake: Callable[[int], bool],
             jobs: list[asyncio.Task],
             waiting: list[SchedulerWait],
             owner: int = threading.get_ident(),
             generation: int = 0,
             armed: bool = False,
             dirty: bool = False,
             started: bool = False,
             running: bool = False,
             closed: bool = False,
             again: bool = False;
}

def ui_scheduler(
    replace: Callable[[int, list[SelectorInterest]], bool], wake: Callable[[int], bool]
) -> UiScheduler;

def scheduler_active(s: UiScheduler) -> bool;

def:priv scheduler_owner(s: UiScheduler);

def notify_scheduler(s: UiScheduler);

def start_job(
    s: UiScheduler, start: Callable[[], Coroutine[any, any, None]]
) -> asyncio.Task;

def cancel_job(s: UiScheduler, job: asyncio.Task) -> bool;

async def wait_descriptor(s: UiScheduler, fd: int, write: bool = False);

async def delay_job(s: UiScheduler, seconds: float);

def:priv scheduler_callback(s: UiScheduler, item: SchedulerWait) -> Callable[[], None];

def:priv scheduler_interests(s: UiScheduler);

def poll_scheduler(s: UiScheduler, generation: int = 0) -> bool;

def close_scheduler(s: UiScheduler, detached: bool = False);
