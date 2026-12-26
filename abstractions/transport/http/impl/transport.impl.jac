impl parse_request(buf: bytes) -> Request | None {
    if b"\r\n\r\n" not in buf {
        if len(buf) > MAX_HEAD {
            raise Refused(status=431, detail="the request's head is too large");
        }
        return None;
    }
    at = buf.index(b"\r\n\r\n");
    if at > MAX_HEAD {
        raise Refused(status=431, detail="the request's head is too large");
    }
    head = buf[0:at].decode("latin-1").split("\r\n");
    first = head[0].split(" ");
    if len(first) != 3
        or not first[1].startswith("/")
        or not first[2].startswith("HTTP/1.")
    {
        raise Refused(status=400, detail="a malformed request line");
    }
    headers: dict[str, str] = {};
    for line in head[1:len(head)] {
        (k, colon, v) = line.partition(":");
        if colon == "" or k.strip() == "" {
            raise Refused(status=400, detail="a malformed header");
        }
        headers[k.strip().lower()] = v.strip();
    }
    if "transfer-encoding" in headers {
        if headers["transfer-encoding"].lower() == "chunked" {
            raise Refused(
                status=411, detail="a body is read by its Content-Length, not in chunks"
            );
        }
        raise Refused(status=501, detail="a body is read by its Content-Length alone");
    }
    length = headers.get("content-length", "0");
    if re.fullmatch("[0-9]{1,18}", length) is None {
        raise Refused(status=400, detail="a malformed Content-Length");
    }
    need = int(length);
    if need > MAX_BODY {
        raise Refused(status=413, detail="the request's body is too large");
    }
    body = buf[at + 4:len(buf)];
    if len(body) < need {
        return None;
    }
    (path, _, query) = first[1].partition("?");
    return Request(
        method=first[0], path=path, query=query, headers=headers, body=body[0:need]
    );
}

impl reads_interim(buf: bytes) -> bool {
    return not buf[0:buf.index(b"\r\n")].endswith(b" HTTP/1.0");
}

impl write_response(
    conn: any,
    r: Response,
    reason: str,
    head_only: bool = False,
    headers: dict[str, str] | None = None,
) {
    pieces = r.pieces;
    length = r.length if r.length >= 0 else len(r.body);
    lines: list[str] = ["HTTP/1.1 " + str(r.status) + " " + reason];
    if r.status not in [204, 304] {
        lines = lines + ["Content-Type: " + r.ctype, "Content-Length: " + str(length)];
    }
    lines.append("Connection: close");
    sent = headers if headers is not None else r.headers;
    for (k, v) in sent.items() {
        lines.append(k + ": " + v);
    }
    head = ("\r\n".join(lines) + "\r\n\r\n").encode("latin-1");
    if head_only {
        conn.sendall(head);
    } elif pieces is None {
        conn.sendall(head + r.body);
    } else {
        conn.sendall(head);
        try {
            for piece in pieces {
                conn.sendall(piece);
            }
        } finally {
            pieces.close();
        }
    }
}

impl respond(handle: Callable[[Request], Response], req: Request) -> Response {
    try {
        return handle(req);
    } except Exception as e {
        print("request " + req.path + " failed: " + str(e));
        return json_fail(500, "failed", "the server failed to answer");
    }
}

impl client_of(headers: dict[str, str], peer: str, named: str) -> str {
    if named == "" or named not in headers {
        return peer;
    }
    try {
        return str(ipaddress.ip_address(headers[named].strip()));
    } except ValueError {
        return peer;
    }
}

impl origins_of(listed: str) -> list[str] {
    return listed.replace(",", " ").split();
}

impl allowed_origin(req: Request, origins: list[str]) -> str {
    origin = req.headers.get("origin", "");
    if origin == "" or len(origins) == 0 {
        return "";
    }
    return origin if "*" in origins or origin in origins else "";
}

impl crossed(
    headers: dict[str, str], req: Request, origins: list[str]
) -> dict[str, str] {
    if len(origins) == 0 {
        return headers;
    }
    out: dict[str, str] = {k: v for (k, v) in headers.items()};
    varies = [k for k in out.keys() if k.lower() == "vary"];
    if len(varies) == 0 {
        out["Vary"] = "Origin";
    } elif "origin" not in [v.strip().lower() for v in out[varies[0]].split(",")] {
        out[varies[0]] = out[varies[0]] + ", Origin";
    }
    origin = allowed_origin(req, origins);
    if origin != "" {
        out["Access-Control-Allow-Origin"] = origin;
    }
    return out;
}

