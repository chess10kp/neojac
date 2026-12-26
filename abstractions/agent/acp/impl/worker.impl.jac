impl Session.at -> str {
    return self.line + "/" + self.id;
}

impl recalled(key: str) -> Session | None {
    held = held_at(sessions, key);
    if held is None {
        return None;
    }
    with held as s {
        return Session(
            line=s.line,
            id=s.id,
            offers=s.offers,
            shelf=s.shelf,
            told=s.told,
            options=s.options,
            cost=s.cost,
            model=s.model,
        );
    }
}

impl kept(key: str, s: Session) {
    sessions[key] = Shared[Session](
        Session(
            line=s.line,
            id=s.id,
            offers=s.offers,
            shelf=s.shelf,
            told=s.told,
            options=s.options,
            cost=s.cost,
            model=s.model,
        ),
    );
}

impl drop_session(key: str) {
    s = recalled(key);
    if s is None {
        return;
    }
    take_at(sessions, key);
    take_at(mail, s.at());
    withdraw_tools(s.shelf);
    line_free(s.line);
}

impl AcpWorker.open(host: dyn Host) {}

impl AcpWorker.whole(spec: AgentSpec) -> AgentSpec {
    env = spec.env;
    return AgentSpec(
        command=spec.command if len(spec.command) > 0 else self.command,
        dir=spec.dir if spec.dir != "" else self.dir,
        env=env if env is not None else dict(os.environ) | self.env,
    );
}

impl AcpWorker.ready(spec: AgentSpec, halt: Event | None = None) -> str {
    name = spec_name(spec);
    fresh = not line_up(text_at(programs, name));
    line = line_of(spec, halt);
    way = text_at(keyed, name);
    if fresh and way != "" {
        line_ask(line, "authenticate", {"methodId": way}, SETTING_SECONDS, halt);
    }
    return line;
}

impl AcpWorker.opened(task: Task) -> Session {
    line = self.ready(self.whole(task.spec), task.running.stopping);
    kept_line = False;
    try {
        s = self.session_on(task, line);
        kept_line = self.claimed(task.key, s);
        return s;
    } finally {
        if not kept_line {
            line_free(line);
        }
    }
}

impl AcpWorker.claimed(key: str, s: Session) -> bool {
    old = recalled(key);
    if old is not None and old.line == s.line {
        return False;
    }
    kept(key, s);
    if old is not None {
        line_free(old.line);
    }
    return True;
}

impl AcpWorker.session_on(task: Task, line: str) -> Session {
    offers = json.dumps([t.name for t in task.tools]);
    old = recalled(task.key);
    if old is not None and old.offers != offers {
        raise ByError(
            task.name + ": the tools changed in a session; reset() starts anew"
        );
    }
    if old is not None and old.line == line {
        return old;
    }
    said = line_hello(line);
    able: dict[str, any] = said.get("agentCapabilities") or {};
    loads = bool(able.get("loadSession", False));
    if task.session != "" and not loads {
        raise ByError(task.name + ": this agent can't resume a session");
    }
    takes = bool((able.get("mcpCapabilities") or {}).get("http", False));
    if len(task.tools) > 0 and task.needs_tools and not takes {
        raise ByError(task.name + ": this agent can't be given the program's tools");
    }
    ways: list[any] = said.get("authMethods") or [];
    sid = task.session or (old.id if old is not None and loads else "");
    shelf = old.shelf if old is not None else offer_tools(task.tools if takes else []);
    where = spec_dir(line);
    got: dict[str, any] = {};
    if sid != "" {
        got = line_ask(
            line,
            "session/load",
            {"sessionId": sid, "cwd": where, "mcpServers": tool_servers(shelf)},
            SESSION_SECONDS,
            task.running.stopping,
        );
        if "error" in got and task.session != "" {
            withdraw_tools(shelf);
            raise failure(task.name, got, ways);
        }
    }
    if sid == "" or "error" in got {
        got = line_ask(
            line,
            "session/new",
            {"cwd": where, "mcpServers": tool_servers(shelf)},
            SESSION_SECONDS,
            task.running.stopping,
        );
        if "error" in got {
            withdraw_tools(shelf);
            raise failure(task.name, got, ways);
        }
        sid = str(got["result"]["sessionId"]);
    }
    result: dict[str, any] = got.get("result") or {};
    modes: dict[str, any] = result.get("modes") or {};
    if self.mode != ""
        and self.mode in [m.get("id") for m in modes.get("availableModes", [])]
    {
        line_ask(
            line,
            "session/set_mode",
            {"sessionId": sid, "modeId": self.mode},
            SETTING_SECONDS,
            task.running.stopping,
        );
    }
    s = Session(
        line=line,
        id=sid,
        offers=offers,
        shelf=shelf,
        options=json.dumps(result.get("configOptions") or []),
    );
    mail[s.at()] = SimpleQueue[str]();
    return s;
}

