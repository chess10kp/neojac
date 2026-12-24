"""Run a native component in a Rune window: submission, acknowledgement and shutdown."""

import from native_runtime.native_ui {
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

def run_scene_component(
    view: Callable[[NativeRoot, int], ComponentScene], should_close: Callable[[], bool]
);
