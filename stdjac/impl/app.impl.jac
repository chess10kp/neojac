impl app_route(r: Request) -> Response {
    if r.method == "HEAD" and r.path == "/__jac/app/ready" {
        return Response(status=204, headers={"Cache-Control": "no-store"});
    }
    p = plan();
    if r.path.removeprefix("/__jac/app/") != "arrangement" {
        return json_fail(404, "failed", "no such endpoint");
    }
    if r.method == "POST" {
        got: any = None;
        try {
            got = json.loads(r.body.decode("utf-8")) if len(r.body) > 0 else {};
        } except ValueError {
            got = None;
        }
        if not isinstance(got, dict) {
            return json_fail(400, "rejected", "the request is not a JSON object");
        }
        fields: dict[str, any] = got;
        try {
            keep_arrangement(str(fields.get("name", "")).strip());
        } except ValueError as e {
            return json_fail(400, "rejected", str(e));
        }
        if len(_again) > 0 {
            _relaunch.append(True);
        }
    }
    return json_ok({
        "names": p.arrangements,
        "current": p.arrangement,
        "chosen": p.chosen,
    });
}

impl shown_path(path: str) -> str {
    rel = os.path.relpath(path);
    return path if rel.startswith(os.pardir) else rel;
}

impl claim_address(window: bool, at: str) -> tuple[Claim, str] {
    p = plan();
    told = env_name(p.app, "LISTEN");
    address: str = os.environ.get(DEV_LISTEN, "");
    elsewhere = "";
    if address != "" and os.environ.get(DEV_SERVED, "") != "" {
        elsewhere = "`neojac dev` chose that address, behind its page's dev server: "
            "start it again for another.";
    } elif address != "" {
        elsewhere = f"To listen elsewhere, run `neojac dev {p.app}` with another "
            f"--listen.";
    } elif at != "" and not window {
        address = at;
    } elif not window {
        address = os.environ.get(told, "");
        if address == "" {
            address = LISTEN_AT;
        }
        elsewhere = f"To listen elsewhere, start it with {told}=<host>:<port>.";
    }
    if window {
        address = "127.0.0.1:" + (address.rpartition(":")[2] if address != "" else "0");
    }
    try {
        return (transport().claim(address), address);
    } except CannotListen as e {
        said = f"{p.app} can't listen on {address}: {e.reason}.";
        raise CannotStart(why=said if elsewhere == "" else f"{said} {elsewhere}");
    }
}

impl open_data(callers: bool) {
    wrong: list[DataError] = [];
    if callers {
        try {
            open_auth();
        } except DataError as e {
            wrong.append(e);
        }
    }
    p = plan();
    if not p.has_entry {
        store: dyn Store = bound("store");
        try {
            graph_open(store, StoreCodec(), host());
        } except DataError as e {
            if e.path == "" {
                e.path = store.kept_as();
            }
            wrong.append(e);
        }
        try {
            open_files();
        } except DataError as e {
            wrong.append(e);
        }
    }
    for done in upgrades_made() {
        sys.stderr.write(f"{p.app}: {done}\n");
    }
    if len(wrong) == 0 {
        return;
    }
    d = data_dir();
    out = f"{p.app} can't start with the data it kept in {shown_path(d)}:\n";
    names = [
        os.path.basename(e.path) if e.path.startswith(os.path.join(d, "")) else e.path
        for e in wrong
    ];
    width = max([len(name) for name in names]);
    for (name, e) in zip(names, wrong) {
        out += f"  {name}{' ' * (width - len(name))}  {e.problem}\n";
    }
    if os.environ.get(env_name(p.app, "DATA"), "") != "" {
        out += "To start empty, move that directory aside.";
    } else {
        out += f"To set that data aside and start empty, run `neojac run {p.app} "
            f"--fresh` in the project, or start the program with {FRESH}=1.";
    }
    raise CannotStart(why=out);
}

impl opened(what: str, opening: Callable[[], bool]) -> bool {
    try {
        return opening();
    } except DataError as e {
        raise CannotStart(why=f"{plan().app} can't start its {what}: {e}.");
    }
}

