import from native_ui { native_root, begin_view, component, submit_view, commit_view }

def _mounted(ui: NativeRoot) -> Frame;
def _refusal(attempt: Callable[[], None]) -> str;

impl _mounted(ui: NativeRoot) -> Frame {
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    submit_view(ui, token);
    commit_view(ui, token);
    return frame;
}

impl _refusal(attempt: Callable[[], None]) -> str {
    try {
        attempt();
    } except Exception as error {
        return str(error);
    }
    return "";
}

test "a list cell keeps scalars of one type and copies what it is given" {
    ui = native_root();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    source = [1, 2];
    items = list_state(ui, frame, "xs", 0, source);
    source.append(3);
    assert items.read() == [1, 2];
    submit_view(ui, token);
    commit_view(ui, token);
    items.append(3);
    assert items.read() == [1, 2, 3];
    items.write([9]);
    assert items.read() == [9];
    assert _refusal(lambda { list_state(ui, frame, "ys", [1], [[1]]); })
        == "list requires scalar type";
}

test "a map cell keeps string keys and scalars of one type" {
    ui = native_root();
    token = begin_view(ui);
    frame = component(ui, "box", "a");
    items = map_state(ui, frame, "m", 0, {"a": 1});
    submit_view(ui, token);
    commit_view(ui, token);
    items.put("b", 2);
    assert items.read() == {"a": 1, "b": 2};
    items.write({"z": 5});
    assert items.read() == {"z": 5};
    view = items.read();
    view["q"] = 1;
    assert items.read() == {"z": 5};
}

test "a list cell cannot change its type between renders" {
    ui = native_root();
    first = begin_view(ui);
    frame = component(ui, "box", "a");
    list_state(ui, frame, "xs", 0, [1]);
    submit_view(ui, first);
    commit_view(ui, first);
    second = begin_view(ui);
    again = component(ui, "box", "a");
    assert _refusal(lambda { list_state(ui, again, "xs", "s", ["a"]); })
        == "changed list type";
}
