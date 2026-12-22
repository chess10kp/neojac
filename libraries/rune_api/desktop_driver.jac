"""Run a native component in a Rune window: submission, acknowledgement and shutdown."""

import from stdjac.native_asyncio { UiLoop, close_async }
import from stdjac.native_scheduler { UiScheduler, close_scheduler }
import from stdjac.native_ui {
    NativeRoot,
    native_root,
    begin_view,
    poll_view,
    submit_view,
    abort_view,
    commit_view,
    mark_shown,
    close_root,
}

def run_component(
    view: Callable[[NativeRoot, int], El], should_close: Callable[[], bool]
);

def run_scene_component(
    view: Callable[[NativeRoot, int], ComponentScene], should_close: Callable[[], bool]
);

def run_scheduled_component(
    view: Callable[[NativeRoot, int, UiScheduler], El], should_close: Callable[[], bool]
);

def run_async_component(
    view: Callable[[NativeRoot, int, UiLoop], El], should_close: Callable[[], bool]
);

def:priv drive_component(
    view: Callable[[NativeRoot, int], ComponentScene],
    should_close: Callable[[], bool],
    jobs: UiScheduler | None,
    host: UiLoop | None,
);
