import from native_ui { native_root, begin_view, component, submit_view, commit_view }

glob seen: list[str] = [];

def _enc(n: int) -> str;
def _dec(text: str) -> int;
def _fails(attempt: Callable[[], None]) -> bool;

impl _enc(n: int) -> str {
    return str(n);
}

impl _dec(text: str) -> int {
    return int(text);
}

impl _fails(attempt: Callable[[], None]) -> bool {
    try {
        attempt();
    } except Exception {
        return True;
    }
    return False;
}

test "a record cell encodes, decodes and updates through its codec" {
    ui = native_root();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    rec = record_state(ui, frame, "n", "count", 4, _enc, _dec);
    assert rec.read() == 4;
    assert _fails(lambda { rec.assign(5); });
    submit_view(ui, token);
    commit_view(ui, token);
    rec.assign(5);
    assert rec.read() == 5;
    rec.update(lambda (n: int) -> int { return n * 2; });
    assert rec.read() == 10;
}

test "a record cell refuses an empty schema and a changed schema" {
    ui = native_root();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    assert _fails(lambda { record_state(ui, frame, "n", "", 1, _enc, _dec); });
    record_state(ui, frame, "k", "one", 1, _enc, _dec);
    submit_view(ui, token);
    commit_view(ui, token);
    again = begin_view(ui);
    next = component(ui, "box", "a");
    assert _fails(lambda { record_state(ui, next, "k", "two", 1, _enc, _dec); });
}
