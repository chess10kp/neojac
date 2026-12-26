"""Run a native component in a Rune window: submission, acknowledgement and shutdown."""

import from native_runtime {
    NativeRoot,
    native_root,
    begin_view,
    poll_view,
    submit_view,
    abort_view,
    commit_view,
    mark_shown,
    close_root,
    on_wake,
}

def run_scene_component(view: Callable[[NativeRoot, int], ComponentScene]);
