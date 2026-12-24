impl restspec(
    f: Callable,
    method: HTTPMethod,
    path: str,
    produces: str | None = None,
    envelope: bool | None = None,
    headers: dict[str, str] | None = None,
) {
    comptime assert len(path) > 0
        and path[0] == "/", "@restspec's path starts with '/'";
    shape = route_shape(path);
    comptime for hole in path_holes(path) {
        comptime assert hole
            != "", "a { or } in @restspec's path is a whole segment, {name} or "
            "{name...}: /orders/{id}";
        comptime assert takes_param(
            f, hole
        ), "each {name} in @restspec's path is a parameter of the function";
    }
    comptime assert holes_distinct(
        path_holes(path)
    ), "each {name} in @restspec's path is named once";
    takes = 0;
    for p in params(f) {
        if p.type == Request {
            takes = takes + 1;
        }
    }
    comptime assert takes
        <= 1, "a function served at a path of its own takes the request once";
    markup = returns(f) == Markup;
    replies = returns(f) == Response;
    whole = takes == 1 or replies;
    for p in params(f) {
        if p.type != Request {
            comptime assert sendable(p.type), "@restspec's parameter '"
                + p.name
                + "' must be sendable, which an `any` and a function value are not";
            comptime assert not whole
                or p.type == str
                    and (
                        ("{" + p.name + "}") in path or ("{" + p.name + "...}") in path
                    ), "a function that takes the request or answers a whole reply "
                "takes, beside the request, each part of its path that varies, as a "
                "str of that part's name, and reads the query and the body from the "
                "request";
        }
    }
    note(
        f,
        "restspec",
        (
            method,
            path,
            produces
                if produces is not None
                else ("text/html; charset=utf-8" if markup else "text/plain"),
            envelope if envelope is not None else not markup and not replies,
            headers,
            markup,
            shape,
            whole,
            replies,
        ),
    );
}

impl route_shape(path: str) -> str {
    shape = "";
    segs = path.split("/");
    i = 0;
    for seg in segs {
        if i > 0 {
            if seg.startswith("{") and seg.endswith("...}") {
                comptime assert i
                    == len(segs)
                        - 1, "a part of @restspec's path that takes the rest of it is "
                    "its last";
                shape = shape + "/**";
            } elif seg.startswith("{") and seg.endswith("}") {
                shape = shape + "/*";
            } else {
                comptime assert not "{" in seg
                    and not "}"
                        in seg, "a part of @restspec's path that varies is a whole "
                    "part, {name} or {name...}";
                shape = shape + "/" + seg;
            }
        }
        i = i + 1;
    }
    return shape;
}

impl shapes_meet(a: str, b: str) -> bool {
    x = a.split("/");
    y = b.split("/");
    i = 0;
    while i < len(x) and i < len(y) {
        if x[i] == "**" or y[i] == "**" {
            return True;
        }
        if x[i] != y[i] and x[i] != "*" and y[i] != "*" {
            return False;
        }
        i = i + 1;
    }
    return len(x) == len(y);
}

impl routes -> list[RestRoute] {
    if len(_routes_read) == 0 {
        _routes_read.append(True);
        comptime for n in noted("restspec") {
            comptime for m in noted("restspec") {
                comptime assert n.module + "." + n.name == m.module + "." + m.name
                    or n.value[0] != m.value[0]
                    or n.value[1] != m.value[1]
                        and (
                            n.value[6] == n.value[1]
                            or m.value[6] == m.value[1]
                            or not shapes_meet(n.value[6], m.value[6])
                        ), "@restspec at "
                    + n.value[1]
                    + " ("
                    + n.module
                    + "."
                    + n.name
                    + ") and at "
                    + m.value[1]
                    + " ("
                    + m.module
                    + "."
                    + m.name
                    + ") could answer one request: of two paths that vary, one has a "
                        "fixed part where the other's varies";
            }
            sent_with: dict[str, str] | None = n.value[4];
            takes: list[str] = [];
            texts: list[str] = [];
            comptime if not n.value[7] {
                comptime if holds(args_type(n.decl), File) {
                    takes_files(n.module, n.name);
                }
            }
            comptime for p in params(n.decl) {
                comptime if p.type != Request {
                    takes.append(p.name);
                    comptime if kind(p.type) == Kind.STR {
                        texts.append(p.name);
                    }
                }
            }
            _routes.append(
                RestRoute(
                    method=n.value[0],
                    path=n.value[1],
                    shape=n.value[6],
                    produces=n.value[2],
                    envelope=n.value[3],
                    headers=sent_with,
                    markup=n.value[5],
                    whole=n.value[7],
                    replies=n.value[8],
                    module=n.module,
                    name=n.name,
                    takes=takes,
                    texts=texts,
                    run=lambda (given: dict[str, any], asked: Request) -> any {
                        comptime if n.value[7] {
                            a = restore(args_type(n.decl));
                            comptime for p in params(n.decl) {
                                comptime if p.type == Request {
                                    set_field(a, p.name, asked);
                                } else {
                                    part: str = given[p.name];
                                    set_field(a, p.name, part);
                                }
                            }
                            return apply(n.decl, a);
                        } else {
                            refuse_unknown[args_type(n.decl)](given);
                            a = decode[args_type(n.decl)](given);
                            arrive[args_type(n.decl)](a, n.module, n.name);
                            return apply(n.decl, a);
                        }
                    },
                ),
            );
        }
    }
    return _routes;
}

