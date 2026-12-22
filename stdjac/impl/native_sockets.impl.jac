impl socket_fd(stream: socket.socket) -> int {
    fd = stream.fileno();
    if fd < 0 or stream.gettimeout() != 0.0 or os.get_blocking(fd) {
        raise ValueError("socket must be open and nonblocking");
    }
    if stream.getsockopt(socket.SOL_SOCKET, socket.SO_TYPE) != socket.SOCK_STREAM {
        raise ValueError("socket must be a stream");
    }
    return fd;
}

impl deadline_wake(s: UiScheduler, until: float) {
    await delay_job(s, max(0.0, until - asyncio.get_running_loop().time()));
    notify_scheduler(s);
}

impl transfer(
    s: UiScheduler, stream: socket.socket, limit: int, data: bytes, timeout: float
) -> bytes {
    fd = socket_fd(stream);
    if not math.isfinite(timeout) or timeout <= 0.0 or timeout > 9223372036854.0 {
        raise ValueError("invalid socket timeout");
    }
    loop = asyncio.get_running_loop();
    until = loop.time() + timeout;
    timer = start_job(
        s, lambda -> Coroutine[any, any, None] { return deadline_wake(s, until); }
    );
    writing = limit == 0;
    offset = 0;
    try {
        async with asyncio.timeout_at(until) {
            while not writing or offset < len(data) {
                await wait_descriptor(s, fd, writing);
                if loop.time() >= until {
                    raise TimeoutError("socket deadline elapsed");
                }
                if socket_fd(stream) != fd {
                    raise RuntimeError("socket changed");
                }
                try {
                    if not writing {
                        return stream.recv(limit);
                    }
                    sent = stream.send(data[offset:offset + 65536]);
                    if sent == 0 {
                        raise ConnectionError("socket write stalled");
                    }
                    offset += sent;
                } except BlockingIOError {
                    continue;
                }
            }
        }
        return b"";
    } finally {
        if scheduler_active(s) {
            cancel_job(s, timer);
        }
    }
}

impl recv_socket(
    s: UiScheduler, stream: socket.socket, limit: int, timeout: float
) -> bytes {
    if limit <= 0 or limit > 65536 {
        raise ValueError("invalid receive size");
    }
    return await transfer(s, stream, limit, b"", timeout);
}

impl send_socket(s: UiScheduler, stream: socket.socket, data: bytes, timeout: float) {
    await transfer(s, stream, 0, data, timeout);
}
