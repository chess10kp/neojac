"""Exercise committed job lifetime, guarded writes and both close orders."""

import from native_ui {
    NativeRoot,
    native_root,
    begin_view,
    component,
    state_cell,
    submit_view,
    commit_view,
    abort_view,
    close_root,
    ensure_ui,
}
import from native_scheduler {
    UiScheduler,
    SelectorInterest,
    ui_scheduler,
    poll_scheduler,
    delay_job,
    close_scheduler,
}
import from native_jobs { ScheduledCell, scheduled_effect }

glob events: list[str] = [],
     saved: list[ScheduledCell[int]] = [];

async def watch(s: UiScheduler, handle: ScheduledCell[int], label: str) {
    events.append("start " + label);
    saved.append(handle);
    ensure_ui(handle.publish(1), "lost update");
    if label == "done" {
        return;
    }
    try {
        await delay_job(s, 60.0);
    } finally {
        ensure_ui(not handle.publish(999), "cancelled write");
        events.append("stop " + label);
    }
}

def render(ui: NativeRoot, s: UiScheduler, label: str, discard: bool = False) -> int {
    token = begin_view(ui);
    current = -1;
    if label != "" {
        peer = component(ui, "Other", "peer");
        foreign = state_cell(ui, peer, "value", 0);
        frame = component(ui, "Consumer", "cell");
        count = state_cell(ui, frame, "count", 0);
        current = count.read();
        start = lambda (handle: ScheduledCell[int]) -> Coroutine[any, any, None] {
            return watch(s, handle, label);
        };
        rejected = False;
        try {
            scheduled_effect(ui, frame, "foreign", [], s, foreign, start);
        } except RuntimeError as err {
            rejected = str(err) == "scheduled effect needs local state";
        }
        ensure_ui(rejected, "sibling cell accepted");
        scheduled_effect(ui, frame, "load", [label], s, count, start);
    }
    submit_view(ui, token);
    if discard {
        abort_view(ui, token);
    } else {
        commit_view(ui, token);
    }
    return current;
}

def exercise(detached: bool) {
    events.clear();
    saved.clear();
    replace = lambda (generation: int, items: list[SelectorInterest]) -> bool { return True; };
    wake = lambda (us: int) -> bool { return True; };
    s = ui_scheduler(replace, wake);
    ui = native_root();
    try {
        render(ui, s, "discarded", True);
        render(ui, s, "never");
        render(ui, s, "a");
        ensure_ui(poll_scheduler(s) and ui.schedule.dirty, "initial job");
        ensure_ui(render(ui, s, "a") == 1, "state update");
        render(ui, s, "discarded", True);
        ensure_ui(poll_scheduler(s) and events == ["start a"], "restarted job");
        render(ui, s, "b");
        ensure_ui(not saved[0].publish(2), "replacement race");
        ensure_ui(poll_scheduler(s), "replacement");
        render(ui, s, "");
        ensure_ui(not saved[1].publish(3) and not poll_scheduler(s), "unmount race");
        ensure_ui(render(ui, s, "done") == 0, "fresh state");
        ensure_ui(not poll_scheduler(s) and not saved[2].publish(4), "completed task");
        render(ui, s, "final");
        ensure_ui(poll_scheduler(s), "shutdown job");
    } finally {
        if detached {
            close_scheduler(s, True);
            close_root(ui);
        } else {
            close_root(ui);
            close_scheduler(s);
        }
    }
    ensure_ui(
        events == [
            "start a",
            "stop a",
            "start b",
            "stop b",
            "start done",
            "start final",
            "stop final",
        ],
        "lifetime mismatch",
    );
    ensure_ui(not saved[-1].publish(5), "write after close");
    print(events);
}

with entry {
    exercise(False);
    exercise(True);
}