impl route_of(method: str, path: str) -> tuple[RestRoute, dict[str, str]] | None {
    held = routes();
    for r in held {
        if r.shape == r.path and r.path == path and r.method.value == method {
            return (r, {});
        }
    }
    for r in held {
        if r.shape == r.path or r.method.value != method {
            continue;
        }
        parts = parts_of(r.shape, path, r.path);
        if parts is not None {
            return (r, parts);
        }
    }
    return None;
}

impl parts_of(shape: str, path: str, route: str) -> dict[str, str] | None {
    names = route.split("/");
    given = path.split("/");
    out: dict[str, str] = {};
    for (i, seg) in enumerate(names) {
        if seg.startswith("{") and seg.endswith("...}") {
            if len(given) <= i {
                return None;
            }
            out[seg[1:-4]] = urllib.parse.unquote("/".join(given[i:]));
            return out;
        }
        if i >= len(given) {
            return None;
        }
        if seg.startswith("{") {
            if given[i] == "" {
                return None;
            }
            out[seg[1:-1]] = urllib.parse.unquote(given[i]);
        } elif seg != given[i] {
            return None;
        }
    }
    return out if len(names) == len(given) else None;
}

impl route_answer(
    r: RestRoute, parts: dict[str, str], asked: Request, caller: str, trusted: bool
) -> Response {
    e = endpoint_named(r.module, r.name);
    no = refused(r.module, r.name, caller, trusted) if e is not None else None;
    if no is not None {
        return Response(status=no[0], ctype="application/json", body=no[1]);
    }
    if e is None and not trusted {
        failed = reply_fail(403, "rejected", "an internal endpoint");
        return Response(status=failed[0], ctype="application/json", body=failed[1]);
    }
    if r.whole {
        out: any = None;
        given: dict[str, any] = {};
        for (name, text) in parts.items() {
            given[name] = text;
        }
        try {
            out = kept_call(caller, lambda -> any { return r.run(given, asked); });
        } except Exception as x {
            print(f"route {r.path} failed: {type(x).__name__}: {x}{raised_at(x)}");
            failed = reply_fail(500, "failed", r.path + " failed");
            return Response(status=failed[0], ctype="application/json", body=failed[1]);
        }
        if r.replies {
            made: Response = out;
            told = made.events;
            if told is not None {
                made.events = kept_events(r.path, caller, told);
            }
            return made;
        }
        return body_of(r, out);
    }
    status = 200;
    reply = b"";
    if len(r.takes) == 0 {
        (status, reply) = route_run(r, e, {}, asked, caller, trusted);
    } else {
        (given, problem) = route_args(r, asked.query, asked.body);
        for (name, text) in parts.items() {
            given[name] = given_value(r, name, text);
        }
        if problem != "" {
            (status, reply) = reply_fail(400, "rejected", problem);
        } else {
            (status, reply) = route_run(r, e, given, asked, caller, trusted);
        }
    }
    if r.envelope or status != 200 {
        return Response(status=status, ctype="application/json", body=reply);
    }
    data: any = json.loads(reply.decode("utf-8"))["data"];
    if r.markup {
        data = decode[Markup](data).text;
    }
    if not isinstance(data, str) {
        print(
            f"route {r.path} failed: its function gives a {type(data).__name__}, not "
            f"the str its body is",
        );
        (status, reply) = reply_fail(500, "failed", r.path + " failed");
        return Response(status=status, ctype="application/json", body=reply);
    }
    text: str = data;
    return Response(
        status=200, ctype=r.produces, body=text.encode("utf-8"), headers=r.headers or {}
    );
}

impl route_args(r: RestRoute, query: str, body: bytes) -> tuple[dict[str, any], str] {
    given: dict[str, any] = {};
    for (name, text) in urllib.parse.parse_qsl(query, keep_blank_values=True) {
        if name not in r.takes {
            continue;
        }
        given[name] = given_value(r, name, text);
    }
    if len(body) == 0 {
        return (given, "");
    }
    got: any = None;
    try {
        got = json.loads(body.decode("utf-8"));
    } except (ValueError, RecursionError) {
        return (given, "the request is not JSON");
    }
    if not isinstance(got, dict) {
        return (given, "the request is not a JSON object");
    }
    held: dict[str, any] = got;
    for (name, value) in held.items() {
        given[name] = value;
    }
    return (given, "");
}

