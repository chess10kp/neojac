"""Exercise UI effects driven by native asyncio including cancellation races."""

import asyncio;
import threading;
import socket;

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
import from native_asyncio { UiLoop, ui_loop, poll_async, close_async }
import from native_async_effects { AsyncCell, async_effect }

glob events: list[str] = [],
     saved: list[AsyncCell[int]] = [];

async def watch(handle: AsyncCell[int], label: str) {
    events.append("start " + label);
    saved.append(handle);
    writes: list[bool] = [];
    worker = threading.Thread(target=lambda { writes.append(handle.publish(999)); });
    worker.start();
    worker.join();
    ensure_ui(writes == [False], "worker publication");
    ensure_ui(handle.publish(1), "lost update");
    if label == "done" {
        return;
    }
    try {
        await asyncio.sleep(60.0);
    } finally {
        # Clearing asyncio cancellation must not restore a retired UI lease.
        task = asyncio.current_task();
        if task is not None {
            requests = task.cancelling();
            ensure_ui(requests > 0, "expected cancellation");
            for i in range(requests) {
                task.uncancel();
            }
            ensure_ui(task.cancelling() == 0, "cancellation still pending");
        }
        ensure_ui(not handle.publish(999), "cancelled write");
        events.append("stop " + label);
    }
}

def render(ui: NativeRoot, s: UiLoop, label: str, discard: bool = False) -> int {
    token = begin_view(ui);
    current = -1;
    if label != "" {
        peer = component(ui, "Other", "peer");
        foreign = state_cell(ui, peer, "value", 0);
        frame = component(ui, "Consumer", "cell");
        count = state_cell(ui, frame, "count", 0);
        current = count.read();
        start = lambda (handle: AsyncCell[int]) -> Coroutine[any, any, None] {
            return watch(handle, label);
        };
        rejected = False;
        try {
            async_effect(ui, frame, "foreign", [], s, foreign, start);
        } except RuntimeError as err {
            rejected = str(err) == "async effect needs local state";
        }
        ensure_ui(rejected, "sibling cell accepted");
        async_effect(ui, frame, "load", [label], s, count, start);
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
    watch_fd = lambda (generation: int, fd: int) -> bool { return True; };
    wake = lambda (us: int) -> bool { return True; };
    s = ui_loop(watch_fd, wake);
    ui = native_root();
    try {
        render(ui, s, "discarded", True);
        render(ui, s, "never");
        render(ui, s, "a");
        ensure_ui(poll_async(s) and ui.schedule.dirty, "initial job");
        ensure_ui(render(ui, s, "a") == 1, "state update");
        render(ui, s, "discarded", True);
        ensure_ui(poll_async(s) and events == ["start a"], "restarted job");
        render(ui, s, "b");
        ensure_ui(not saved[0].publish(2), "replacement race");
        ensure_ui(poll_async(s), "replacement");
        render(ui, s, "");
        ensure_ui(not saved[1].publish(3) and not poll_async(s), "unmount race");
        ensure_ui(render(ui, s, "done") == 0, "fresh state");
        ensure_ui(not poll_async(s) and not saved[2].publish(4), "completed task");
        render(ui, s, "final");
        ensure_ui(poll_async(s), "shutdown job");
    } finally {
        if detached {
            close_async(s, True);
            close_root(ui);
        } else {
            close_root(ui);
            close_async(s);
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

async def receive(client: socket.socket, handle: AsyncCell[int]) {
    try {
        await asyncio.get_running_loop().sock_recv(client, 1);
        raise RuntimeError("unmounted reader consumed input");
    } finally {
        ensure_ui(not handle.publish(999), "reader cleanup publication");
        events.append("exit");
    }
}

async def fail(handle: AsyncCell[int]) {
    saved.append(handle);
    raise RuntimeError("load failed");
}

def races {
    events.clear();
    saved.clear();
    listener = socket.socket();
    peer = socket.socket();
    try {
        listener.bind(("127.0.0.1", 0));
        listener.listen(1);
        peer.connect(listener.getsockname());
        (client, addr) = listener.accept();
        client.setblocking(False);
        watch_fd = lambda (generation: int, fd: int) -> bool { return True; };
        wake = lambda (us: int) -> bool { return True; };
        host = ui_loop(watch_fd, wake);
        ui = native_root();
        try {
            token = begin_view(ui);
            frame = component(ui, "Stream", "id");
            value = state_cell(ui, frame, "value", 0);
            start = lambda (handle: AsyncCell[int]) -> Coroutine[any, any, None] {
                return receive(client, handle);
            };
            async_effect(ui, frame, "read", [], host, value, start);
            submit_view(ui, token);
            commit_view(ui, token);
            ensure_ui(poll_async(host), "reader inactive");
            peer.sendall(b"x");
            render(ui, host, "");
            ensure_ui(not poll_async(host, 1) and events == ["exit"], "reader unmount");
            ensure_ui(client.recv(1) == b"x", "retired byte consumed");
            token = begin_view(ui);
            frame = component(ui, "Stream", "id");
            value = state_cell(ui, frame, "value", 0);
            async_effect(ui, frame, "read", [], host, value, fail);
            submit_view(ui, token);
            commit_view(ui, token);
            try {
                poll_async(host);
            } except RuntimeError as err {
                events.append(str(err));
            }
            ensure_ui(
                events == ["exit", "load failed"] and not saved[0].publish(1),
                "failed job publication",
            );
        } finally {
            close_async(host);
            close_root(ui);
            client.close();
        }
    } finally {
        peer.close();
        listener.close();
    }
    print("socket retirement and failed job passed");
}

with entry {
    exercise(False);
    exercise(True);
    races();
}
