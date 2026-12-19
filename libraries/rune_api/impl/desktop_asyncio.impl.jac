impl desktop_asyncio -> UiLoop {
    watch = lambda (generation: int, fd: int) -> bool {
        return watch_descriptor(generation, fd, fd >= 0, False);
    };
    return ui_loop(watch, lambda (us: int) -> bool { return request_turn(us); });
}

impl asyncio_turn(host: UiLoop) -> bool {
    return poll_async(host, ready_generation());
}