impl route_run(
    r: RestRoute,
    e: Endpoint | None,
    given: dict[str, any],
    asked: Request,
    caller: str,
    trusted: bool,
) -> tuple[int, bytes] {
    if e is not None {
        return answer(
            e.path(), json.dumps({"args": given}).encode("utf-8"), caller, trusted
        );
    }
    try {
        out: any = kept_call(caller, lambda -> any { return r.run(given, asked); });
        if r.markup {
            made: Markup = out;
            out = encode(made);
        }
        return (
            200,
            json.dumps({"ok": True, "data": json_values(out)}).encode("utf-8"),
        );
    } except CodecError as c {
        return reply_fail(400, "rejected", f"{r.name}: {c}");
    } except Exception as x {
        print(f"route {r.path} failed: {type(x).__name__}: {x}{raised_at(x)}");
        return reply_fail(500, "failed", r.path + " failed");
    }
}

impl given_value(r: RestRoute, name: str, text: str) -> any {
    if name in r.texts {
        return text;
    }
    try {
        return json.loads(text);
    } except (ValueError, RecursionError) {
        return text;
    }
}

impl path_holes(path: str) -> list[str] {
    holes: list[str] = [];
    seg = "";
    braces = 0;
    i = 0;
    while i <= len(path) {
        if i == len(path) or path[i] == "/" {
            if braces == 2
                and len(seg) > 2
                and seg[0] == "{"
                and seg[len(seg) - 1] == "}"
            {
                name = "";
                k = 1;
                last = len(seg) - 4 if seg.endswith("...}") else len(seg) - 1;
                while k < last {
                    name = name + seg[k];
                    k += 1;
                }
                holes = holes + [name];
            } elif braces > 0 {
                holes = holes + [""];
            }
            seg = "";
            braces = 0;
        } else {
            seg = seg + path[i];
            if path[i] == "{" or path[i] == "}" {
                braces += 1;
            }
        }
        i += 1;
    }
    return holes;
}

impl holes_distinct(holes: list[str]) -> bool {
    a = 0;
    while a < len(holes) {
        b = a + 1;
        while b < len(holes) {
            if holes[a] == holes[b] {
                return False;
            }
            b += 1;
        }
        a += 1;
    }
    return True;
}

impl takes_param(f: Callable, name: str) -> bool {
    comptime for p in params(f) {
        if p.name == name {
            return True;
        }
    }
    return False;
}

impl body_of(r: RestRoute, out: any) -> Response {
    given: any = out;
    if r.markup {
        made: Markup = out;
        given = made.text;
    }
    if r.envelope {
        return Response(
            status=200,
            ctype="application/json",
            body=json.dumps({"ok": True, "data": json_values(given)}).encode("utf-8"),
        );
    }
    if not isinstance(given, str) {
        print(
            f"route {r.path} failed: its function gives a {type(given).__name__}, not "
            f"the str its body is",
        );
        failed = reply_fail(500, "failed", r.path + " failed");
        return Response(status=failed[0], ctype="application/json", body=failed[1]);
    }
    text: str = given;
    return Response(
        status=200, ctype=r.produces, body=text.encode("utf-8"), headers=r.headers or {}
    );
}

impl kept_events(path: str, caller: str, events: Iterator[bytes]) -> Iterator[bytes] {
    f = Flight();
    try {
        f = stream_begun(caller);
    } except StoreConflict as lost {
        print(f"route {path} gave way to other calls: {lost}");
        events.close();
        return;
    }
    stream_paused(f);
    ended = False;
    try {
        forever {
            got: list[bytes] = [];
            undone = stream_resumed(f);
            went = False;
            try {
                if undone is not None {
                    events.close();
                } else {
                    for piece in events {
                        got.append(piece);
                        break;
                    }
                    if len(got) == 0 {
                        stream_kept(f);
                    }
                }
                went = True;
            } finally {
                if went {
                    stream_paused(f);
                } else {
                    stream_failed(f);
                }
            }
            if undone is not None {
                raise undone;
            }
            if len(got) == 0 {
                break;
            }
            yield got[0];
        }
        ended = True;
    } except GeneratorExit {
        if not ended {
            left = stream_resumed(f);
            try {
                events.close();
                if left is None {
                    stream_kept(f);
                }
            } except StoreConflict as refused {
                left = refused;
            } finally {
                stream_paused(f);
            }
            if left is not None {
                print(f"route {path} kept nothing of what it made: {left}");
            }
        }
        raise;
    } except StoreConflict as lost {
        print(f"route {path} kept nothing of what it made: {lost}");
    } except Exception as x {
        print(f"route {path} failed: {type(x).__name__}: {x}{raised_at(x)}");
    }
}
