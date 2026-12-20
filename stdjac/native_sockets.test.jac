import asyncio;
import socket;
import time;
import from native_scheduler {
    ui_scheduler,
    poll_scheduler,
    close_scheduler,
    start_job,
    SelectorInterest,
}

glob log: list[str] = [],
     generations: list[int] = [];

def _sched -> UiScheduler;
def _pair -> tuple[socket.socket, socket.socket];
def _drive(s: UiScheduler, limit: int);
def _fails(attempt: Callable[[], None]) -> bool;
async def _read(s: UiScheduler, stream: socket.socket, timeout: float);
async def _write(s: UiScheduler, stream: socket.socket, data: bytes);

impl _sched -> UiScheduler {
    return ui_scheduler(
        lambda (g: int, interests: list[SelectorInterest]) -> bool {
            generations.append(g);
            return True;
        },
        lambda (delay: int) -> bool { return True; },
    );
}

impl _pair -> tuple[socket.socket, socket.socket] {
    pair = socket.socketpair();
    a = pair[0];
    b = pair[1];
    a.setblocking(False);
    b.setblocking(False);
    return (a, b);
}

impl _drive(s: UiScheduler, limit: int) {
    for _ in range(limit) {
        poll_scheduler(s, generations[-1] if len(generations) > 0 else 0);
        time.sleep(0.005);
    }
}

impl _fails(attempt: Callable[[], None]) -> bool {
    try {
        attempt();
    } except Exception {
        return True;
    }
    return False;
}

impl _read(s: UiScheduler, stream: socket.socket, timeout: float) {
    data = await recv_socket(s, stream, 16, timeout);
    log.append("got " + data.decode());
}

impl _write(s: UiScheduler, stream: socket.socket, data: bytes) {
    await send_socket(s, stream, data, 5.0);
    log.append("sent");
}

test "a receive waits for the descriptor and returns what the peer sent" {
    s = _sched();
    pair = _pair();
    a = pair[0];
    b = pair[1];
    start_job(s, lambda -> Coroutine[any, any, None] { return _read(s, a, 5.0); });
    _drive(s, 2);
    assert log == [];
    b.send(b"hi");
    _drive(s, 10);
    assert log == ["got hi"];
    close_scheduler(s);
    a.close();
    b.close();
}

test "a send writes the bytes to the peer" {
    s = _sched();
    pair = _pair();
    a = pair[0];
    b = pair[1];
    start_job(s, lambda -> Coroutine[any, any, None] { return _write(s, a, b"data"); });
    _drive(s, 10);
    assert log == ["sent"];
    assert b.recv(16) == b"data";
    close_scheduler(s);
    a.close();
    b.close();
}

test "a receive with no data ends at its deadline" {
    s = _sched();
    pair = _pair();
    a = pair[0];
    b = pair[1];
    start_job(s, lambda -> Coroutine[any, any, None] { return _read(s, a, 0.05); });
    assert _fails(lambda { _drive(s, 60); });
    assert log == [];
    close_scheduler(s);
    a.close();
    b.close();
}

test "a receive refuses a blocking socket and accepts a nonblocking one" {
    s = _sched();
    pair = socket.socketpair();
    a = pair[0];
    b = pair[1];
    assert _fails(lambda { socket_fd(a); });
    a.setblocking(False);
    assert socket_fd(a) == a.fileno();
    close_scheduler(s);
    a.close();
    b.close();
}
