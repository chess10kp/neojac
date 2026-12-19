"""Descriptor interests and turn requests that drive a Rune window's scheduler."""

import from desktop { DescriptorSnapshot, request_turn, ready_generation }
import from native_scheduler { UiScheduler, SelectorInterest, ui_scheduler, poll_scheduler }

def replace_descriptors(generation: int, interests: list[SelectorInterest]) -> bool {
    batch = DescriptorSnapshot.new();
    for item in interests {
        if not batch.add(item.fd, item.read, item.write) {
            return False;
        }
    }
    return batch.install(generation);
}

def desktop_scheduler -> UiScheduler {
    return ui_scheduler(replace_descriptors, lambda (us: int) -> bool { return request_turn(us); });
}

def desktop_turn(s: UiScheduler) -> bool {
    return poll_scheduler(s, ready_generation());
}