impl set_aside(d: str) {
    if os.environ.get(FRESH, "") in ["", "0"] {
        return;
    }
    del os.environ[FRESH];
    p = plan();
    told = env_name(p.app, "DATA");
    if os.environ.get(told, "") != "" {
        raise CannotStart(
            why=f"{p.app} keeps its data where {told} says, in {shown_path(d)}: only a "
                f"project's own data is set aside for a fresh start. Move that "
                f"directory yourself.",
        );
    }
    if not os.path.isdir(d) or len(os.listdir(d)) == 0 {
        return;
    }
    stamp = datetime.datetime.now().strftime("%Y-%m-%d-%H%M%S");
    aside = f"{d}.{stamp}";
    k = 1;
    while os.path.exists(aside) {
        k += 1;
        aside = f"{d}.{stamp}-{k}";
    }
    os.rename(d, aside);
    sys.stderr.write(
        f"{p.app}: its data is set aside in {shown_path(aside)}, and it starts with "
        f"none\n",
    );
}

impl in_process(
    path: str, body: bytes, caller: str, trusted: bool
) -> tuple[int, bytes] {
    if path.startswith("/__jac/stream/") {
        return pull_stream(path[len("/__jac/stream/"):len(path)]);
    }
    (at, _mark, query) = path.partition("?");
    reply = dispatch(
        Request(method="POST", path=at, query=query, body=body), caller, trusted
    );
    events = reply.events;
    if events is not None {
        return open_stream(events);
    }
    return (reply.status, reply.body);
}

impl space_scheduled -> list[Scheduled] {
    return scheduled();
}

impl handle(r: Request) -> Response {
    got = dispatch(r, auth_caller(r.headers), deployment_signed(r));
    driver = os.environ.get(DEV_DRIVER, "");
    return driven(got, driver) if driver != "" else got;
}

impl driven(got: Response, driver: str) -> Response {
    if not got.ctype.startswith("text/html") or got.events is not None {
        return got;
    }
    text = got.body.decode("utf-8", "replace");
    opens = text.lower().find(HEAD_OPENS);
    after = text.find(">", opens) + 1 if opens >= 0 else 0;
    tag = f"<script type=\"module\" data-neojac src=\"{html.escape(driver)}\"></script>";
    got.body = (text[:after] + tag + text[after:]).encode("utf-8");
    got.headers.pop("ETag", None);
    parts = urllib.parse.urlsplit(driver);
    home = f"{parts.scheme}://{parts.netloc}";
    for (name, value) in list(got.headers.items()) {
        if name.lower() == "content-security-policy" {
            rules = [rule.strip() for rule in value.split(";") if rule.strip() != ""];
            named = [rule.split()[0].lower() for rule in rules];
            scripts = "script-src" if "script-src" in named else "default-src";
            got.headers[name] = "; ".join([
                f"{rule} {home}" if rule.split()[0].lower() == scripts else rule
                for rule in rules
            ]);
        }
    }
    return got;
}

impl reply_of(got: tuple[int, bytes]) -> Response {
    return Response(status=got[0], body=got[1]);
}

impl stream_of(got: tuple[int, bytes, Iterator[bytes] | None]) -> Response {
    return Response(status=got[0], body=got[1], events=got[2]);
}

impl too_often(seconds: int) -> Response | None {
    if seconds <= 0 {
        return None;
    }
    failed = json_fail(
        429, "rejected", f"called too often: try again in {seconds} seconds"
    );
    failed.headers = {"Retry-After": str(seconds)};
    return failed;
}

impl files_request(r: Request, caller: str, trusted: bool) -> Response {
    p = plan();
    if r.path.rstrip("/") == "/__jac/files/held" {
        if not trusted or r.method != "POST" {
            return json_fail(404, "failed", "no such file");
        }
        return json_ok(held_files());
    }
    target = urllib.parse.unquote(asked(r.query, "for"));
    space = target.split("/")[0]
        if r.method == "POST"
        else urllib.parse.unquote(asked(r.query, "space"));
    if r.method == "POST" and carried(space) {
        return stream_of(
            carry_stream(space, r.path + "?" + r.query, r.body, caller, trusted)
        );
    }
    if space != "" and space not in p.spaces and not carried(space) {
        if r.method != "POST" {
            url = remote_url(space);
            if url == "" {
                return json_fail(404, "failed", "no such file");
            }
            return Response(
                status=307,
                ctype="text/plain",
                headers={"Location": url.rstrip("/") + r.path},
            );
        }
        if "/__jac/call/" + target in p.forwarded
            or "/__jac/spawn/" + target in p.forwarded
        {
            return forward_file(remote_url(space), r);
        }
        return json_fail(404, "failed", "no such endpoint");
    }
    return files_route(
        r,
        lambda (module: str, name: str) -> Response | None {
            no = refused(module, name, caller, trusted);
            return reply_of(no) if no is not None else None;
        },
        lambda (module: str, name: str) -> int {
            return 0 if trusted else limited_files(module, name, caller, r.client);
        },
    );
}

