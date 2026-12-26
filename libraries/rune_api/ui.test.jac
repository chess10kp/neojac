import from native_runtime {
    native_root,
    begin_view,
    submit_view,
    commit_view,
    mark_shown,
    close_root,
    on_wake,
}
import from stdjac { Source, Observation }

test "a hook's text box, list and map are made once and kept across renders" {
    ui = native_root();
    token = begin_view(ui);
    me = WindowHooks(ui=ui, frame=component(ui, "box", "a"));
    me.text_box("needle", "first");
    names = me.list_state("names", "", ["a"]);
    counts = me.map_state("counts", 0, {"a": 1});
    submit_view(ui, token);
    commit_view(ui, token);
    names.append("b");
    counts.put("b", 2);
    token = begin_view(ui);
    me = WindowHooks(ui=ui, frame=component(ui, "box", "a"));
    box = me.text_box("needle", "second");
    assert text_of(box) == "first";
    set_text(box, "typed");
    assert text_of(box) == "typed";
    assert me.list_state("names", "", []).read() == ["a", "b"];
    assert me.map_state("counts", 0, {}).read() == {"a": 1, "b": 2};
    submit_view(ui, token);
    commit_view(ui, token);
}

test "a component's id is scoped to the component that builds it" {
    ui = native_root();
    token = begin_view(ui);
    with Render(ui=ui, token=token, kit=Kit.neutral(True)) as render {
        with use("List", "left") as left {
            with use("Item", "a") as item {
                first = item.state("n", 1);
            }
        }
        with use("List", "right") as right {
            with use("Item", "a") as item {
                second = item.state("n", 2);
            }
        }
    }
    submit_view(ui, token);
    commit_view(ui, token);
    assert first.read() == 1 and second.read() == 2;
    assert render.parents == [];
}

test "use() is refused when no view is being rendered" {
    refused = "";
    try {
        use("Item", "a");
    } except RuntimeError as error {
        refused = str(error);
    }
    assert refused == "use() works only while run_app is rendering";
}

test "each window's lazy rows wake their own root until they are dropped" {
    left_source = Source();
    right_source = Source();
    left = native_root();
    right = native_root();
    woken: list[str] = [];
    on_wake(left, lambda { woken.append("left"); });
    on_wake(right, lambda { woken.append("right"); });
    for ui in [left, right] {
        token = begin_view(ui);
        submit_view(ui, token);
        commit_view(ui, token);
    }
    left_rows: dict[int, Observation] = {};
    right_rows: dict[int, Observation] = {};
    watched_row(
        left,
        left_rows,
        0,
        lambda -> El {
            left_source.read();
            return col();
        },
    );
    watched_row(
        right,
        right_rows,
        0,
        lambda -> El {
            right_source.read();
            return col();
        },
    );
    left_source.invalidate();
    assert woken == ["left"];
    drop_rows({1: [right_rows]});
    right_source.invalidate();
    assert woken == ["left"];
    assert right_source.watchers == {};
    assert len(left_source.watchers) == 1;
    drop_rows({1: [left_rows]});
}

test "a handler left over from a closed root does nothing" {
    ui = native_root();
    token = begin_view(ui);
    submit_view(ui, token);
    commit_view(ui, token);
    mark_shown(ui, token);
    ran: list[int] = [];
    close_root(ui);
    assert dispatch_event(
        ui,
        token,
        lambda -> int {
            ran.append(1);
            return 1;
        },
    )
        == 0;
    assert ran == [];
}