impl preflight(req: Request, origins: list[str]) -> Response | None {
    if req.method != "OPTIONS" or "access-control-request-method" not in req.headers {
        return None;
    }
    origin = allowed_origin(req, origins);
    if origin == "" {
        return None;
    }
    named: list[str] = list(SENT_HEADERS);
    for asked in req.headers.get("access-control-request-headers", "").split(",") {
        name = asked.strip();
        if re.fullmatch(r"[!#$%&'*+.^_`|~0-9A-Za-z-]+", name) is not None
            and name.lower() not in [n.lower() for n in named]
        {
            named.append(name);
        }
    }
    return Response(
        status=204,
        ctype="text/plain",
        headers={
            "Access-Control-Allow-Origin": origin,
            "Access-Control-Allow-Methods": METHODS,
            "Access-Control-Allow-Headers": ", ".join(named),
            "Access-Control-Max-Age": str(PREFLIGHT_SECONDS),
            "Vary": "Origin",
        },
    );
}

impl note_phase(progress: Progress, phase: int) {
    if not progress.empty() {
        progress.get();
    }
    progress.put((phase, time.monotonic()));
}

impl answer_on(
    descriptor: int,
    request: bytes,
    client: str,
    origins: list[str],
    handle: imm Callable[[Request], Response],
    reasons: imm dict[int, str],
    turn: threading.Lock,
    progress: Progress,
) {
    conn = socket.socket(fileno=descriptor);
    try {
        conn.settimeout(10.0);
        req = parse_request(request);
        if req is None {
            return;
        }
        req.client = client;
        if reads_interim(request) {
            with turn {
                note_phase(progress, CONTINUE);
            }
        }
        asked = preflight(req, origins);
        r = asked if asked is not None else respond(handle, req);
        with turn {
            note_phase(progress, NO_PING);
        }
        events = r.events;
        headers = crossed(r.headers, req, origins);
        reason = reasons.get(r.status, "");
        if events is None {
            write_response(conn, r, reason, req.method == "HEAD", headers);
        } else {
            try {
                lines = [
                    "HTTP/1.1 " + str(r.status) + " " + reason,
                    "Content-Type: text/event-stream",
                    "Cache-Control: no-cache",
                    "X-Accel-Buffering: no",
                    "Connection: close",
                ];
                for (k, v) in headers.items() {
                    lines.append(k + ": " + v);
                }
                conn.sendall(("\r\n".join(lines) + "\r\n\r\n").encode("latin-1"));
                with turn {
                    note_phase(progress, EVENT);
                }
                for event in events {
                    with turn {
                        conn.sendall(event);
                        note_phase(progress, EVENT);
                    }
                }
            } finally {
                with turn {
                    note_phase(progress, NO_PING);
                }
                events.close();
            }
        }
    } except OSError as gone {
        print("request: its client went: " + str(gone));
    } except Exception as e {
        print("request failed: " + str(e));
    } finally {
        with turn {
            note_phase(progress, NO_PING);
            try {
                conn.shutdown(socket.SHUT_WR);
            } except OSError {}
            conn.close();
        }
    }
}

impl keep_alive(sending: dict[int, Sending], now: float) {
    for fd in list(sending.keys()) {
        s = sending[fd];
        if s.result.done() {
            del sending[fd];
            s.conn.close();
            try {
                s.result.result();
            } except Exception as e {
                print("request worker failed: " + str(e));
            }
            continue;
        }
        if not s.turn.acquire(False) {
            continue;
        }
        try {
            if not s.progress.empty() {
                (s.phase, s.last) = s.progress.get();
            }
            if s.phase == NO_PING or now - s.last < KEEPALIVE_SECONDS {
                continue;
            }
            with selectors.DefaultSelector() as writable {
                writable.register(fd, selectors.EVENT_WRITE);
                ready = writable.select(0.0);
            }
            if len(ready) > 0 {
                s.conn.sendall(
                    b"HTTP/1.1 100 Continue\r\n\r\n"
                        if s.phase == CONTINUE
                        else b": still here\n\n",
                );
                s.last = now;
            }
        } except OSError {
            s.phase = NO_PING;
        } finally {
            s.turn.release();
        }
    }
}

impl events_of(r: any) -> Iterator[bytes] {
    with r {
        event = b"";
        forever {
            line: bytes = r.readline();
            if len(line) == 0 {
                return;
            }
            event = event + line;
            if line == b"\n" or line == b"\r\n" {
                yield event;
                event = b"";
            }
        }
    }
}

