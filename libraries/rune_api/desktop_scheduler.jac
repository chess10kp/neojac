"""Descriptor interests and turn requests that drive a Rune window's scheduler."""

import from native_runtime.native_scheduler {
    UiScheduler,
    SelectorInterest,
    ui_scheduler,
    poll_scheduler,
}

def replace_descriptors(generation: int, interests: list[SelectorInterest]) -> bool;

def desktop_scheduler -> UiScheduler;

def desktop_turn(s: UiScheduler) -> bool;
