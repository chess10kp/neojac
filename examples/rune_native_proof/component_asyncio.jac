import asyncio;
import socket;
import threading;
import time;
import selectors;
import from native_asyncio { UiLoop, ui_loop, spawn_async, cancel_async, poll_async, close_async }

def expect(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

obj Host {
    has watched: list[int],
        deadlines: list[int];

    def create -> UiLoop {
        watch = lambda (generation: int, fd: int) -> bool {
            expect(generation == len(self.watched) + 1, "bad generation");
            self.watched.append(fd);
            return True;
        };
        request = lambda (us: int) -> bool {
            self.deadlines.append(us);
            return True;
        };
        return ui_loop(watch, request);
    }

    def ready(timeout: float) -> bool {
        selector = selectors.PollSelector();
        try {
            selector.register(self.watched[-1], selectors.EVENT_READ);
            return len(selector.select(timeout)) == 1;
        } finally {
            selector.close();
        }
    }
}

async def timer(events: list[str]) {
    events.append("starting");
    await asyncio.sleep(0.01);
    events.append("timer");
    await asyncio.sleep(0.0);
    events.append("done");
}

async def watch(client: socket.socket, events: list[str]) {
    try {
        expect(await asyncio.get_running_loop().sock_recv(client, 1) == b"z", "bad read");
        events.append("data");
    } finally {
        events.append("exit");
    }
}

def timers {
    host = Host([], []);
    ui = host.create();
    events: list[str] = [];
    try {
        spawn_async(ui, lambda -> Coroutine[any, any, None] { return timer(events); });
        expect(poll_async(ui) and events == ["starting"], "first");
        expect(0 < host.deadlines[-1] <= 10001, "timer delay");
        time.sleep(host.deadlines[-1] / 1000000.0 + 0.002);
        expect(poll_async(ui) and host.deadlines[-1] == 0, "timer continuation");
        expect(
            poll_async(ui) and events == ["starting", "timer"] and host.deadlines[-1] == 0, "yield"
        );
        expect(not poll_async(ui) and events == ["starting", "timer", "done"], "done");
    } finally {
        close_async(ui);
    }
    print("automatic deadlines passed");
}

def sockets {
    listener = socket.socket();
    peer = socket.socket();
    try {
        listener.bind(("127.0.0.1", 0));
        listener.listen(1);
        peer.connect(listener.getsockname());
        (client, addr) = listener.accept();
        client.setblocking(False);
        host = Host([], []);
        ui = host.create();
        events: list[str] = [];
        try {
            spawn_async(ui, lambda -> Coroutine[any, any, None] { return watch(client, events); });
            expect(poll_async(ui) and len(host.deadlines) == 0, "socket idle");
            expect(not host.ready(0.02), "unexpected readiness");
            peer.sendall(b"z");
            expect(host.ready(1.0), "missed readiness");
            expect(poll_async(ui, 1) and host.deadlines[-1] == 0, "socket continuation");
            expect(not poll_async(ui) and events == ["data", "exit"], "socket done");
            expect(not host.ready(0.02), "stale readiness");
            spawn_async(ui, lambda -> Coroutine[any, any, None] { return watch(client, events); });
            expect(poll_async(ui), "shutdown");
        } finally {
            close_async(ui);
            client.close();
        }
        expect(events == ["data", "exit", "exit"] and host.watched[-1] == -1, "cancelled");
    } finally {
        peer.close();
        listener.close();
    }
    print("automatic TCP passed");
}

async def child(events: list[str]) {
    await asyncio.sleep(0.0);
    events.append("child");
}

async def parent_job(events: list[str]) {
    await asyncio.create_task(child(events));
    events.append("parent");
}

async def worker_job(
    events: list[str], loops: list[asyncio.AbstractEventLoop], signal: asyncio.Event
) {
    loops.append(asyncio.get_running_loop());
    await signal.wait();
    events.append("resumed");
}

def wakeups {
    host = Host([], []);
    ui = host.create();
    events: list[str] = [];
    loops: list[asyncio.AbstractEventLoop] = [];
    signal = asyncio.Event();
    owner = threading.get_ident();
    try {
        spawn_async(ui, lambda -> Coroutine[any, any, None] { return parent_job(events); });
        for i in range(8) {
            host.deadlines.clear();
            if not poll_async(ui) {
                break;
            }
            expect(host.deadlines == [0], "missing continuation");
        }
        expect(events == ["child", "parent"], "task join");
        events.clear();
        spawn_async(
            ui, lambda -> Coroutine[any, any, None] { return worker_job(events, loops, signal); }
        );
        expect(host.deadlines[-1] == 0 and poll_async(ui), "worker start");
        deliver = lambda {
            expect(threading.get_ident() == owner, "wrong callback thread");
            events.append("owner");
            signal.set();
        };
        post = lambda {
            try {
                poll_async(ui);
            } except RuntimeError as err {
                events.append(str(err));
            }
            loops[0].call_soon_threadsafe(deliver);
        };
        worker = threading.Thread(target=post);
        worker.start();
        worker.join();
        expect(events == ["UI loop unavailable"] and host.ready(1.0), "self pipe");
        expect(poll_async(ui, 1) and host.deadlines[-1] == 0, "callback");
        expect(not poll_async(ui, 1) and len(host.watched) == 2, "stale readiness");
        expect(events == ["UI loop unavailable", "owner", "resumed"], "worker result");
    } finally {
        close_async(ui);
    }
    print("automatic continuation and worker wake passed");
}

async def blocked(events: list[str]) {
    try {
        await asyncio.sleep(60.0);
    } finally {
        events.append("exit");
    }
}

async def fail(ui: UiLoop, events: list[str]) {
    try {
        poll_async(ui);
    } except RuntimeError as err {
        events.append(str(err));
    }
    try {
        close_async(ui);
    } except RuntimeError as err {
        events.append(str(err));
    }
    raise RuntimeError("job error");
}

async def second_failure {
    raise RuntimeError("second failure");
}

def guards {
    host = Host([], []);
    ui = host.create();
    foreign = Host([], []).create();
    events: list[str] = [];
    try {
        job = spawn_async(ui, lambda -> Coroutine[any, any, None] { return blocked(events); });
        expect(poll_async(ui) and not cancel_async(foreign, job), "foreign cancellation");
        expect(cancel_async(ui, job) and host.deadlines[-1] == 0, "cancel wake");
        expect(not poll_async(ui) and job.cancelled() and events == ["exit"], "cancellation");
        spawn_async(ui, lambda -> Coroutine[any, any, None] { return fail(ui, events); });
        spawn_async(ui, second_failure);
        try {
            poll_async(ui);
        } except RuntimeError as err {
            events.append(str(err));
        }
        try {
            poll_async(ui, 10);
        } except RuntimeError as err {
            events.append(str(err));
        }
    } finally {
        close_async(ui, True);
        close_async(foreign);
    }
    close_async(ui);
    try {
        poll_async(ui);
    } except RuntimeError as err {
        events.append(str(err));
    }
    expect(
        events == [
            "exit",
            "recursive UI loop poll",
            "UI loop busy",
            "job error",
            "unknown UI generation",
            "UI loop unavailable",
        ],
        "error handling",
    );
    expect(len(host.watched) == 1, "detached retirement");
    print("automatic cancellation and error guards passed");
}

with entry {
    timers();
    sockets();
    wakeups();
    guards();
}
