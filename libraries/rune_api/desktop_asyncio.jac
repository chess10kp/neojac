"""Connect a native asyncio event loop to a Linux Rune window."""

import from native_runtime.native_asyncio { UiLoop, ui_loop, poll_async }

def desktop_asyncio -> UiLoop;

def asyncio_turn(host: UiLoop) -> bool;
