"""Snapshot isolation and hook ownership for scalar lists and string-keyed maps."""

import from native_ui {
    native_root,
    begin_view,
    component,
    submit_view,
    commit_view,
    abort_view,
    close_root,
    poll_view,
    ensure_ui,
}
import from native_collections {
    list_state,
    map_state,
    assign_list,
    assign_map,
    read_list,
    read_map,
    list_value,
    map_value,
}

def reject(action: Callable[[], None], why: str) {
    try {
        action();
    } except RuntimeError as err {
        ensure_ui(str(err) == why, str(err));
        return;
    }
    raise RuntimeError("expected rejection " + why);
}

with entry {
    ui = native_root();
    token = begin_view(ui);
    frame = component(ui, "Collection", "main");
    numbers = [1, 2];
    words = {"a": "x"};
    rows = list_state(ui, frame, "rows", 0, numbers);
    labels = map_state(ui, frame, "labels", "", words);
    numbers.append(99);
    words["a"] = "mutated";
    ensure_ui(read_list(rows) == [1, 2] and read_map(labels) == {"a": "x"}, "initial alias");
    submit_view(ui, token);
    commit_view(ui, token);
    numbers_copy: list[int] = read_list(rows);
    numbers_copy.append(100);
    labels_copy: dict[str, str] = read_map(labels);
    labels_copy["b"] = "leak";
    ensure_ui(read_list(rows) == [1, 2] and read_map(labels) == {"a": "x"}, "snapshot alias");
    ensure_ui(not ui.schedule.dirty, "read scheduled");
    assign_list(rows, numbers);
    assign_map(labels, words);
    numbers.append(101);
    words["a"] = "again";
    rows.append(3);
    labels.put("b", "y");
    ensure_ui(ui.schedule.dirty and ui.serial == 1, "recursive scheduling");
    render = lambda (revision: int) {
        next_frame = component(ui, "Collection", "main");
        current = list_state(ui, next_frame, "rows", 0, [0]);
        text = map_state(ui, next_frame, "labels", "", {"z": "z"});
        ensure_ui(read_list(current) == [1, 2, 99, 3], "list assignment");
        ensure_ui(read_map(text) == {"a": "mutated", "b": "y"}, "map assignment");
        reject(lambda { rows.append(4); }, "inactive write");
        reject(lambda { labels.put("q", "r"); }, "inactive write");
        submit_view(ui, revision);
        commit_view(ui, revision);
    };
    ensure_ui(poll_view(ui, render) == 2 and poll_view(ui, render) == 0, "batching");
    ensure_ui(not ui.schedule.dirty and read_list(rows) == [1, 2, 99, 3], "render mutation");
    token = begin_view(ui);
    frame = component(ui, "Collection", "main");
    reject(lambda { list_state(ui, frame, "rows", "", ["x"]); }, "changed list type");
    reject(lambda { map_state(ui, frame, "labels", 0, {"a": 1}); }, "changed map type");
    reject(lambda { submit_view(ui, token); }, "incomplete hook");
    abort_view(ui, token);
    token = begin_view(ui);
    frame = component(ui, "Collection", "main");
    wrong_kind = False;
    try {
        list_state(ui, frame, "labels", "", ["x"]);
    } except TypeError {
        wrong_kind = True;
    }
    ensure_ui(wrong_kind, "changed collection kind");
    new_frame = component(ui, "Collection", "candidate");
    discarded = list_state(ui, new_frame, "rows", 0, [0]);
    abort_view(ui, token);
    reject(lambda { discarded.append(5); }, "inactive write");
    token = begin_view(ui);
    submit_view(ui, token);
    commit_view(ui, token);
    reject(lambda { rows.append(4); }, "inactive write");
    reject(lambda { labels.put("q", "r"); }, "inactive write");
    token = begin_view(ui);
    frame = component(ui, "Collection", "main");
    empty_numbers: list[int] = [];
    empty_labels: dict[str, bool] = {};
    fresh_rows = list_state(ui, frame, "rows", 0, empty_numbers);
    fresh_labels = map_state(ui, frame, "labels", False, empty_labels);
    reject(lambda { list_state(ui, frame, "bad", [0], [[0]]); }, "list requires scalar type");
    reject(lambda { map_state(ui, frame, "bad2", [0], {"z": [0]}); }, "map requires scalar type");
    sample: any = 0;
    mixed: list[any] = [1, "bad"];
    mixed_map: dict[str, any] = {"a": 1, "b": "bad"};
    reject(lambda { list_value(sample, mixed); }, "invalid list item");
    reject(lambda { map_value(sample, mixed_map); }, "invalid map item");
    submit_view(ui, token);
    commit_view(ui, token);
    ensure_ui(read_list(fresh_rows) == [] and read_map(fresh_labels) == {}, "remount");
    fresh_rows.append(1);
    fresh_labels.put("x", True);
    ensure_ui(
        read_list(fresh_rows) == [1] and read_map(fresh_labels) == {"x": True}, "empty state"
    );
    close_root(ui);
    reject(lambda { fresh_rows.append(5); }, "inactive write");
    reject(lambda { fresh_labels.put("x", False); }, "inactive write");
    print("collection snapshots, batching and ownership passed");
}
