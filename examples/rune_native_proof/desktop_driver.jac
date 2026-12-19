"""Run a native component in a Rune window: submission, acknowledgement and shutdown."""

import from native {
    El,
    stage_component_window,
    update_window_revision,
    run_staged_window,
    run_async_window,
}
import from desktop_asyncio { desktop_asyncio, asyncio_turn }
import from native_asyncio { UiLoop, close_async }
import from desktop_scheduler { desktop_scheduler, desktop_turn }
import from native_scheduler { UiScheduler, close_scheduler }
import from native_ui {
    NativeRoot,
    native_root,
    begin_view,
    poll_view,
    submit_view,
    abort_view,
    commit_view,
    close_root,
}

def run_component(view: Callable[[NativeRoot, int], El], should_close: Callable[[], bool]) {
    drive_component(view, should_close, None, None);
}

def run_scheduled_component(
    view: Callable[[NativeRoot, int, UiScheduler], El], should_close: Callable[[], bool]
) {
    jobs = desktop_scheduler();
    render = lambda (ui: NativeRoot, token: int) -> El { return view(ui, token, jobs); };
    drive_component(render, should_close, jobs, None);
}

def run_async_component(
    view: Callable[[NativeRoot, int, UiLoop], El], should_close: Callable[[], bool]
) {
    host = desktop_asyncio();
    render = lambda (ui: NativeRoot, token: int) -> El { return view(ui, token, host); };
    drive_component(render, should_close, None, host);
}

def:priv drive_component(
    view: Callable[[NativeRoot, int], El],
    should_close: Callable[[], bool],
    jobs: UiScheduler | None,
    host: UiLoop | None,
) {
    ui = native_root();
    errors: list[str] = [];
    installed = lambda (revision: int) -> int {
        try {
            commit_view(ui, revision);
            return revision;
        } except Exception as error {
            errors.append(str(error));
            return -1;
        }
    };
    publish = lambda (revision: int) {
        next_view = view(ui, revision);
        submit_view(ui, revision);
        update_window_revision(next_view, revision, installed);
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
        if not stage_component_window(first, token, installed, poll) {
            raise RuntimeError("Rune refused the first view");
        }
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
