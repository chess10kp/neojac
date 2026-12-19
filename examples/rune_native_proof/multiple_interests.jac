"""Let Rune wake asyncio for either reader, then retire only the winner."""

import asyncio;
import os;
import sys;
import from desktop {
    DescriptorSnapshot,
    El,
    text,
    stage_component_window,
    update_window_revision,
    run_async_window,
    request_turn,
    ready_generation,
    window_thread,
}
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
     loop = asyncio.new_event_loop(),
     arrived = asyncio.Event(),
     jobs: list[asyncio.Task] = [],
     fds = [int(sys.argv[1]), int(sys.argv[2])],
     observed: list[int] = [],
     values: list[int] = [],
     owner = window_thread(),
     waiting = False,
     idle_polls = 0;

def require(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

def receive(index: int) {
    require(window_thread() == owner and index not in observed, "stale reader");
    expected = b"A" if index == 0 else b"B";
    require(os.read(fds[index], 1) == expected, "wrong socket");
    observed.append(index);
    waiting = False;
    arrived.set();
    require(request_turn(0), "resume failed");
}

async def advance(count: Cell[int]) {
    require(asyncio.get_running_loop() is loop, "wrong asyncio loop");
    for generation in [1, 2] {
        batch = DescriptorSnapshot.new();
        for index in range(2) {
            if index not in observed {
                require(batch.add(fds[index], True, False), "invalid reader");
            }
        }
        require(batch.install(generation), "watch failed");
        require(not batch.install(generation + 1), "batch reused");
        waiting = True;
        require(os.write(fds[0], b"W") == 1, "watch acknowledgement");
        await arrived.wait();
        arrived.clear();
        require(len(observed) == generation, "unexpected simultaneous input");
        write_cell(count, count.read() + observed[-1] + 1);
    }
    require(DescriptorSnapshot.new().install(3), "retirement failed");
}

def installed(revision: int) -> int {
    commit_view(ui, revision);
    return revision;
}

def tree(token: int) -> El {
    frame = component(ui, "TwoSockets", "main");
    count = state_cell(ui, frame, "count", 0);
    values.append(count.read());
    if token == 1 {
        jobs.append(loop.create_task(advance(count)));
    }
    submit_view(ui, token);
    return text(str(count.read()));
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
        registered: list[int] = [];
        callbacks: list[Callable[[], None]] = [lambda { receive(0); }, lambda { receive(1); }];
        try {
            if generation > 0 {
                require(waiting and generation == len(observed) + 1, "stale generation");
                for index in range(2) {
                    if index not in observed {
                        loop.add_reader(fds[index], callbacks[index]);
                        registered.append(fds[index]);
                    }
                }
            } elif waiting {
                idle_polls += 1;
            }
            loop.call_soon(loop.stop);
            loop.run_forever();
        } finally {
            for fd in registered {
                require(loop.remove_reader(fd), "reader missing");
            }
        }
        if generation > 0 {
            require(len(observed) == generation, "selector did not consume readiness");
        }
        if jobs[0].done() {
            jobs[0].result();
        }
        return poll_view(ui, publish);
    } except Exception as error {
        print(str(error));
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
    require(ui.schedule.closed and len(observed) == 2, "incomplete shutdown");
    print(observed);
    print(values);
    print(idle_polls);
}
