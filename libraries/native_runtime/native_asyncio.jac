"""The asyncio loop a native root hosts its async effects on."""

import asyncio;
import math;
import selectors;
import threading;

obj:priv EndTurn(Exception) {}

class:priv TurnSelector(selectors.EpollSelector) {
    has enabled: bool = False,
        selected: bool = False,
        delay: float | None = None;
    def init;
    override def select(
        timeout: float | None = None
    ) -> list[tuple[selectors.SelectorKey, int]];
}

obj UiLoop {
    has:priv selector: TurnSelector,
             loop: asyncio.AbstractEventLoop,
             watch: Callable[[int, int], bool],
             wake: Callable[[int], bool],
             jobs: list[asyncio.Task],
             owner: int = threading.get_ident(),
             generation: int = 0,
             running: bool = False,
             closed: bool = False;
}

def ui_loop(watch: Callable[[int, int], bool], wake: Callable[[int], bool]) -> UiLoop;
def async_active(host: UiLoop) -> bool;
def:priv check_ui_loop(host: UiLoop);
def:priv reap_async(host: UiLoop);
def spawn_async(
    host: UiLoop, start: Callable[[], Coroutine[any, any, None]]
) -> asyncio.Task;
def cancel_async(host: UiLoop, task: asyncio.Task) -> bool;
def poll_async(host: UiLoop, generation: int = 0) -> bool;
def close_async(host: UiLoop, detached: bool = False);
