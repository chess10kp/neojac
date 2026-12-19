"""Native asyncio driver conformance using a Linux pipe and a deferred host."""

import asyncio;
import os;
import socket;
import sys;
import from native_driver {
    ViewDriver,
    InputHandler,
    bind_input,
    view_driver,
    drive_views,
    dispatch_input,
    publish_update,
    resolve_view,
    stop_views,
}
import from native_tasks { TaskLease, task_effect }
import from native_ui { Cell, component, state_cell, write_cell, submit_view, commit_view }

def expect(ok: bool) {
    if not ok {
        raise RuntimeError("driver assertion");
    }
}

async def reader(
    driver: ViewDriver,
    lease: TaskLease,
    count: Cell[int],
    fd: int,
    events: list[str],
    listening: asyncio.Event,
) {
    loop = asyncio.get_running_loop();
    readable = asyncio.Event();
    loop.add_reader(fd, readable.set);
    try {
        listening.set();
        await readable.wait();
        # Invalidate any duplicate level-triggered callback before rearming.
        expect(loop.remove_reader(fd));
        expect(os.read(fd, 1) == b"A");
        readable.clear();
        loop.add_reader(fd, readable.set);
        events.append("pipe");
        expect(publish_update(driver, lease, count, 3));
        expect(publish_update(driver, lease, count, 4));
        await readable.wait();
        raise RuntimeError("unexpected second read");
    } finally {
        expect(loop.remove_reader(fd));
        expect(not publish_update(driver, lease, count, 999));
        events.append("retired");
    }
}

async def exercise(cancel: bool) {
    driver = view_driver();
    ui = driver.ui;
    events: list[str] = [];
    views: list[int] = [];
    listening = asyncio.Event();
    submitted = asyncio.Event();
    handlers: list[InputHandler] = [];
    (r, w) = os.pipe();
    try {
        queue = lambda (token: int, group: asyncio.TaskGroup) -> None {
            frame = component(ui, "Counter", "main");
            count = state_cell(ui, frame, "count", 0);
            views.append(count.read());
            task_effect(
                ui,
                frame,
                "reader",
                [],
                group,
                lambda (lease: TaskLease) -> Coroutine[any, any, None] {
                    return reader(driver, lease, count, r, events, listening);
                },
            );
            if token == 1 {
                handlers.append(
                    bind_input(
                        driver,
                        lambda -> int {
                            write_cell(count, count.read() + 1);
                            return count.read();
                        },
                    ),
                );
            }
            submit_view(ui, token);
            if token == 1 {
                commit_view(ui, token);
            } else {
                submitted.set();
            }
        };
        async with asyncio.TaskGroup() as host {
            worker = host.create_task(drive_views(driver, queue));
            await listening.wait();
            await asyncio.sleep(0.055);
            expect(driver.turns == 1 and views == [0]);
            events.append("timer");
            expect(dispatch_input(driver, handlers[0]) == 1);
            expect(dispatch_input(driver, handlers[0]) == 2);
            await submitted.wait();
            submitted.clear();
            expect(views == [0, 2] and ui.pending == 2);
            expect(dispatch_input(driver, handlers[0]) == 3);
            await asyncio.sleep(0);
            expect(driver.turns == 2);
            resolve_view(driver, 2, True);
            stale = False;
            try {
                dispatch_input(driver, handlers[0]);
            } except RuntimeError as err {
                stale = str(err) == "inactive handler";
            }
            expect(stale);
            await submitted.wait();
            submitted.clear();
            expect(views == [0, 2, 3]);
            resolve_view(driver, 3, False);
            await submitted.wait();
            submitted.clear();
            expect(views == [0, 2, 3, 3]);
            resolve_view(driver, 4, True);
            expect(os.write(w, b"A") == 1);
            await submitted.wait();
            expect(views == [0, 2, 3, 3, 4]);
            resolve_view(driver, 5, True);
            await asyncio.sleep(0.025);
            expect(driver.turns == 5);
            # Make the registered descriptor readable during shutdown. Neither
            # cancellation nor normal stop may dispatch a second read.
            expect(os.write(w, b"Z") == 1);
            if cancel {
                worker.cancel();
            } else {
                stop_views(driver);
                stop_views(driver);
            }
        }
        expect(ui.schedule.closed and ui.pending == 0);
        expect(events == ["timer", "pipe", "retired"]);
        expect(not asyncio.get_running_loop().remove_reader(r));
        expect(os.read(r, 1) == b"Z");
        expect(views == [0, 2, 3, 3, 4] and driver.turns == 5);
        if cancel {
            print("live reader cancellation passed");
        } else {
            print(views);
            print(events);
        }
    } finally {
        os.close(r);
        os.close(w);
    }
}