impl dispatch(r: Request, caller: str, trusted: bool) -> Response {
    p = plan();
    if r.path.startswith("/__jac/app/") {
        return app_route(r);
    }
    if r.path == "/__jac/files" or r.path.startswith("/__jac/files/") {
        return files_request(r, caller, trusted);
    }
    call = r.path.startswith("/__jac/call/") or r.path.startswith("/__jac/spawn/");
    space = r.path.split("/")[3] if call and r.path.count("/") > 3 else "";
    if r.method == "POST" and call and carried(space) {
        return stream_of(carry_stream(space, r.path, r.body, caller, trusted));
    }
    if p.accounts != "" and r.path.startswith("/__jac/auth") {
        return stream_of(
            forward_remote(
                remote_url(p.accounts),
                r.path,
                r.body,
                r.headers.get("authorization", ""),
                r.method,
            ),
        );
    }
    if r.method == "POST" and r.path in p.forwarded {
        return stream_of(
            forward_remote(
                remote_url(p.forwarded[r.path]),
                r.path,
                r.body,
                r.headers.get("authorization", ""),
                r.method,
            ),
        );
    }
    answered = auth_route(r) if r.path.startswith("/__jac/auth") else None;
    if answered is not None {
        return answered;
    }
    if r.method == "POST" and call and space not in p.spaces {
        return json_fail(404, "failed", "no such endpoint");
    }
    if r.method == "POST" and r.path.startswith("/__jac/") {
        named = r.path.split("/");
        if call and not trusted and len(named) == 6 {
            often = too_often(limited(named[4], named[5], caller, r.client));
            if often is not None {
                return often;
            }
        }
        return stream_of(answer_stream(r.path, r.body, caller, trusted));
    }
    found = route_of(r.method, r.path);
    if found is not None {
        (route, parts) = found;
        if not trusted {
            often = too_often(limited(route.module, route.name, caller, r.client));
            if often is not None {
                return often;
            }
        }
        return route_answer(route, parts, r, caller, trusted);
    }
    pages = sorted(p.pages, key=lambda (g: Page) -> int { return -len(g.base); });
    served = os.environ.get(DEV_SERVED, "");
    for g in pages {
        if g.space == served
            or not (
                g.base == "/"
                or r.path.startswith(g.base)
                or r.path == g.base.rstrip("/")
            )
        {
            continue;
        }
        rest = r.path
            if g.base == "/"
            else r.path[len(g.base):] if len(r.path) > len(g.base) else "/";
        asked_by = r.headers if os.environ.get(DEV_DRIVER, "") == "" else {};
        return carried_file(g.space, rest, g.headers, g.routes, asked_by);
    }
    return Response(status=404, ctype="text/plain", body=b"not found");
}

impl refuse_unserved {
    if transport().serves_paths() {
        return;
    }
    p = plan();
    wants = [f"`{r.module}.{r.name}` at {r.path}" for r in routes()] + [
        f"the page space `{g.space}` at {g.base}"
        for g in p.pages
        if not g.held
    ];
    if len(wants) == 0 {
        return;
    }
    raise CannotStart(
        why=f"{p.app} can't start with the transport it was given: it serves "
            f"{', '.join(wants)}, and that transport carries calls and serves no "
            f"paths. Bind one that serves them in jac.toml's [transport], or pick it "
            f"where the program runs with JAC_TRANSPORT.",
    );
}

impl ThreadTurns.take(work: Callable[[], None]) {
    with self.ready {
        work();
    }
}

impl ThreadTurns.rest {
    self.ready.wait();
}

impl ThreadTurns.wake {
    self.ready.notify_all();
}

impl ThreadTurns.waits -> bool {
    return threading.get_ident() != self.loop;
}

impl start {
    p = plan();
    if p.carried {
        open_data(False);
        store_in_turn(ThreadTurns());
        return;
    }
    told = os.environ.pop(SERVES_WINDOW, "");
    if opened("jobs", lambda -> bool { return ran_job(); }) {
        sys.exit(0);
    }
    if told != "" {
        _window.append(told);
    }
    if p.has_entry {
        readied();
        return;
    }
    if told == "" and p.window is not None {
        window_host().show("");
        return;
    }
    serve();
}

impl serve(at: str = "", listening: Callable[[str], None] | None = None) {
    served(at, listening);
}

