"""Exercise bounded scheduled IO with real TCP and a manual UI host."""

import os;
import socket;
import time;
import from native_scheduler {
    UiScheduler,
    SelectorInterest,
    ui_scheduler,
    start_job,
    cancel_job,
    poll_scheduler,
    close_scheduler,
}
import from native_sockets { recv_socket, send_socket }

def expect(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

obj Host {
    has snapshots: list[list[SelectorInterest]],
        deadlines: list[int];

    def create -> UiScheduler {
        replace = lambda (generation: int, items: list[SelectorInterest]) -> bool {
            expect(generation == len(self.snapshots) + 1, "bad registration");
            self.snapshots.append(items);
            return True;
        };
        request = lambda (us: int) -> bool {
            self.deadlines.append(us);
            return True;
        };
        return ui_scheduler(replace, request);
    }
}

async def echo(s: UiScheduler, client: socket.socket, events: list[str]) {
    reply = b"";
    while len(reply) < 2 {
        chunk = await recv_socket(s, client, 1, 2.0);
        expect(len(chunk) > 0, "early EOF");
        reply += chunk;
    }
    expect(reply == b"ok", "read failed");
    await send_socket(s, client, b"x" * 65537, 2.0);
    events.append("sent");
    expect(await recv_socket(s, client, 8, 2.0) == b"", "missing EOF");
    events.append("eof");
}

async def idle(s: UiScheduler, client: socket.socket, events: list[str]) {
    try {
        await recv_socket(s, client, 1, 0.05);
    } except TimeoutError {
        events.append("timeout");
    } finally {
        events.append("exit");
    }
}

async def raced(s: UiScheduler, client: socket.socket, events: list[str]) {
    try {
        expect(await recv_socket(s, client, 1, 2.0) == b"b", "stale byte");
        events.append("recovered");
    } except ValueError as err {
        expect(str(err) == "socket must be open and nonblocking", "wrong guard");
        events.append("rejected");
    }
}

async def guards(s: UiScheduler, client: socket.socket, events: list[str]) {
    udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM);
    try {
        udp.setblocking(False);
        try {
            await send_socket(s, udp, b"x", 1.0);
        } except ValueError as err {
            expect(str(err) == "socket must be a stream", "wrong protocol rejection");
            events.append("datagram");
        }
    } finally {
        udp.close();
    }
    client.setblocking(True);
    try {
        await recv_socket(s, client, 1, 0.1);
    } except ValueError {
        events.append("blocking");
    }
    client.setblocking(False);
    try {
        await recv_socket(s, client, 65537, 0.1);
    } except ValueError {
        events.append("size");
    }
    try {
        await send_socket(s, client, b"z", 0.0);
    } except ValueError {
        events.append("timeout");
    }
    client.close();
    try {
        await recv_socket(s, client, 1, 0.1);
    } except ValueError {
        events.append("closed");
    }
}

def exercise(mode: str, client: socket.socket, peer: socket.socket) {
    host = Host([], []);
    s = host.create();
    events: list[str] = [];
    client.setblocking(False);
    try {
        if mode == "transfer" {
            start_job(s, lambda -> Coroutine[any, any, None] { return echo(s, client, events); });
            expect(poll_scheduler(s) and host.snapshots[-1][0].read, "reader");
            peer.sendall(b"ok");
            for i in range(10) {
                if len(events) > 0 {
                    break;
                }
                poll_scheduler(s, len(host.snapshots));
            }
            expect(events == ["sent"], "write");
            peer.settimeout(1.0);
            data = b"";
            while len(data) < 65537 {
                more = peer.recv(65537);
                expect(len(more) > 0, "short write");
                data += more;
            }
            expect(data == b"x" * 65537, "data mismatch");
            peer.close();
            for i in range(8) {
                if not poll_scheduler(s, len(host.snapshots)) {
                    break;
                }
            }
            expect(events == ["sent", "eof"] and not poll_scheduler(s), "EOF");
        } elif mode in ["stolen readiness", "blocking mutation"] {
            start_job(s, lambda -> Coroutine[any, any, None] { return raced(s, client, events); });
            expect(poll_scheduler(s), "initial watch");
            peer.sendall(b"a");
            expect(poll_scheduler(s, 1) and len(host.snapshots[-1]) == 0, "readiness");
            expect(client.recv(1) == b"a", "steal byte");
            if mode == "stolen readiness" {
                expect(
                    poll_scheduler(s) and len(host.snapshots) == 3 and host.snapshots[-1][0].read,
                    "did not rearm",
                );
                peer.sendall(b"b");
                expect(
                    poll_scheduler(s, 3) and poll_scheduler(s) and events == ["recovered"],
                    "race recovery",
                );
            } else {
                os.set_blocking(client.fileno(), True);
                expect(poll_scheduler(s) and events == ["rejected"], "missed fd mutation");
            }
            expect(not poll_scheduler(s), "lingering timer");
        } elif mode == "socket guards" {
            start_job(s, lambda -> Coroutine[any, any, None] { return guards(s, client, events); });
            expect(not poll_scheduler(s) and len(host.snapshots) == 0, "leaked registration");
            expect(
                events == ["datagram", "blocking", "size", "timeout", "closed"],
                "invalid socket accepted",
            );
        } else {
            job = start_job(
                s, lambda -> Coroutine[any, any, None] { return idle(s, client, events); }
            );
            expect(poll_scheduler(s) and host.deadlines == [0], "start timer");
            expect(poll_scheduler(s) and 0 < host.deadlines[-1] <= 50001, "deadline");
            if mode in ["timeout", "cancel on timeout"] {
                time.sleep(host.deadlines[-1] / 1000000.0 + 0.003);
                expect(poll_scheduler(s) and host.deadlines[-1] == 0, "timeout wake");
                if mode == "timeout" {
                    expect(
                        not poll_scheduler(s) and events == ["timeout", "exit"], "timeout failed"
                    );
                } else {
                    expect(cancel_job(s, job), "cancel on expiry rejected");
                    expect(
                        not poll_scheduler(s) and events == ["exit"] and job.cancelled(),
                        "timeout hid cancellation",
                    );
                }
            } else {
                peer.sendall(b"c");
                expect(cancel_job(s, job), "cancel rejected");
                poll_scheduler(s, 1);
                expect(
                    not poll_scheduler(s) and events == ["exit"] and job.cancelled(),
                    "cancel failed",
                );
                expect(client.recv(1) == b"c", "cancelled read");
            }
        }
        expect(len(host.snapshots) == 0 or len(host.snapshots[-1]) == 0, "stale interest");
    } finally {
        close_scheduler(s);
    }
    print(mode + " passed");
}

with entry {
    listener = socket.socket();
    try {
        listener.bind(("127.0.0.1", 0));
        listener.listen(1);
        for mode in [
            "transfer",
            "timeout",
            "cancellation",
            "socket guards",
            "stolen readiness",
            "blocking mutation",
            "cancel on timeout",
        ] {
            peer = socket.socket();
            try {
                peer.connect(listener.getsockname());
                (client, addr) = listener.accept();
                try {
                    exercise(mode, client, peer);
                } finally {
                    client.close();
                }
            } finally {
                peer.close();
            }
        }
    } finally {
        listener.close();
    }
}