impl finish(
    sending: dict[int, Sending],
    work: list[Callable[[], None]],
    turn: threading.Lock,
    woken: any,
    waiting: selectors.BaseSelector,
) {
    deadline = time.monotonic() + FINISH_SECONDS;
    while len(sending) > 0 and time.monotonic() < deadline {
        keep_alive(sending, time.monotonic());
        run_work(work, turn);
        if len(sending) == 0 {
            return;
        }
        ready = waiting.select(0.05);
        if len(ready) > 0 {
            woken.recv(4096);
        }
    }
}

impl run_work(work: list[Callable[[], None]], turn: threading.Lock) {
    with turn {
        batch = work.copy();
        work.clear();
    }
    for one in batch {
        try {
            one();
        } except Exception as e {
            print("work on the loop failed: " + str(e));
        }
    }
}

impl HttpTransport.postinit {
    self.work = [];
    self.wake = [];
    self.turn = threading.Lock();
    self.ending = threading.Event();
}

impl HttpTransport.open(host: dyn Host) {}

impl HttpTransport.send(address: str, r: Request, seconds: float) -> Response {
    req = urllib.request.Request(
        address.rstrip("/") + r.path + ("?" + r.query if r.query != "" else ""),
        data=(r.body if r.method != "GET" else None),
        headers=r.headers,
        method=r.method,
    );
    got: any = None;
    try {
        got = urllib.request.urlopen(req, timeout=seconds);
    } except HTTPError as e {
        return Response(status=e.code, body=e.read());
    }
    status: int = got.status;
    ctype: str = got.headers.get("content-type", "");
    if ctype.startswith("text/event-stream") {
        return Response(status=status, ctype=ctype, events=events_of(got));
    }
    said: dict[str, str] = {};
    for (k, v) in got.headers.items() {
        said[str(k).lower()] = str(v);
    }
    with got {
        body: bytes = got.read();
        return Response(status=status, ctype=ctype, body=body, headers=said);
    }
}

impl HttpTransport.serving -> bool {
    with self.turn {
        return len(self.wake) == 2;
    }
}

impl HttpTransport.serves_paths -> bool {
    return True;
}

impl HttpTransport.notify_loop {
    if len(self.wake) == 2 {
        try {
            self.wake[1].send(b"!");
        } except BlockingIOError {}
    }
}

impl HttpTransport.on_loop(work: Callable[[], None]) {
    with self.turn {
        self.work.append(work);
        if len(self.work) == 1 {
            self.notify_loop();
        }
    }
}

impl HttpTransport.stop {
    with self.turn {
        self.ending.set();
        self.notify_loop();
    }
}

impl HttpTransport.claim(address: str) -> Claim {
    (host, colon, port_text) = address.rpartition(":");
    if colon == "" or not port_text.isascii() or not port_text.isdigit() {
        raise CannotListen(reason="an address is a host and a port, as 127.0.0.1:8000");
    }
    port = int(port_text);
    if port > 65535 {
        raise CannotListen(reason="a port is a number from 0 to 65535");
    }
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM);
    try {
        if os.name == "posix" {
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1);
        }
        s.bind((host, port));
        s.listen(128);
    } except OSError as e {
        s.close();
        said = e.strerror;
        raise CannotListen(reason=said if said is not None else str(e));
    }
    return Bound(sock=s);
}

