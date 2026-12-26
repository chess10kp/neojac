import from native_runtime {
    native_root,
    begin_view,
    submit_view,
    commit_view,
    component,
}

obj Profile {
    has name: str = "ada",
        age: float | None = 36.0;
}

test "a bound text box writes to the model and keeps what is being typed" {
    profile = Profile();
    name = Binding[str](
        get=lambda -> str { return profile.name; },
        put=lambda (value: str) { profile.name = value.strip(); },
    );
    ui = native_root();
    token = begin_view(ui);
    me = WindowHooks(ui=ui, frame=component(ui, "box", "a"));
    draft = bound_text(me, "name", name);
    assert text_of(draft.box) == "ada";
    submit_view(ui, token);
    commit_view(ui, token);
    set_text(draft.box, "grace ");
    typed = draft.on_change;
    typed();
    assert profile.name == "grace";

    token = begin_view(ui);
    me = WindowHooks(ui=ui, frame=component(ui, "box", "a"));
    draft = bound_text(me, "name", name);
    assert text_of(draft.box) == "grace ";
    submit_view(ui, token);
    commit_view(ui, token);
    profile.name = "linus";

    token = begin_view(ui);
    me = WindowHooks(ui=ui, frame=component(ui, "box", "a"));
    draft = bound_text(me, "name", name);
    assert text_of(draft.box) == "linus";
    submit_view(ui, token);
    commit_view(ui, token);
}

test "a bound number field writes to the model and follows its changes" {
    profile = Profile();
    age = Binding[float | None](
        get=lambda -> float | None { return profile.age; },
        put=lambda (value: float | None) { profile.age = value; },
    );
    ui = native_root();
    token = begin_view(ui);
    me = WindowHooks(ui=ui, frame=component(ui, "box", "a"));
    field = bound_number(me, "age", age);
    assert number_value(field.state) == 36.0;
    submit_view(ui, token);
    commit_view(ui, token);
    set_number(field.state, 40.0);
    typed = field.on_change;
    typed();
    assert profile.age == 40.0;
    profile.age = None;

    token = begin_view(ui);
    me = WindowHooks(ui=ui, frame=component(ui, "box", "a"));
    field = bound_number(me, "age", age);
    assert number_value(field.state) is None;
    submit_view(ui, token);
    commit_view(ui, token);
}
