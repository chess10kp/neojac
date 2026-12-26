impl Door.say(code: int, body: str) {
    data = body.encode("utf-8");
    self.send_response(code);
    self.send_header("Content-Type", "application/json");
    self.send_header("Content-Length", str(len(data)));
    self.end_headers();
    self.wfile.write(data);
}

impl Door.log_message(format: str, *args: any) {}

impl Door.do_GET {
    self.say(405, "");
}

impl Door.do_POST {
    raw = self.rfile.read(int(self.headers.get("Content-Length") or "0"));
    key = str(self.headers.get("Authorization") or "").removeprefix("Bearer ");
    try {
        listed = tool_lists[key];
    } except KeyError {
        self.say(401, "");
        return;
    }
    try {
        msg: any = json.loads(raw);
    } except ValueError {
        self.say(400, "");
        return;
    }
    if not isinstance(msg, dict) {
        self.say(400, "");
    } elif "id" not in msg {
        self.say(202, "");
    } elif msg.get("method") == "tools/call" {
        self.run_tool(key, msg);
    } else {
        self.say(
            200, json.dumps({"jsonrpc": "2.0", "id": msg["id"], **served(listed, msg)})
        );
    }
}

impl Door.run_tool(key: str, msg: dict[str, any]) {
    p = msg.get("params") or {};
    self.send_response(200);
    self.send_header("Content-Type", "text/event-stream");
    self.send_header("Cache-Control", "no-cache");
    self.end_headers();
    beat = lambda {
        self.wfile.write(b": working\n\n");
        self.wfile.flush();
    };
    try {
        beat();
        got = tool_reply(key, str(p.get("name", "")), p.get("arguments") or {}, beat);
        reply = json.dumps({"jsonrpc": "2.0", "id": msg["id"], **json.loads(got)});
        self.wfile.write(f"event: message\ndata: {reply}\n\n".encode("utf-8"));
        self.wfile.flush();
    } except OSError {}
}

impl door_port -> int {
    with door_lock {
        if len(door) == 0 {
            up = SimpleQueue[int]();
            threading.Thread(target=serve_door, args=(up,), daemon=True).start();
            door.append(up.get());
        }
        return door[0];
    }
}

impl serve_door(up: SimpleQueue[int]) {
    server = ThreadingHTTPServer(("127.0.0.1", 0), Door);
    server.daemon_threads = True;
    up.put(int(server.server_address[1]));
    server.serve_forever();
}

impl served(listed: str, msg: dict[str, any]) -> dict[str, any] {
    how = str(msg.get("method", ""));
    p = msg.get("params") or {};
    if how == "initialize" {
        return {
            "result": {
                "protocolVersion": p.get("protocolVersion", "2025-06-18"),
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "program", "version": "1"},
            },
        };
    } elif how == "ping" {
        return {"result": {}};
    } elif how == "tools/list" {
        return {"result": {"tools": json.loads(listed)}};
    }
    return {"error": {"code": -32601, "message": "not offered: " + how}};
}

impl tool_reply(key: str, name: str, args: any, beat: Callable[[], None]) -> str {
    late = tool_result("the tool was not run: the program's task is over", True);
    room = held_at(tool_rooms, key);
    if room is None {
        return late;
    }
    ticket = secrets.token_hex(8);
    back = SimpleQueue[str]();
    tool_waits[ticket] = back;
    asks = {"name": name, "args": args, "ticket": ticket};
    room.put(json.dumps({"method": TOOL_ASKED, "params": asks}));
    try {
        while True {
            try {
                return back.get(timeout=2.0);
            } except Empty {
                if held_at(tool_rooms, key) is None {
                    return late;
                }
            }
            beat();
        }
    } finally {
        take_at(tool_waits, ticket);
    }
}

impl tool_result(text: str, failed: bool, parts: list[Part] = []) -> str {
    shown = blocks_of([Part(kind=PartKind.TEXT, text=text)] + parts);
    return json.dumps({"result": {"content": shown, "isError": failed}});
}

impl is_own(names: list[str], u: dict[str, any], by_title: bool) -> bool {
    given = u.get("rawInput");
    raw: dict[str, any] = given if isinstance(given, dict) else {};
    if "command" in raw {
        return False;
    }
    if raw.get("server") == "program" and raw.get("tool") in names {
        return True;
    }
    title = str(u.get("title", "")) if by_title else "";
    return str(u.get("name", "")) in ["mcp__program__" + n for n in names]
        or title in ["program_" + n for n in names];
}

impl offer_tools(tools: list[OfferedTool]) -> str {
    if len(tools) == 0 {
        return "";
    }
    key = secrets.token_hex(16);
    tool_lists[key] = json.dumps([
        {
            "name": t.name,
            "description": t.doc,
            "inputSchema": t.schema,
            "annotations": {"readOnlyHint": t.reads},
            "_meta": {"anthropic/alwaysLoad": True},
        }
        for t in tools
    ]);
    return key;
}

impl withdraw_tools(key: str) {
    take_at(tool_lists, key);
}

impl tool_servers(key: str) -> list[dict[str, any]] {
    if key == "" {
        return [];
    }
    return [
        {
            "type": "http",
            "name": "program",
            "url": f"http://127.0.0.1:{door_port()}/mcp",
            "headers": [{"name": "Authorization", "value": "Bearer " + key}],
        },
    ];
}

impl tool_done(ticket: str, text: str, failed: bool, parts: list[Part] = []) {
    back = held_at(tool_waits, ticket);
    if back is not None {
        back.put(tool_result(text, failed, parts));
    }
}