impl HttpTransport.listen(
    claim: Claim,
    handle: imm Callable[[Request], Response],
    ticks: list[Tick],
    listening: Callable[[str], None],
) {
    s: any = (claim as Bound).sock;
    accepting: int = s.fileno();
    at = s.getsockname();
    ends = socket.socketpair();
    ends[1].setblocking(False);
    waker: any = ends[0];
    woken: int = waker.fileno();
    with self.turn {
        self.wake.append(waker);
        self.wake.append(ends[1]);
    }
    sending: dict[int, Sending] = {};
    workers = cf.ThreadPoolExecutor(max_workers=MAX_CALLS);
    client_header = self.client_header.strip().lower();
    allowed = self.origins;
    reasons: imm dict[int, str] = {
        int(k): str(v)
        for (k, v) in http.client.responses.items()
    };
    def answer(
        descriptor: int,
        request: bytes,
        client: str,
        turn: threading.Lock,
        progress: Progress,
    ) {
        answer_on(
            descriptor,
            request,
            client,
            origins_of(allowed),
            handle,
            reasons,
            turn,
            progress,
        );
    }
    now = time.monotonic();
    for t in ticks {
        t.next_at = now;
    }
    socks: dict[int, any] = {};
    bufs: dict[int, bytes] = {};
    born: dict[int, float] = {};
    clients: dict[int, str] = {};
    closing: dict[int, float] = {};
    waiting = selectors.DefaultSelector();
    def drop(fd: int, taken: bool = False) {
        waiting.unregister(fd);
        if not taken {
            socks[fd].close();
        }
        del socks[fd];
        del bufs[fd];
        del born[fd];
        del clients[fd];
        if fd in closing {
            del closing[fd];
        }
    }

    try {
        waiting.register(accepting, selectors.EVENT_READ);
        waiting.register(woken, selectors.EVENT_READ);
        listening("http://" + str(at[0]) + ":" + str(at[1]) + "/");
        while not self.ending.is_set() {
            now = time.monotonic();
            next_at = now + 0.5;
            for t in ticks {
                if t.next_at <= now {
                    t.next_at = now + t.every;
                    try {
                        t.run();
                    } except Exception as e {
                        print(t.name + " failed: " + str(e));
                    }
                }
                next_at = min(next_at, t.next_at);
            }
            keep_alive(sending, now);
            run_work(self.work, self.turn);
            left = max(0.0, next_at - time.monotonic());
            for (key, _) in waiting.select(left) {
                fd = key.fd;
                if fd == woken {
                    waker.recv(4096);
                    continue;
                }
                if fd == accepting {
                    if len(socks) >= MAX_CONNECTIONS {
                        drop(
                            min(
                                born.keys(),
                                key=lambda (k: int) -> float { return born[k]; },
                            ),
                        );
                    }
                    try {
                        (conn, peer) = s.accept();
                        conn.settimeout(10.0);
                    } except OSError as e {
                        print("accept failed: " + str(e));
                        if len(socks) > 0 {
                            drop(
                                min(
                                    born.keys(),
                                    key=lambda (k: int) -> float { return born[k]; },
                                ),
                            );
                        }
                        continue;
                    }
                    waiting.register(conn.fileno(), selectors.EVENT_READ);
                    socks[conn.fileno()] = conn;
                    bufs[conn.fileno()] = b"";
                    born[conn.fileno()] = time.monotonic();
                    clients[conn.fileno()] = str(peer[0]);
                    continue;
                }
                if fd not in socks {
                    continue;
                }
                c = socks[fd];
                done = False;
                if fd in closing {
                    try {
                        done = len(c.recv(65536)) == 0;
                    } except OSError as e {
                        done = True;
                    }
                    if done {
                        drop(fd);
                    }
                    continue;
                }
                try {
                    chunk = c.recv(65536);
                    if len(chunk) == 0 {
                        done = True;
                    } else {
                        bufs[fd] = bufs[fd] + chunk;
                        parsed = parse_request(bufs[fd]);
                        if parsed is not None {
                            if len(sending) >= MAX_CONNECTIONS {
                                raise Refused(status=503, detail="the server is busy");
                            }
                            client = client_of(
                                parsed.headers, clients[fd], client_header
                            );
                            turn = threading.Lock();
                            progress: Progress = queue.SimpleQueue();
                            writer: int = c.dup().detach();
                            try {
                                result = workers.submit(
                                    answer, writer, bufs[fd], client, turn, progress
                                );
                            } except Exception {
                                socket.close(writer);
                                raise;
                            }
                            sending[fd] = Sending(
                                conn=c, turn=turn, progress=progress, result=result
                            );
                            drop(fd, taken=True);
                        }
                    }
                } except Refused as no {
                    try {
                        write_response(
                            c,
                            Response(
                                status=no.status,
                                ctype="text/plain",
                                body=no.detail.encode("utf-8"),
                            ),
                            reasons.get(no.status, ""),
                        );
                        c.shutdown(socket.SHUT_WR);
                        closing[fd] = time.monotonic() + LINGER_SECONDS;
                    } except OSError as gone {
                        print("request refused, its client gone: " + str(gone));
                        done = True;
                    }
                } except Exception as e {
                    print("request failed: " + str(e));
                    done = True;
                }
                if done {
                    drop(fd);
                }
            }
            now = time.monotonic();
            for fd in list(socks.keys()) {
                if now - born[fd] > REQUEST_SECONDS
                    or (fd in closing and now > closing[fd])
                {
                    drop(fd);
                }
            }
        }
        waiting.unregister(accepting);
        s.close();
        for fd in list(socks.keys()) {
            drop(fd);
        }
        finish(sending, self.work, self.turn, waker, waiting);
    } finally {
        s.close();
        for fd in list(socks.keys()) {
            drop(fd);
        }
        waiting.close();
        for pending in sending.values() {
            try {
                pending.conn.shutdown(socket.SHUT_RDWR);
            } except OSError {}
            pending.conn.close();
        }
        workers.shutdown(False);
        with self.turn {
            self.wake.clear();
            self.ending.clear();
        }
        waker.close();
        ends[1].close();
    }
}