async def check_shutdown {
    for cancel in [False, True] {
        driver = view_driver();
        queued = asyncio.Event();
        queue = lambda (token: int, group: asyncio.TaskGroup) -> None {
            submit_view(driver.ui, token);
            queued.set();
        };
        async with asyncio.TaskGroup() as host {
            worker = host.create_task(drive_views(driver, queue));
            await queued.wait();
            expect(driver.ui.pending == 1);
            if cancel {
                worker.cancel();
            } else {
                stop_views(driver);
            }
        }
        expect(driver.stopping and driver.ui.schedule.closed and driver.ui.pending == 0);
        rejected = False;
        try {
            resolve_view(driver, 1, True);
        } except RuntimeError {
            rejected = True;
        }
        expect(rejected);
    }
    driver = view_driver();
    broken = lambda (token: int, group: asyncio.TaskGroup) -> None {
        submit_view(driver.ui, token);
        raise RuntimeError("queue failed");
    };
    rejected = False;
    try {
        await drive_views(driver, broken);
    } except ExceptionGroup as errors {
        rejected = len(errors.exceptions) == 1 and str(errors.exceptions[0]) == "queue failed";
    }
    expect(rejected and driver.ui.schedule.closed and driver.ui.pending == 0);
    stopped = view_driver();
    stop_views(stopped);
    await drive_views(stopped, broken);
    expect(stopped.turns == 0 and stopped.ui.schedule.closed);
    print("driver shutdown passed");
}

async def delayed(
    driver: ViewDriver,
    peer: ViewDriver,
    lease: TaskLease,
    cell: Cell[int],
    other: list[Cell[int]],
    mounted: asyncio.Event,
) {
    await mounted.wait();
    await asyncio.sleep(0.040);
    expect(driver.turns == 1 and peer.turns == 1);
    expect(not publish_update(peer, lease, cell, 8));
    expect(not publish_update(driver, lease, other[0], 9));
    expect(not publish_update(peer, lease, other[0], 10));
    expect(cell.read() == 0 and other[0].read() == 0);
    expect(not driver.ui.schedule.dirty and not peer.ui.schedule.dirty);
    expect(publish_update(driver, lease, cell, 1));
}

async def check_timer {
    driver = view_driver();
    peer = view_driver();
    mounted = asyncio.Event();
    done = asyncio.Event();
    other: list[Cell[int]] = [];
    handlers: list[InputHandler] = [];
    queue_peer = lambda (token: int, group: asyncio.TaskGroup) -> None {
        frame = component(peer.ui, "Observer", "key");
        other.append(state_cell(peer.ui, frame, "count", 0));
        handlers.append(bind_input(peer, lambda -> int { return 7; }));
        submit_view(peer.ui, token);
        commit_view(peer.ui, token);
        mounted.set();
    };
    queue = lambda (token: int, group: asyncio.TaskGroup) -> None {
        frame = component(driver.ui, "Observer", "key");
        value = state_cell(driver.ui, frame, "count", 0);
        task_effect(
            driver.ui,
            frame,
            "timer",
            [],
            group,
            lambda (lease: TaskLease) -> Coroutine[any, any, None] {
                return delayed(driver, peer, lease, value, other, mounted);
            },
        );
        submit_view(driver.ui, token);
        commit_view(driver.ui, token);
        if value.read() == 1 {
            done.set();
        }
    };
    async with asyncio.TaskGroup() as host {
        host.create_task(drive_views(driver, queue));
        host.create_task(drive_views(peer, queue_peer));
        await mounted.wait();
        rejected = False;
        try {
            dispatch_input(driver, handlers[0]);
        } except RuntimeError as err {
            rejected = str(err) == "foreign handler";
        }
        expect(rejected and dispatch_input(peer, handlers[0]) == 7);
        await done.wait();
        expect(driver.turns == 2 and peer.turns == 1 and other[0].read() == 0);
        stop_views(driver);
        stop_views(peer);
    }
    print("timer and root isolation passed");
}

async def receive(
    driver: ViewDriver,
    lease: TaskLease,
    value: Cell[int],
    client: socket.socket,
    listening: asyncio.Event,
) {
    loop = asyncio.get_running_loop();
    listening.set();
    expect(await loop.sock_recv(client, 1) == b"B");
    expect(publish_update(driver, lease, value, 1));
}

async def check_tcp {
    loop = asyncio.get_running_loop();
    listener = socket.socket();
    client = socket.socket();
    try {
        listener.bind(("127.0.0.1", 0));
        listener.listen(1);
        listener.setblocking(False);
        client.setblocking(False);
        await loop.sock_connect(client, listener.getsockname());
        (server, address) = await loop.sock_accept(listener);
        try {
            driver = view_driver();
            listening = asyncio.Event();
            done = asyncio.Event();
            queue = lambda (token: int, group: asyncio.TaskGroup) -> None {
                frame = component(driver.ui, "Socket", "key");
                value = state_cell(driver.ui, frame, "value", 0);
                task_effect(
                    driver.ui,
                    frame,
                    "socket",
                    [],
                    group,
                    lambda (lease: TaskLease) -> Coroutine[any, any, None] {
                        return receive(driver, lease, value, client, listening);
                    },
                );
                submit_view(driver.ui, token);
                commit_view(driver.ui, token);
                if value.read() == 1 {
                    done.set();
                }
            };
            async with asyncio.TaskGroup() as host {
                host.create_task(drive_views(driver, queue));
                await listening.wait();
                expect(driver.turns == 1);
                await loop.sock_sendall(server, b"B");
                await done.wait();
                expect(driver.turns == 2);
                stop_views(driver);
            }
            expect(not loop.remove_reader(client.fileno()));
        } finally {
            server.close();
        }
    } finally {
        client.close();
        listener.close();
    }
    print("TCP loopback passed");
}

with entry {
    asyncio.run(check_shutdown());
    asyncio.run(check_timer());
    asyncio.run(exercise(False));
    asyncio.run(exercise(True));
    if len(sys.argv) > 1 and sys.argv[1] == "--tcp" {
        asyncio.run(check_tcp());
    }
}
