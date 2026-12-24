impl run_scene_component(
    view: Callable[[NativeRoot, int], ComponentScene], should_close: Callable[[], bool]
) {
    ui = native_root();
    errors: list[Exception] = [];
    shown = lambda (revision: int) -> int {
        try {
            mark_shown(ui, revision);
            return revision;
        } except Exception as error {
            errors.append(error);
            return -1;
        }
    };
    publish = lambda (revision: int) {
        next_view = view(ui, revision);
        submit_view(ui, revision);
        update_window_revision(next_view, revision, shown);
        commit_view(ui, revision);
    };
    poll = lambda -> int {
        try {
            if should_close() {
                return -1;
            }
            return poll_view(ui, publish);
        } except Exception as error {
            errors.append(error);
            return -1;
        }
    };
    try {
        token = begin_view(ui);
        first = view(ui, token);
        submit_view(ui, token);
        if not stage_component_window(first, token, shown, poll) {
            raise RuntimeError("Rune refused the first view");
        }
        commit_view(ui, token);
        wait flow run_staged_window();
    } finally {
        if ui.pending > 0 {
            abort_view(ui, ui.pending);
        }
        close_root(ui);
    }
    if len(errors) > 0 {
        raise errors[0];
    }
}
