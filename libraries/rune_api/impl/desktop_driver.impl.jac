impl run_component(
    view: Callable[[NativeRoot, int], El], should_close: Callable[[], bool]
) {
    render = lambda (ui: NativeRoot, token: int) -> ComponentScene {
        return ComponentScene.new(view(ui, token));
    };
    drive_component(render, should_close, None, None);
}

impl run_scene_component(
    view: Callable[[NativeRoot, int], ComponentScene], should_close: Callable[[], bool]
) {
    drive_component(view, should_close, None, None);
}

impl run_scheduled_component(
    view: Callable[[NativeRoot, int, UiScheduler], El], should_close: Callable[[], bool]
) {
    jobs = desktop_scheduler();
    render = lambda (ui: NativeRoot, token: int) -> ComponentScene {
        return ComponentScene.new(view(ui, token, jobs));
    };
    drive_component(render, should_close, jobs, None);
}

impl run_async_component(
    view: Callable[[NativeRoot, int, UiLoop], El], should_close: Callable[[], bool]
) {
    host = desktop_asyncio();
    render = lambda (ui: NativeRoot, token: int) -> ComponentScene {
        return ComponentScene.new(view(ui, token, host));
    };
    drive_component(render, should_close, None, host);
}

impl drive_component(
    view: Callable[[NativeRoot, int], ComponentScene],
    should_close: Callable[[], bool],
    jobs: UiScheduler | None,
    host: UiLoop | None,
) {
    ui = native_root();
    errors: list[str] = [];
    shown = lambda (revision: int) -> int {
        try {
            mark_shown(ui, revision);
            return revision;
        } except Exception as error {
            errors.append(str(error));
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
            if jobs is not None {
                desktop_turn(jobs);
            }
            if host is not None {
                asyncio_turn(host);
            }
            return poll_view(ui, publish);
        } except Exception as error {
            errors.append(str(error));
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
        if jobs is None and host is None {
            wait flow run_staged_window();
        } else {
            wait flow run_async_window();
        }
    } finally {
        try {
            if jobs is not None {
                close_scheduler(jobs, True);
            }
            if host is not None {
                close_async(host, True);
            }
        } finally {
            if ui.pending > 0 {
                abort_view(ui, ui.pending);
            }
            close_root(ui);
        }
    }
    if len(errors) > 0 {
        raise RuntimeError(errors[0]);
    }
}
