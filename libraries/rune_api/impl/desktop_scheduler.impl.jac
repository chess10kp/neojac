impl replace_descriptors(generation: int, interests: list[SelectorInterest]) -> bool {
    batch = DescriptorSnapshot.new();
    for item in interests {
        if not batch.add(item.fd, item.read, item.write) {
            return False;
        }
    }
    return batch.install(generation);
}

impl desktop_scheduler -> UiScheduler {
    return ui_scheduler(
        replace_descriptors, lambda (us: int) -> bool { return request_turn(us); }
    );
}

impl desktop_turn(s: UiScheduler) -> bool {
    return poll_scheduler(s, ready_generation());
}
