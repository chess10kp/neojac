impl spec_name(spec: AgentSpec) -> str {
    env = spec.env;
    said = json.dumps([
        spec.command,
        spec.dir,
        sorted(env.items()) if env is not None else None,
    ]);
    return hashlib.sha256(said.encode("utf-8")).hexdigest()[:16];
}

impl line_up(line: str) -> bool {
    return held_at(inboxes, line) is not None;
}

impl line_why(line: str) -> str {
    said = text_at(last_said, line.partition(":")[0]);
    return said if said != "" else "it stopped answering";
}

impl line_hello(line: str) -> dict[str, any] {
    return message_of(text_at(hellos, line)) or {};
}

impl line_of(spec: AgentSpec, halt: Event | None = None) -> str {
    name = spec_name(spec);
    if len(spec.command) == 0 {
        raise ByError(
            "no agent was named: give `spec` a `command`, or `[agent.acp]` in jac.toml"
        );
    }
    with gates.setdefault(name, threading.Lock()) {
        up = text_at(programs, name);
        if up != "" and line_up(up) {
            claims[up] = (held_at(claims, up) or 0) + 1;
            return up;
        }
        line = name + ":" + secrets.token_hex(8);
        where = spec.dir if spec.dir != "" else tempfile.mkdtemp(prefix="jac-agent-");
        where = os.path.abspath(os.path.expanduser(where));
        env = spec.env;
        how = json.dumps({
            "command": spec.command,
            "dir": where,
            "env": env if env is not None else dict(os.environ),
        });
        inbox = SimpleQueue[tuple[str, str]]();
        inboxes[line] = inbox;
        ends[line] = Event();
        dirs[line] = where;
        last_said[name] = "";
        threading.Thread(
            target=keep_line, args=(line, how, inbox), daemon=True
        ).start();
        try {
            got = line_ask(
                line,
                "initialize",
                {
                    "protocolVersion": ACP_VERSION,
                    "clientCapabilities": {
                        "fs": {"readTextFile": False, "writeTextFile": False},
                        "terminal": False,
                    },
                },
                LINE_BEGINS,
                halt,
            );
            if "error" in got {
                raise ByError(
                    f"the agent did not start: {got['error'].get('message', '')}"
                );
            }
            hello: dict[str, any] = got.get("result") or {};
            if hello.get("protocolVersion", ACP_VERSION) != ACP_VERSION {
                raise ByError(
                    f"the agent does not speak version {ACP_VERSION} of the Agent "
                    f"Client Protocol",
                );
            }
        } except ByError {
            line_end(line);
            raise;
        }
        hellos[line] = json.dumps(hello);
        programs[name] = line;
        claims[line] = 1;
        return line;
    }
}

impl line_free(line: str) {
    with gates.setdefault(line.partition(":")[0], threading.Lock()) {
        left = (held_at(claims, line) or 0) - 1;
        if left > 0 {
            claims[line] = left;
        } else {
            line_end(line);
        }
    }
}

impl line_send(line: str, how: str, msg: dict[str, any]) {
    inbox = held_at(inboxes, line);
    if inbox is not None {
        inbox.put((how, json.dumps(msg)));
    }
}

impl line_call(line: str, method: str, params: dict[str, any], to: str, tag: str) {
    line_send(
        line, LINE_CALL, {"method": method, "params": params, "to": to, "tag": tag}
    );
}

impl line_ask(
    line: str,
    method: str,
    params: dict[str, any],
    seconds: float,
    halt: Event | None = None,
) -> dict[str, any] {
    to = secrets.token_hex(8);
    back = SimpleQueue[str]();
    mail[to] = back;
    until = time.monotonic() + seconds;
    try {
        line_call(line, method, params, to, method);
        while True {
            gone = not line_up(line);
            try {
                return message_of(back.get(timeout=LINE_TICK)) or {};
            } except Empty {}
            if halt is not None and halt.is_set() {
                raise Halted("it was stopped before it finished");
            }
            if gone {
                return {"error": {"code": ERROR_LOST, "message": line_why(line)}};
            }
            if time.monotonic() > until {
                return {
                    "error": {
                        "code": ERROR_LATE,
                        "message": f"no answer to {method} in {int(seconds)} seconds",
                    },
                };
            }
        }
    } finally {
        mail.pop(to);
    }
}

