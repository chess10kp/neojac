"""Connect a native asyncio event loop to a Linux Rune window."""

import from desktop { watch_descriptor, request_turn, ready_generation }
import from native_asyncio { UiLoop, ui_loop, poll_async }

def desktop_asyncio -> UiLoop {
    watch = lambda (generation: int, fd: int) -> bool {
        return watch_descriptor(generation, fd, fd >= 0, False);
    };
    return ui_loop(watch, lambda (us: int) -> bool { return request_turn(us); });
}

def asyncio_turn(host: UiLoop) -> bool {
    return poll_async(host, ready_generation());
}