impl stop_serving {
    if len(_serving) == 0 or len(_served) > 0 {
        raise RuntimeError(
            "stop_serving() ends the serving serve() began, and this program serves "
            "nothing",
        );
    }
    transport().stop();
}

impl served(at: str, listening: Callable[[str], None] | None) {
    try {
        if len(_window) > 0 {
            serve_window(_window.pop(), listening);
        } else {
            serving(False, at, listening, None, None);
        }
    } except CannotStart as e {
        sys.stderr.write(e.why + "\n");
        sys.exit(1);
    }
}

impl serving(
    window: bool,
    at: str,
    listening: Callable[[str], None] | None,
    told: Callable[[str], None] | None,
    again: Callable[[], None] | None,
) {
    p = plan();
    if p.app == "" {
        raise RuntimeError(
            "serve() serves an app's endpoints and pages, and this program is no "
            "app's: `neojac build <app>` builds an app's program",
        );
    }
    if len(_serving) > 0 {
        raise RuntimeError(f"{p.app} serves already: its program serves once");
    }
    _serving.append(True);
    refuse_unserved();
    (claim, address) = claim_address(window, at);
    work = readied();
    ticks: list[Tick] = [];
    if again is not None {
        _again.append(again);
        ticks.append(
            Tick(
                name="arrangement",
                every=0.5,
                run=lambda {
                    if len(_relaunch) > 0 {
                        _again[0]();
                    }
                },
            ),
        );
    }
    if not window or len(p.spaces) > 0 {
        set_aside(data_dir());
        open_data(True);
    }
    store_in_turn(ThreadTurns());
    opened(
        "scheduled functions",
        lambda -> bool {
            for timer in schedule_timers(work) {
                ticks.append(Tick(name=timer.name, every=timer.every, run=timer.run));
            }
            return True;
        },
    );
    stopped_as_asked();
    host = address.rpartition(":")[0];
    transport().listen(
        claim,
        handle,
        ticks,
        lambda (url: str) { heard_at(url, host, listening, told); },
    );
    _served.append(True);
}

impl heard_at(
    url: str,
    host: str,
    listening: Callable[[str], None] | None,
    told: Callable[[str], None] | None,
) {
    port = urllib.parse.urlsplit(url).port;
    at = f"{host}:{port}";
    if os.environ.get(DEV_LISTEN, "").endswith(":0") {
        destination = os.environ.get("NEOJAC_DEV_TO", "");
        if destination != "" {
            try {
                with open(destination, "a") as f {
                    f.write(json.dumps({"at": "listening", "port": port}) + "\n");
                }
            } except OSError {}
        }
    }
    if listening is None {
        print(f"listening on {url}", flush=True);
    } else {
        listening(at);
    }
    if told is not None {
        told(at);
    }
}

impl serve_window(told: str, listening: Callable[[str], None] | None) {
    (port, _mark, token) = told.partition(":");
    link: any = None;
    try {
        link = socket.create_connection(("127.0.0.1", int(port)), 10.0);
        link.sendall((token + "\n").encode("utf-8"));
        link.settimeout(None);
    } except OSError {
        sys.exit(0);
    } except ValueError {
        sys.exit(0);
    }
    held: any = link;
    threading.Thread(target=lambda { starter_gone(held); }, daemon=True).start();
    serving(
        True,
        "",
        listening,
        lambda (at: str) { told_window(held, "at " + at); },
        lambda {
            told_window(held, "again");
            sys.exit(0);
        },
    );
}

impl told_window(link: any, said: str) {
    try {
        link.sendall((said + "\n").encode("utf-8"));
    } except OSError {}
}

impl starter_gone(link: any) {
    try {
        while len(link.recv(4096)) > 0 {}
    } except OSError {}
    transport().on_loop(lambda { sys.exit(0); });
}

impl stopped_as_asked {
    if os.getpid() != 1 {
        return;
    }
    for asked in [signal.SIGTERM, signal.SIGINT] {
        signal.signal(
            asked, lambda (number: int, frame: any) { os._exit(128 + number); }
        );
    }
}

impl ready -> list[Scheduled] {
    p = plan();
    if len(p.hosted) > 0 {
        set_aside(data_dir());
    }
    work = scheduled() if len(p.spaces) > 0 else [];
    for h in p.hosted {
        work = work
            + space_host(h.host).start(
                h.space, space_code(h.space), p.spaces, in_process
            );
    }
    return work;
}

impl readied -> list[Scheduled] {
    if len(_work) == 0 {
        _work.append(ready());
    }
    return _work[0];
}
