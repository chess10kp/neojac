impl read_lines(inp: int, inbox: SimpleQueue[tuple[str, str]]) {
    try {
        with os.fdopen(inp, "r", encoding="utf-8", errors="replace") as said {
            for line in said {
                text = line.strip();
                if text != "" {
                    inbox.put((WIRE_SAID, text));
                }
            }
        }
    } except (OSError, ValueError) {}
    inbox.put((WIRE_ENDED, ""));
}

impl permitted(options: any, allow: bool) -> dict[str, any] {
    offered: list[any] = options if isinstance(options, list) else [];
    kinds = ["allow_once", "allow_always"]
        if allow
        else ["reject_once", "reject_always"];
    for kind in kinds {
        for o in offered {
            if isinstance(o, dict) and o.get("kind") == kind {
                return {
                    "outcome": {
                        "outcome": "selected",
                        "optionId": str(o.get("optionId", "")),
                    },
                };
            }
        }
    }
    return {"outcome": {"outcome": "cancelled"}};
}

impl Wire.start(command: list[str], env: dict[str, str], cwd: str) -> bool {
    if self.child is not None {
        self.stop();
    }
    (kept, self.errors) = tempfile.mkstemp(prefix="neojac-agent-", suffix=".log");
    try {
        child = subprocess.Popen(
            command,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=kept,
            env=env,
            cwd=cwd,
            start_new_session=True,
        );
    } except (OSError, ValueError) {
        return False;
    } finally {
        os.close(kept);
    }
    (asks, says) = (child.stdin, child.stdout);
    if asks is None or says is None {
        return False;
    }
    self.child = child;
    self.tree = tree_kept(child);
    self.attach(os.dup(says.fileno()), os.dup(asks.fileno()));
    says.close();
    asks.close();
    return True;
}

impl Wire.attach(inp: int, out: int) {
    self.out = out;
    self.ended = False;
    self.asked = 0;
    self.read = 0;
    threading.Thread(target=read_lines, args=(inp, self.inbox), daemon=True).start();
}

impl Wire.running -> bool {
    child = self.child;
    return child is not None and not self.ended and child.poll() is None;
}

impl Wire.put(msg: dict[str, any]) {
    if self.out < 0 or self.ended {
        return;
    }
    data = (json.dumps(msg) + "\n").encode("utf-8");
    done = 0;
    try {
        while done < len(data) {
            done += os.write(self.out, data[done:]);
        }
    } except OSError {
        self.ended = True;
    }
}

impl Wire.call(method: str, params: dict[str, any]) -> int {
    self.asked += 1;
    self.put({"jsonrpc": "2.0", "id": self.asked, "method": method, "params": params});
    return self.asked;
}

impl Wire.note(method: str, params: dict[str, any]) {
    self.put({"jsonrpc": "2.0", "method": method, "params": params});
}

impl Wire.answer(id: any, result: any) {
    self.put({"jsonrpc": "2.0", "id": id, "result": result});
}

impl Wire.refuse(id: any, code: int, said: str) {
    self.put({"jsonrpc": "2.0", "id": id, "error": {"code": code, "message": said}});
}

impl Wire.next(seconds: float | None) -> tuple[str, str] | None {
    try {
        if seconds is None {
            got = self.inbox.get();
        } elif seconds > 0.0 and not self.ended {
            got = self.inbox.get(timeout=seconds);
        } else {
            got = self.inbox.get_nowait();
        }
    } except Empty {
        return None;
    }
    if got[0] == WIRE_ENDED {
        self.ended = True;
    }
    return got;
}

impl Wire.take(seconds: float) -> dict[str, any] | None {
    patience = seconds;
    while True {
        got = self.next(patience);
        if got is None or got[0] == WIRE_ENDED {
            return None;
        }
        patience = 0.0;
        msg = message_of(got[1]);
        if msg is not None {
            return msg;
        }
    }
}

impl message_of(text: str) -> dict[str, any] | None {
    try {
        got: any = json.loads(text);
    } except ValueError {
        return None;
    }
    return got if isinstance(got, dict) else None;
}

impl Wire.said -> str {
    if self.errors == "" {
        return "";
    }
    try {
        with open(self.errors, errors="replace") as f {
            return f.read()[-ACP_SAID_KEPT:].strip();
        }
    } except OSError {
        return "";
    }
}

impl Wire.says -> str {
    if self.errors == "" {
        return "";
    }
    more = b"";
    try {
        with open(self.errors, "rb") as f {
            f.seek(self.read);
            more = f.read();
        }
    } except OSError {
        return "";
    }
    self.read += len(more);
    return more.decode("utf-8", "replace");
}

impl Wire.stop {
    child = self.child;
    if child is not None {
        tree_ended(child, self.tree);
    }
    if self.out >= 0 {
        os.close(self.out);
    }
    if self.errors != "" {
        try {
            os.remove(self.errors);
        } except OSError {}
    }
    self.child = None;
    self.tree = 0;
    self.out = -1;
    self.inbox = SimpleQueue[tuple[str, str]]();
    self.errors = "";
    self.ended = False;
}