impl AcpWorker.settled(task: Task) -> Session {
    s = self.opened(task);
    self.tune(s, task);
    kept(task.key, s);
    return s;
}

impl AcpWorker.tune(s: Session, task: Task) {
    for (category, want) in [
        ("model", task.model),
        ("thought_level", str(task.effort.value)),
    ] {
        option = option_of(json.loads(s.options), category);
        if want == "" or option.get("currentValue") == want {
            continue;
        }
        if category != "model" and want not in [c[0] for c in choices_of(option)] {
            continue;
        }
        got = line_ask(
            s.line,
            "session/set_config_option",
            {"sessionId": s.id, "configId": option.get("id", category), "value": want},
            SETTING_SECONDS,
            task.running.stopping,
        );
        if "error" in got {
            raise ByError(
                f"{task.name}: the agent did not take {category} {want}: "
                f"{got['error'].get('message', '')}",
            );
        }
        now: any = (got.get("result") or {}).get("configOptions");
        if now {
            s.options = json.dumps(now);
        }
    }
}

impl AcpWorker.heard(
    s: Session, steps: dict[str, Step], u: dict[str, any]
) -> list[ByEvent] {
    what = u.get("sessionUpdate", "");
    if what == "usage_update" {
        spent = u.get("cost");
        if isinstance(spent, dict) and spent.get("amount") is not None {
            s.cost = float(spent["amount"]);
        }
        named = (u.get("_meta") or {}).get("_claude/model");
        if named {
            s.model = str(named);
        }
    } elif what == "config_option_update" {
        s.options = json.dumps(u.get("configOptions") or json.loads(s.options));
    } elif what == "agent_message_chunk" {
        return [ByEvent(kind=ByEventKind.TEXT, text=text_of(u.get("content")))];
    } elif what == "agent_thought_chunk" {
        return [ByEvent(kind=ByEventKind.THINKING, text=text_of(u.get("content")))];
    } elif what in ["tool_call", "tool_call_update"] {
        return self.step(s, steps, u);
    } elif what == "plan" {
        plan = [
            str(e.get("content", ""))
            for e in u.get("entries", [])
            if isinstance(e, dict)
        ];
        return [ByEvent(kind=ByEventKind.PLAN, text="\n".join(plan))];
    }
    return [];
}

impl AcpWorker.step(
    s: Session, steps: dict[str, Step], u: dict[str, any]
) -> list[ByEvent] {
    out: list[ByEvent] = [];
    offers: list[str] = json.loads(s.offers);
    tid = str(u.get("toolCallId", ""));
    if tid not in steps {
        steps[tid] = Step();
    }
    t = steps[tid];
    t.name = str(u.get("name") or t.name);
    if is_own(offers, u, False) {
        t.ours = True;
    }
    if t.ours or is_own(offers, u, True) {
        t.shown = True;
        t.done = True;
    }
    t.kind = str(u.get("kind") or t.kind);
    t.title = str(u.get("title") or t.title);
    given = u.get("rawInput");
    if isinstance(given, dict) and len(given) > 0 {
        t.args = given;
    }
    t.paths = paths_of(u) or t.paths;
    status = str(u.get("status", ""));
    done = status in ["completed", "failed"];
    if not t.shown
        and (len(t.args) > 0 and status != "pending" or done or status == "in_progress")
    {
        t.shown = True;
        out.append(
            ByEvent(
                kind=ByEventKind.TOOL_CALL,
                text=t.title,
                tool=t.name or t.title,
                tool_kind=t.kind,
                call_id=tid,
                args=t.args,
            ),
        );
    }
    if done and not t.done {
        t.done = True;
        out.append(
            ByEvent(
                kind=ByEventKind.TOOL_RESULT,
                tool=t.name or t.title,
                tool_kind=t.kind,
                call_id=tid,
                result=output_of(u),
                failed=status == "failed",
            ),
        );
    }
    return out;
}

impl paths_of(call: dict[str, any]) -> list[str] {
    return [
        str(at["path"])
        for at in call.get("locations") or []
        if isinstance(at, dict) and "path" in at
    ];
}

