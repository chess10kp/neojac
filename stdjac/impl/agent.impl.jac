impl worker -> dyn Worker {
    if len(_workers) == 0 {
        w: dyn Worker = bound("agent");
        w.open(host());
        _workers.append(w);
    }
    return _workers[0];
}

impl Agent.postinit {
    self.once = self.key == "";
    if self.once {
        self.key = uuid.uuid4().hex;
    }
}

impl Agent.allow(ask: Approval) -> bool {
    return False;
}

impl Agent.check(result: any) {}

impl Agent.saw(event: ByEvent) {}

impl Agent.task(name: str, running: Running) -> Task {
    return Task(
        name=name,
        spec=self.spec,
        running=running,
        key=self.key,
        session=self.session,
        model=self.model,
        effort=self.effort,
        seconds=self.seconds,
        tools=offered(self.tools),
        needs_tools=self.needs_tools,
        run=lambda (name: str, raw: str) -> tuple[str, bool, list[Part]] {
            return ("no such tool", True, []);
        },
        allow=lambda (ask: Approval) -> bool { return self.allow(ask); },
    );
}

impl Agent.answer(call: ByCall, live: bool) -> Iterator[ByEvent] {
    (id, running) = begun(self.key);
    try {
        for event in self.tasks(call, live, running) {
            yield event;
        }
    } finally {
        over(id);
        if self.once {
            worker().forget(self.key);
        }
    }
}

impl Agent.tasks(call: ByCall, live: bool, running: Running) -> Iterator[ByEvent] {
    task = self.task(call.name, running);
    task.system = told_of(call, self.system_prompt);
    task.prompt = json.dumps(call.args, ensure_ascii=False);
    task.run = lambda (name: str, raw: str) -> tuple[str, bool, list[Part]] {
        return self.give(call, name, raw);
    };
    if not live {
        task.prompt += "\n\n"
            "When you are done, end your reply with only JSON that fits this schema:\n"
            + json.dumps(call.result_schema);
    }
    if len(call.files) > 0 {
        worker().connect(task);
        task.files = shown_files(
            call, worker().reads(self.spec), list(call.files.keys())
        );
    }
    tries = 0;
    while True {
        began = time.monotonic();
        text = "";
        ended = ByEnd.ANSWERED;
        for event in worker().work(task) {
            if event.kind == ByEventKind.DONE {
                text = event.text;
                ended = event.ended;
                continue;
            }
            used = event.usage;
            if used is not None {
                used.seconds = time.monotonic() - began;
                spent(used);
            }
            self.saw(event);
            if live or used is not None {
                yield event;
            }
        }
        if ended == ByEnd.STOPPED {
            yield halted(call.name, text, live);
            return;
        }
        if live {
            yield ByEvent(kind=ByEventKind.DONE, text=text, ended=ended);
            return;
        }
        try {
            if ended == ByEnd.CUT {
                raise ValueError("the agent ran out of room before it finished");
            }
            value: any = last_json(text);
            result: any = call.decode(value) if call.decode is not None else value;
            self.check(result);
            yield ByEvent(kind=ByEventKind.DONE, text=text, ended=ended, value=result);
            return;
        } except (ValueError, CodecError) as e {
            why = str(e);
        }
        tries += 1;
        if tries > self.max_output_retries {
            raise misfit(call.name, "agent", why, text[-300:]);
        }
        task.prompt = "That didn't fit: " + why + ". Reply with only the JSON.";
        task.files = [];
    }
}

impl Agent.give(call: ByCall, name: str, raw: str) -> tuple[str, bool, list[Part]] {
    for t in self.tools {
        if t.name != name {
            continue;
        }
        (part, gave) = run_tool(&t, "", raw);
        if gave is None {
            return (part.text, part.failed, []);
        }
        had = len(call.files);
        value = call.shows(gave);
        fresh = list(call.files.keys())[had:];
        return (
            value if isinstance(value, str) else json.dumps(value),
            False,
            shown_files(call, worker().reads(self.spec), fresh),
        );
    }
    return ("no such tool", True, []);
}

impl Agent.invoke(call: ByCall) -> any {
    for event in self.answer(call, False) {
        if event.kind == ByEventKind.DONE {
            return event.value;
        }
    }
    raise ByError(call.name + ": the agent gave no answer");
}

impl Agent.stream(call: ByCall) -> Iterator[ByEvent] {
    return self.answer(call, True);
}

impl Agent.connect {
    (id, running) = begun(self.key);
    try {
        worker().connect(self.task(type(self).__name__, running));
    } finally {
        over(id);
    }
}

impl Agent.session_id -> str {
    got = worker().session_of(self.key);
    return got if got != "" else self.session;
}

impl Agent.models -> list[tuple[str, str]] {
    return worker().models(self.key);
}

impl Agent.sign_in(by_key: bool = False) -> bool {
    return worker().sign_in(self.spec, by_key);
}

impl Agent.stop {
    Handle(self.key).stop();
}

impl Agent.tell(text: str) -> bool {
    return Handle(self.key).tell(text);
}

impl Agent.reset {
    worker().forget(self.key);
    self.session = "";
}

impl Agent.close {
    worker().close(self.spec);
}
