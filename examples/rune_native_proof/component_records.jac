import from native_ui {
    native_root,
    begin_view,
    component,
    submit_view,
    abort_view,
    commit_view,
    close_root,
    ensure_ui,
}
import from native_records { record_state }

obj Draft {
    has text: str,
        changes: int;
}

def pack(draft: Draft) -> str {
    ensure_ui(draft.changes >= 0, "negative changes");
    return str(draft.changes) + ":" + draft.text;
}

def unpack(data: str) -> Draft {
    fields = data.split(":", 1);
    return Draft(fields[1], int(fields[0]));
}

def edit(draft: Draft) -> Draft {
    draft.text += "!";
    draft.changes += 1;
    return draft;
}

def forbidden(draft: Draft) -> Draft {
    raise RuntimeError("reducer should not run");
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
    frame = component(ui, "Editor", "a");
    initial = Draft("a:日", 0);
    draft = record_state(ui, frame, "draft", "doc1", initial, pack, unpack);
    initial.text = "alias";
    ensure_ui(draft.read().text == "a:日", "initial alias");
    submit_view(ui, token);
    commit_view(ui, token);
    copy = draft.read();
    copy.text = "ignored";
    reject(lambda { draft.assign(Draft("bad", -1)); }, "negative changes");
    ensure_ui(not ui.schedule.dirty and draft.read().text == "a:日", "silent mutation");
    draft.update(edit);
    draft.update(edit);
    ensure_ui(ui.schedule.dirty and draft.read().changes == 2, "batched edit");
    token = begin_view(ui);
    frame = component(ui, "Editor", "a");
    reject(
        lambda { record_state(ui, frame, "draft", "doc2", initial, pack, unpack); },
        "changed record schema",
    );
    reject(lambda { submit_view(ui, token); }, "incomplete hook");
    abort_view(ui, token);
    token = begin_view(ui);
    frame = component(ui, "Editor", "a");
    again = record_state(ui, frame, "draft", "doc1", initial, pack, unpack);
    ensure_ui(again.read().text == "a:日!!", "lost state");
    reject(lambda { again.update(edit); }, "inactive write");
    submit_view(ui, token);
    commit_view(ui, token);
    draft.assign(initial);
    initial.text = "mutated";
    ensure_ui(again.read().text == "alias", "assignment alias");
    close_root(ui);
    reject(lambda { again.assign(Draft("bad", -1)); }, "inactive write");
    reject(lambda { again.update(forbidden); }, "inactive write");
    reject(lambda { again.update(edit); }, "inactive write");
    print("record snapshots, reducers and lifetime passed");
}
