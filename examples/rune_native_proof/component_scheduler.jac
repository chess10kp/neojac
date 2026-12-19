"""Drive independent task snapshots using real Linux descriptors and a test host."""

import asyncio;
import os;
import socket;
import time;
import from native_scheduler {
    UiScheduler,
    SelectorInterest,
    ui_scheduler,
    wait_descriptor,
    delay_job,
    start_job,
    cancel_job,
    poll_scheduler,
    close_scheduler,
}

def expect(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

obj TestHost {
    has snapshots: list[list[SelectorInterest]],
        deadlines: list[int];

    def create -> UiScheduler {
        replace = lambda (generation: int, interests: list[SelectorInterest]) -> bool {
            expect(generation == len(self.snapshots) + 1, "generation");
            self.snapshots.append(interests);
            return True;
        };
        request = lambda (delay: int) -> bool {
            self.deadlines.append(delay);
            return True;
        };
        return ui_scheduler(replace, request);
    }
}

async def timer(s: UiScheduler, events: list[str], delay: float, name: str) {
    try {
        before = time.monotonic();
        await delay_job(s, delay);
        expect(time.monotonic() - before >= delay - 0.001, "early timer");
        events.append(name);
    } finally {
        events.append("exit " + name);
    }
}

async def receive(s: UiScheduler, fd: int, events: list[str], name: str) {
    try {
        await wait_descriptor(s, fd);
        expect(os.read(fd, 1) == b"R", "lost data");
        events.append(name);
    } finally {
        events.append("exit " + name);
    }
}

async def writable(s: UiScheduler, fd: int, events: list[str]) {
    await wait_descriptor(s, fd, True);
    events.append("write");
}

def check_timers {
    host = TestHost([], []);
    s = host.create();
    events: list[str] = [];
    slow = start_job(
        s, lambda -> Coroutine[any, any, None] { return timer(s, events, 60.0, "slow"); }
    );
    short = start_job(
        s, lambda -> Coroutine[any, any, None] { return timer(s, events, 0.035, "short"); }
    );
    try {
        expect(poll_scheduler(s) and len(host.snapshots) == 0, "timer started");
        expect(0 <= host.deadlines[-1] <= 35001, "earliest deadline");
        time.sleep(host.deadlines[-1] / 1000000.0 + 0.001);
        expect(poll_scheduler(s) and short.done() and not slow.done(), "timer order");
        expect(host.deadlines[-1] > 10000000, "remaining deadline");
        expect(not cancel_job(s, short) and cancel_job(s, slow), "timer cancellation");
        expect(host.deadlines[-1] == 0 and not poll_scheduler(s), "immediate wake");
        expect(events == ["short", "exit short", "exit slow"], "timer lifecycle");
    } finally {
        close_scheduler(s);
    }
    close_scheduler(s);
    print("independent timers passed");
}

def check_readers {
    host = TestHost([], []);
    s = host.create();
    events: list[str] = [];
    (left, send_left) = os.pipe();
    (right, send_right) = os.pipe();
    try {
        start_job(s, lambda -> Coroutine[any, any, None] { return receive(s, left, events, "a"); });
        start_job(
            s, lambda -> Coroutine[any, any, None] { return receive(s, right, events, "b"); }
        );
        expect(poll_scheduler(s) and len(host.snapshots[0]) == 2, "two readers");
        expect(len(host.deadlines) == 0, "idle polling");
        expect(os.write(send_right, b"R") == 1, "send right");
        expect(poll_scheduler(s, 1), "reader readiness");
        expect(len(host.snapshots[1]) == 1 and host.snapshots[1][0].fd == left, "remaining reader");
        expect(host.deadlines == [0], "resume reader");
        expect(os.write(send_left, b"R") == 1, "send left");
        expect(poll_scheduler(s, 1) and len(host.snapshots) == 2, "stale notification");
        expect(events == ["b", "exit b"], "unrelated reader");
        expect(poll_scheduler(s, 2) and len(host.snapshots[2]) == 0, "retire all");
        expect(not poll_scheduler(s), "completion");
        expect(events == ["b", "exit b", "a", "exit a"], "two results");
    } finally {
        close_scheduler(s);
        for fd in [left, send_left, right, send_right] {
            os.close(fd);
        }
    }
    print("reader replacement passed");
}

def check_duplex {
    listener = socket.socket();
    peer = socket.socket();
    try {
        listener.bind(("127.0.0.1", 0));
        listener.listen(1);
        peer.connect(listener.getsockname());
        (client, address) = listener.accept();
        client.setblocking(False);
        fd = client.fileno();
        host = TestHost([], []);
        s = host.create();
        events: list[str] = [];
        try {
            start_job(
                s, lambda -> Coroutine[any, any, None] { return receive(s, fd, events, "a"); }
            );
            start_job(s, lambda -> Coroutine[any, any, None] { return writable(s, fd, events); });
            expect(poll_scheduler(s) and len(host.snapshots[0]) == 1, "merged descriptor");
            item = host.snapshots[0][0];
            expect(item.read and item.write, "duplex");
            expect(poll_scheduler(s, 1) and poll_scheduler(s), "writable");
            expect(events == ["write"] and not host.snapshots[1][0].write, "only reader");
        } finally {
            close_scheduler(s);
            client.close();
        }
        expect(events == ["write", "exit a"] and len(host.snapshots[-1]) == 0, "reader shutdown");
    } finally {
        listener.close();
        peer.close();
    }
    print("duplex and shutdown passed");
}

def check_races {
    (reader, writer) = os.pipe();
    events: list[str] = [];
    try {
        host = TestHost([], []);
        s = host.create();
        other = TestHost([], []).create();
        try {
            job = start_job(
                s, lambda -> Coroutine[any, any, None] { return receive(s, reader, events, "old"); }
            );
            expect(poll_scheduler(s) and not cancel_job(other, job), "job ownership");
            expect(os.write(writer, b"R") == 1, "write before cancellation");
            expect(cancel_job(s, job) and not poll_scheduler(s, 1), "cancel during readiness");
            expect(events == ["exit old"] and os.read(reader, 1) == b"R", "cancelled read");
            expect(len(host.snapshots) == 2 and len(host.snapshots[1]) == 0, "reader retirement");
        } finally {
            close_scheduler(s);
            close_scheduler(other);
        }
        host = TestHost([], []);
        s = host.create();
        rejected = False;
        try {
            for i in [0, 1] {
                start_job(
                    s,
                    lambda -> Coroutine[any, any, None] {
                        return receive(s, reader, events, "duplicate");
                    },
                );
            }
            poll_scheduler(s);
        } except RuntimeError as err {
            rejected = str(err) == "duplicate scheduler interest";
        } finally {
            close_scheduler(s);
        }
        expect(rejected and len(host.snapshots[-1]) == 0, "duplicate reader");
        expect(events == ["exit old", "exit duplicate", "exit duplicate"], "joined jobs");
    } finally {
        os.close(reader);
        os.close(writer);
    }
    print("job isolation and cancellation passed");
}

async def guard_checks(s: UiScheduler, events: list[str]) {
    try {
        poll_scheduler(s);
    } except RuntimeError as err {
        events.append(str(err));
    }
    try {
        close_scheduler(s);
    } except RuntimeError as err {
        events.append(str(err));
    }
    await delay_job(s, -1.0);
}

def check_errors {
    host = TestHost([], []);
    s = host.create();
    events: list[str] = [];
    start_job(s, lambda -> Coroutine[any, any, None] { return guard_checks(s, events); });
    try {
        poll_scheduler(s);
    } except RuntimeError as err {
        events.append(str(err));
    } finally {
        close_scheduler(s);
    }
    try {
        poll_scheduler(s);
    } except RuntimeError as err {
        events.append(str(err));
    }
    expect(
        events == [
            "recursive scheduler poll",
            "scheduler busy",
            "invalid scheduler delay",
            "scheduler unavailable",
        ],
        "error propagation",
    );
    print("scheduler failure guards passed");
}

with entry {
    check_timers();
    check_readers();
    check_duplex();
    check_races();
    check_errors();
}
