impl kind_most(kinds: dict[str, int], ctype: str) -> int {
    for said in [ctype, ctype.split("/")[0] + "/*", "*/*"] {
        if said in kinds {
            return kinds[said];
        }
    }
    return -1;
}

impl shown_files(call: ByCall, reads: Reads, names: list[str]) -> list[Part] {
    parts: list[Part] = [];
    if len(names) == 0 {
        return parts;
    }
    if len(reads.kinds) == 0 {
        raise ByError(
            f"{call.name}: it shows the model {len(call.files)} "
            f"{'file' if len(call.files) == 1 else 'files'}, and the model's plugin "
            f"reads none",
        );
    }
    if reads.files > 0 and len(call.files) > reads.files {
        raise ByError(
            f"{call.name}: it shows the model {len(call.files)} files, and the model "
            f"reads {reads.files} at most in one request",
        );
    }
    total = 0;
    for (name, held) in call.files.items() {
        f: File = held;
        most = kind_most(reads.kinds, f.ctype);
        if most < 0 {
            raise ByError(
                f"{call.name}: {name} is {f.ctype}, which the model does not read: it "
                f"reads {', '.join(sorted(reads.kinds.keys()))}",
            );
        }
        if f.size > most {
            raise ByError(
                f"{call.name}: {name} is {f.size} bytes of {f.ctype}, and the model "
                f"reads {most} at most",
            );
        }
        total += f.size;
        if reads.most > 0 and total > reads.most {
            raise ByError(
                f"{call.name}: its files are more than the {reads.most} bytes the "
                f"model reads in one request",
            );
        }
    }
    for name in names {
        f: File = call.files[name];
        parts.append(Part(kind=PartKind.TEXT, text=name + ":"));
        parts.append(
            Part(kind=PartKind.MEDIA, name=name, data=f.read(), ctype=f.ctype)
        );
    }
    return parts;
}

impl tool_args(raw: str) -> any {
    if raw == "" {
        return {};
    }
    try {
        return json.loads(raw);
    } except json.JSONDecodeError {
        return None;
    }
}

impl run_tool(tool: &ByTool, call_id: str, raw: str) -> tuple[Part, Shown | None] {
    out = Part(kind=PartKind.TOOL_RESULT, id=call_id);
    given = tool_args(raw);
    if given is None {
        out.text = "the tool was not run: its arguments are not JSON";
        out.failed = True;
        return (out, None);
    }
    try {
        return (out, tool.call(given));
    } except Exception as e {
        out.text = "the tool failed: " + str(e);
        out.failed = True;
    }
    return (out, None);
}

impl last_json(text: str) -> any {
    said = text.strip();
    try {
        return json.loads(said);
    } except json.JSONDecodeError {}
    fence = said.rfind("```");
    if fence > 0 {
        start = said.rfind("```", 0, fence);
        if start >= 0 {
            inside = said[start + 3:fence];
            if inside.startswith("json") {
                inside = inside[4:];
            }
            try {
                return json.loads(inside.strip());
            } except json.JSONDecodeError {}
        }
    }
    reader = json.JSONDecoder();
    for i in range(len(said) - 1, -1, -1) {
        if said[i] == "{" or said[i] == "[" {
            try {
                (value, end) = reader.raw_decode(said, i);
                if said[end:].strip().strip("`").strip() == "" {
                    return value;
                }
            } except json.JSONDecodeError {}
        }
    }
    raise ValueError("no JSON at the end of the reply");
}

impl told_of(call: ByCall, before: str) -> str {
    said = call.doc;
    for k in call.arg_docs.keys() {
        said += "\n" + k + ": " + call.arg_docs[k];
    }
    return before + "\n\n" + said if before != "" else said;
}

impl offered(tools: list[ByTool]) -> list[OfferedTool] {
    return [
        OfferedTool(name=t.name, doc=t.doc, schema=t.schema, reads=not t.alone)
        for t in tools
    ];
}

impl halted(name: str, text: str, live: bool) -> ByEvent {
    if not live {
        raise ByError(name + ": it was stopped before it finished");
    }
    return ByEvent(kind=ByEventKind.DONE, text=text, ended=ByEnd.STOPPED);
}

impl begun(key: str) -> tuple[str, Running] {
    id = uuid.uuid4().hex;
    running = Running(key=key);
    with _running_lock {
        _running[id] = running;
    }
    return (id, running);
}

impl over(id: str) {
    with _running_lock {
        _running.pop(id);
    }
}

impl running_as(key: str) -> list[Running] {
    with _running_lock {
        return [r for r in _running.values() if r.key == key];
    }
}

impl on_usage(f: Callable[[ByUsage], None]) {
    _usage_hooks.append(f);
}

impl spent(used: ByUsage) {
    for hook in _usage_hooks {
        hook(used);
    }
}

impl Handle.stop {
    for running in running_as(self.key) {
        running.stopping.set();
    }
}

impl Handle.tell(text: str) -> bool {
    for running in running_as(self.key) {
        if running.tell(text) {
            return True;
        }
    }
    return False;
}

impl misfit(name: str, who: str, why: str, text: str) -> ByMisfit {
    out = ByMisfit(f"{name}: the {who}'s reply doesn't fit its result ({why}): {text}");
    out.why = why;
    return out;
}