impl AcpWorker.answer(
    s: Session, steps: dict[str, Step], msg: dict[str, any], task: Task
) {
    p: dict[str, any] = msg.get("params") or {};
    t: dict[str, any] = p.get("toolCall") or {};
    tid = str(t.get("toolCallId", ""));
    known = steps.get(tid, Step());
    halted = task.running.stopping.is_set();
    allow = known.ours or is_own(json.loads(s.offers), t, False);
    if not allow and not halted {
        given: any = t.get("rawInput");
        rule = task.allow;
        try {
            allow = rule(
                Approval(
                    tool=str(t.get("title") or known.title),
                    kind=str(t.get("kind") or known.kind),
                    args=given
                        if isinstance(given, dict) and len(given) > 0
                        else known.args,
                    paths=paths_of(t) or known.paths,
                    call_id=tid,
                ),
            );
        } except Exception {
            allow = False;
        }
    }
    line_send(
        s.line,
        LINE_PUT,
        {
            "jsonrpc": "2.0",
            "id": msg["id"],
            "result": permitted([] if halted else p.get("options"), allow),
        },
    );
}

impl AcpWorker.prompt(s: Session, tag: str, parts: list[Part]) {
    line_call(
        s.line,
        "session/prompt",
        {"sessionId": s.id, "prompt": blocks_of(parts)},
        s.at(),
        tag,
    );
}

impl AcpWorker.quiet(s: Session, room: SimpleQueue[str]) {
    while True {
        try {
            msg = message_of(room.get_nowait()) or {};
        } except Empty {
            return;
        }
        how = msg.get("method", "");
        p: dict[str, any] = msg.get("params") or {};
        if how == "session/update" {
            self.heard(s, {}, p.get("update") or {});
        } elif how == "session/request_permission" {
            line_send(
                s.line,
                LINE_PUT,
                {"jsonrpc": "2.0", "id": msg["id"], "result": permitted([], False)},
            );
        } elif how == TOOL_ASKED {
            tool_done(
                str(p["ticket"]),
                "the tool was not run: the program's task is over",
                True,
            );
        }
    }
}

impl AcpWorker.used(
    s: Session, replies: list[dict[str, any]], before: float
) -> ByUsage {
    out = ByUsage(
        requests=1,
        model=s.model,
        cost=round(s.cost - before, 6) if s.cost > before else None,
    );
    for reply in replies {
        n = tokens_of(reply.get("result") or {});
        out.input_tokens += n[0];
        out.output_tokens += n[1];
        out.cache_read_tokens += n[2];
        out.cache_write_tokens += n[3];
    }
    return out;
}

impl AcpWorker.work(task: Task) -> Iterator[ByEvent] {
    with turns.setdefault(task.key, threading.Lock()) {
        halt = task.running.stopping;
        try {
            s = self.settled(task);
        } except Halted {
            yield ByEvent(kind=ByEventKind.DONE, ended=ByEnd.STOPPED);
            return;
        }
        room = mail[s.at()];
        self.quiet(s, room);
        able: dict[str, any] = line_hello(s.line).get("agentCapabilities") or {};
        queues = bool(
            able.get("promptQueueing")
                or ((able.get("_meta") or {}).get("claudeCode") or {}).get(
                    "promptQueueing"
                ),
        );
        said = task.prompt;
        if s.told != task.system {
            said = task.system + "\n\nThe arguments, as JSON:\n" + said;
            s.told = task.system;
        }
        before = s.cost;
        steps: dict[str, Step] = {};
        mark = secrets.token_hex(4);
        asked = 1;
        replies: list[dict[str, any]] = [];
        lost: dict[str, any] | None = None;
        whole = "";
        limit = task.seconds if task.seconds > 0.0 else self.seconds;
        until = time.monotonic() + limit;
        cancelled = False;
        done = False;
        if s.shelf != "" {
            tool_rooms[s.shelf] = room;
        }
        self.prompt(s, mark, [Part(kind=PartKind.TEXT, text=said)] + task.files);
        if queues {
            task.running.listen();
        }
        try {
            while not done {
                if halt.is_set() and not cancelled {
                    cancelled = True;
                    until = min(until, time.monotonic() + CANCEL_SECONDS);
                    line_send(s.line, LINE_PUT, cancel_note(s.id));
                }
                more = task.running.next_told(False);
                if more != "" {
                    asked += 1;
                    self.prompt(s, mark, [Part(kind=PartKind.TEXT, text=more)]);
                }
                gone = not line_up(s.line);
                try {
                    msg = message_of(room.get(timeout=LINE_TICK)) or {};
                } except Empty {
                    if gone {
                        lost = {
                            "error": {"code": ERROR_LOST, "message": line_why(s.line)},
                        };
                        break;
                    }
                    if time.monotonic() > until {
                        lost = {
                            "error": {
                                "code": ERROR_LATE,
                                "message": f"no answer in {int(limit)} seconds",
                            },
                        };
                        break;
                    }
                    continue;
                }
                how = msg.get("method", "");
                p: dict[str, any] = msg.get("params") or {};
                if how == "session/update" {
                    for event in self.heard(s, steps, p.get("update") or {}) {
                        if event.kind == ByEventKind.TEXT {
                            whole += event.text;
                        }
                        yield event;
                    }
                } elif how == "session/request_permission" {
                    self.answer(s, steps, msg, task);
                } elif how == TOOL_ASKED {
                    name = str(p["name"]);
                    cid = "program-" + str(p["ticket"]);
                    yield ByEvent(
                        kind=ByEventKind.TOOL_CALL,
                        text=name,
                        tool=name,
                        call_id=cid,
                        args=p["args"],
                    );
                    run = task.run;
                    (text, failed, parts) = run(name, json.dumps(p["args"]));
                    tool_done(str(p["ticket"]), text, failed, parts);
                    yield ByEvent(
                        kind=ByEventKind.TOOL_RESULT,
                        tool=name,
                        call_id=cid,
                        result=text,
                        failed=failed,
                    );
                } elif msg.get("tag") == mark {
                    replies.append(msg);
                    if len(replies) == asked {
                        more = task.running.next_told(True);
                        done = more == "";
                        if not done {
                            asked += 1;
                            until = time.monotonic() + limit;
                            self.prompt(s, mark, [Part(kind=PartKind.TEXT, text=more)]);
                        }
                    }
                }
            }
        } finally {
            take_at(tool_rooms, s.shelf);
            if not done and not cancelled {
                line_send(s.line, LINE_PUT, cancel_note(s.id));
            }
            self.quiet(s, room);
            kept(task.key, s);
        }
        if lost is not None {
            if cancelled {
                line_end(s.line);
                yield ByEvent(kind=ByEventKind.DONE, text=whole, ended=ByEnd.STOPPED);
                return;
            }
            raise failure(task.name, lost, []);
        }
        last = replies[-1];
        if "error" in last {
            raise failure(task.name, last, line_hello(s.line).get("authMethods") or []);
        }
        yield ByEvent(kind=ByEventKind.USAGE, usage=self.used(s, replies, before));
        ending = str((last.get("result") or {}).get("stopReason", "end_turn"));
        if ending == "refusal" {
            raise ByError(task.name + ": the agent declined this task");
        }
        yield ByEvent(
            kind=ByEventKind.DONE,
            text=whole,
            ended=ByEnd.STOPPED
                if ending == "cancelled"
                else ByEnd.CUT
                    if ending in ["max_tokens", "max_turn_requests"]
                    else ByEnd.ANSWERED,
        );
    }
}

