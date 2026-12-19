"""Drive one timer and two independent asyncio reader tasks in a Rune window."""

import os;
import sys;
import from desktop { El, text, stage_component_window, update_window_revision, run_async_window }
import from desktop_scheduler { desktop_scheduler, desktop_turn }
import from native_scheduler { start_job, delay_job, wait_descriptor, close_scheduler }
import from native_ui {
    Cell,
    native_root,
    component,
    state_cell,
    write_cell,
    poll_view,
    submit_view,
    commit_view,
    abort_view,
    close_root,
}

glob ui = native_root(),
     scheduler = desktop_scheduler(),
     fds = [int(sys.argv[1]), int(sys.argv[2])],
     observed: list[int] = [],
     values: list[int] = [],
     announced = False,
     idle_polls = 0,
     failures: list[str] = [];

def require(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

async def signal {
    await delay_job(scheduler, 0.08);
    announced = True;
    require(os.write(fds[0], b"W") == 1, "initial acknowledgement");
}

async def read_one(index: int, count: Cell[int]) {
    await wait_descriptor(scheduler, fds[index]);
    expected = b"A" if index == 0 else b"B";
    require(announced and os.read(fds[index], 1) == expected, "wrong socket");
    observed.append(index);
    write_cell(count, count.read() + index + 1);
    if len(observed) == 1 {
        require(os.write(fds[0], b"W") == 1, "replacement acknowledgement");
    }
}

def installed(revision: int) -> int {
    try {
        commit_view(ui, revision);
        return revision;
    } except Exception as error {
        failures.append(str(error));
        return -1;
    }
}

def tree(token: int) -> El {
    frame = component(ui, "Concurrent", "main");
    value = state_cell(ui, frame, "count", 0);
    values.append(value.read());
    if token == 1 {
        start_job(scheduler, signal);
        start_job(scheduler, lambda -> Coroutine[any, any, None] { return read_one(0, value); });
        start_job(scheduler, lambda -> Coroutine[any, any, None] { return read_one(1, value); });
    }
    submit_view(ui, token);
    return text(str(value.read()));
}

def publish(token: int) {
    update_window_revision(tree(token), token, installed);
}

def turn -> int {
    try {
        if ui.installed == 3 {
            return -1;
        }
        before = len(observed);
        waiting = announced;
        pending = desktop_turn(scheduler);
        if waiting and len(observed) == before {
            idle_polls += 1;
        }
        require(pending == (len(observed) < 2), "unexpected task lifecycle");
        return poll_view(ui, publish);
    } except Exception as error {
        failures.append(str(error));
        return -1;
    }
}

with entry {
    try {
        require(
            poll_view(
                ui,
                lambda (token: int) {
                    require(
                        stage_component_window(tree(token), token, installed, turn), "stage failed"
                    );
                },
            )
                == 1,
            "initial view",
        );
        wait flow run_async_window();
        if len(failures) > 0 {
            raise RuntimeError(failures[0]);
        }
        require(ui.installed == 3 and ui.pending == 0, "missing final acknowledgement");
    } finally {
        try {
            close_scheduler(scheduler, True);
        } finally {
            if ui.pending > 0 {
                abort_view(ui, ui.pending);
            }
            close_root(ui);
        }
    }
    require(ui.schedule.closed and len(observed) == 2, "incomplete shutdown");
    print(observed);
    print(values);
    print(idle_polls);
}
