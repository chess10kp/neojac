"""A native Jac task driven by Rune deadlines and external descriptor readiness."""

import asyncio;
import os;
import sys;
import from desktop {
    El,
    text,
    col,
    stage_component_window,
    update_window_revision,
    run_async_window,
    request_turn,
    watch_descriptor,
    ready_generation,
    window_thread,
}
import from native_ui {
    native_root,
    begin_view,
    component,
    submit_view,
    commit_view,
    close_root,
    state_cell,
    write_cell,
    poll_view,
    abort_view,
    Cell,
}

glob ui = native_root(),
     loop = asyncio.new_event_loop(),
     values: list[int] = [],
     events: list[str] = [],
     jobs: list[asyncio.Task] = [],
     wake = asyncio.Event(),
     target_time = 0.0,
     watching = False,
     idle_polls = 0,
     owner = window_thread(),
     fd = int(sys.argv[1]),
     signal_fd = int(sys.argv[2]);

def require(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

def resume {
    require(window_thread() == owner, "foreign wake");
    wake.set();
    require(request_turn(0), "cannot resume task");
}

def consume {
    require(loop.remove_reader(fd), "missing reader");
    require(watch_descriptor(2, -1, False, False), "reader retirement");
    require(os.read(fd, 1) == b"R", "lost input");
    watching = False;
    resume();
}

async def advance(count: Cell[int]) {
    require(asyncio.get_running_loop() is loop, "wrong asyncio loop");
    target_time = loop.time() + 0.08;
    loop.call_at(target_time, resume);
    await wake.wait();
    wake.clear();
    require(loop.time() >= target_time - 0.001, "early timer");
    target_time = 0.0;
    events.append("timer");
    write_cell(count, 1);
    require(watch_descriptor(1, fd, True, False), "watch failed");
    watching = True;
    require(os.write(signal_fd, b"W") == 1, "cannot signal readiness");
    await wake.wait();
    require(window_thread() == owner and not watching, "wrong reader thread");
    events.append("reader");
    write_cell(count, 2);
}

def installed(revision: int) -> int {
    commit_view(ui, revision);
    return revision;
}

def tree(token: int) -> El {
    frame = component(ui, "AsyncCounter", "main");
    count = state_cell(ui, frame, "count", 0);
    values.append(count.read());
    if token == 1 {
        jobs.append(loop.create_task(advance(count)));
    }
    submit_view(ui, token);
    return col().w_full().h_full().child(text(str(count.read())));
}

def publish(token: int) {
    update_window_revision(tree(token), token, installed);
}

def turn -> int {
    try {
        require(window_thread() == owner, "foreign poll");
        if ui.installed == 3 {
            return -1;
        }
        generation = ready_generation();
        if watching and generation == 0 {
            idle_polls += 1;
        }
        if generation != 0 {
            require(generation == 1 and watching, "stale readiness");
            loop.add_reader(fd, consume);
        }
        loop.call_soon(loop.stop);
        loop.run_forever();
        if target_time > 0.0 {
            require(request_turn(max(0, int((target_time - loop.time()) * 1000000))), "timer");
        }
        return poll_view(ui, publish);
    } except Exception as error {
        print(str(error));
        return -1;
    }
}

with entry {
    try {
        token = begin_view(ui);
        require(stage_component_window(tree(token), token, installed, turn), "stage failed");
        wait flow run_async_window();
        require(ui.installed == 3 and ui.pending == 0, "missing final acknowledgement");
        require(len(jobs) == 1 and jobs[0].done(), "task still running");
        jobs[0].result();
    } finally {
        if ui.pending > 0 {
            abort_view(ui, ui.pending);
        }
        try {
            for job in jobs {
                if not job.done() {
                    job.cancel();
                    try {
                        loop.run_until_complete(job);
                    } except asyncio.CancelledError {}
                }
            }
        } finally {
            loop.close();
            close_root(ui);
        }
    }
    require(ui.schedule.closed and values == [0, 1, 2], "installation trace");
    require(events == ["timer", "reader"], "missing async input");
    print(values);
    print(events);
    print(idle_polls);
}