impl cancel_note(sid: str) -> dict[str, any] {
    return {"jsonrpc": "2.0", "method": "session/cancel", "params": {"sessionId": sid}};
}

impl AcpWorker.connect(task: Task) {
    with turns.setdefault(task.key, threading.Lock()) {
        self.settled(task);
    }
}

impl AcpWorker.session_of(key: str) -> str {
    s = recalled(key);
    return s.id if s is not None else "";
}

impl AcpWorker.models(key: str) -> list[tuple[str, str]] {
    s = recalled(key);
    return choices_of(option_of(json.loads(s.options), "model"))
        if s is not None
        else [];
}

impl AcpWorker.sign_in(spec: AgentSpec, by_key: bool) -> bool {
    mine = self.whole(spec);
    line = self.ready(mine);
    try {
        ways: list[any] = line_hello(line).get("authMethods") or [];
        way = way_in(ways, by_key);
        if way == "" {
            return False;
        }
        got = line_ask(
            line,
            "authenticate",
            {"methodId": way},
            SETTING_SECONDS if by_key else SIGN_IN_SECONDS,
        );
        if "error" in got {
            raise failure("sign_in", got, ways);
        }
        if by_key {
            keyed[spec_name(mine)] = way;
        }
        return True;
    } finally {
        line_free(line);
    }
}

impl AcpWorker.forget(key: str) {
    with turns.setdefault(key, threading.Lock()) {
        drop_session(key);
    }
}

impl AcpWorker.close(spec: AgentSpec) {
    name = spec_name(self.whole(spec));
    with gates.setdefault(name, threading.Lock()) {
        line_end(text_at(programs, name));
    }
}

impl AcpWorker.reads(spec: AgentSpec) -> Reads {
    line = self.ready(self.whole(spec));
    able: dict[str, any] = line_hello(line).get("agentCapabilities") or {};
    line_free(line);
    shows: dict[str, any] = able.get("promptCapabilities") or {};
    kinds: dict[str, int] = {};
    if shows.get("image", False) {
        for t in ["png", "jpeg", "gif", "webp"] {
            kinds["image/" + t] = 5242880;
        }
    }
    if shows.get("audio", False) {
        kinds["audio/*"] = 10485760;
    }
    if shows.get("embeddedContext", False) {
        kinds["application/pdf"] = 20971520;
        kinds["application/json"] = 1048576;
        kinds["text/*"] = 1048576;
    }
    return Reads(kinds=kinds, most=33554432);
}