impl spec_dir(line: str) -> str {
    return text_at(dirs, line);
}

impl line_end(line: str) {
    name = line.partition(":")[0];
    if text_at(programs, name) == line {
        take_at(programs, name);
    }
    take_at(claims, line);
    ending = held_at(ends, line);
    line_send(line, LINE_CLOSE, {});
    if ending is not None {
        ending.wait();
    }
}

impl post(to: str, msg: dict[str, any]) -> bool {
    room = held_at(mail, to);
    if room is None {
        return False;
    }
    room.put(json.dumps(msg));
    return True;
}

impl heard_from(line: str, wire: Wire, waits: dict[int, tuple[str, str]], text: str) {
    msg = message_of(text);
    if msg is None {
        return;
    }
    if "method" not in msg {
        id: any = msg.get("id");
        if isinstance(id, int) and id in waits {
            (to, tag) = waits.pop(id);
            reply: dict[str, any] = {"tag": tag};
            for part in ["result", "error"] {
                if part in msg {
                    reply[part] = msg[part];
                }
            }
            post(to, reply);
        }
        return;
    }
    how = str(msg["method"]);
    given: any = msg.get("params");
    params: dict[str, any] = given if isinstance(given, dict) else {};
    asks = how == "session/request_permission";
    known = asks or how == "session/update";
    if known and post(line + "/" + str(params.get("sessionId", "")), msg) {
        return;
    }
    if "id" in msg {
        if asks {
            wire.answer(msg["id"], permitted(params.get("options"), False));
        } else {
            wire.refuse(msg["id"], ACP_NO_METHOD, "not offered: " + how);
        }
    }
}

impl keep_line(line: str, how: str, inbox: SimpleQueue[tuple[str, str]]) {
    given = json.loads(how);
    wire = Wire(inbox=inbox);
    waits: dict[int, tuple[str, str]] = {};
    said = "";
    try {
        if wire.start(given["command"], given["env"], given["dir"]) {
            while True {
                got = wire.next(None);
                if got is None or got[0] in [WIRE_ENDED, LINE_CLOSE] {
                    break;
                }
                if got[0] == WIRE_SAID {
                    heard_from(line, wire, waits, got[1]);
                    continue;
                }
                msg = message_of(got[1]) or {};
                if got[0] == LINE_CALL {
                    waits[wire.call(str(msg["method"]), msg["params"])] = (
                        str(msg["to"]),
                        str(msg["tag"]),
                    );
                } else {
                    wire.put(msg);
                }
            }
            said = wire.said();
        } else {
            said = "cannot start " + " ".join(given["command"]);
        }
    } finally {
        wire.stop();
        lines = said.splitlines();
        last_said[line.partition(":")[0]] = lines[-1] if len(lines) > 0 else "";
        inboxes.pop(line);
        dirs.pop(line);
        take_at(hellos, line);
        ended = take_at(ends, line);
        if ended is not None {
            ended.set();
        }
    }
}

impl failure(who: str, reply: dict[str, any], ways: list[any]) -> ByError {
    err: any = reply.get("error");
    row: dict[str, any] = err if isinstance(err, dict) else {};
    said = str(row.get("message", err));
    if row.get("code") == ACP_AUTH_REQUIRED {
        out = NotSignedIn(who + ": the agent is not signed in: " + said);
        out.way = way_in(ways, False);
        return out;
    }
    failed = ByError(who + ": the agent failed: " + said);
    failed.why = said;
    return failed;
}
