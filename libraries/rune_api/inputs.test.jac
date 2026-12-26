import from .widgets { time_wheel_text }
import from native_runtime {
    NativeRoot,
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

obj Model {
    has value: str,
        writes: int = 0;

    def binding -> Binding[str] {
        return Binding[str](
            get=lambda -> str { return self.value; },
            put=lambda (text: str) {
                self.value = text;
                self.writes += 1;
            },
        );
    }
}

def frame_hooks(ui: NativeRoot) -> WindowHooks {
    return WindowHooks(ui=ui, frame=component(ui, "box", "a"));
}

test "a bound password follows the model and writes what was typed" {
    model = Model("old");
    ui = native_root();
    token = begin_view(ui);
    field = bound_password(frame_hooks(ui), "secret", model.binding());
    assert password_text(field.state) == "old";
    submit_view(ui, token);
    commit_view(ui, token);
    set_password(field.state, "typed");
    typed = field.on_change;
    typed();
    assert model.value == "typed" and model.writes == 1;
    model.value = "reset";

    token = begin_view(ui);
    field = bound_password(frame_hooks(ui), "secret", model.binding());
    assert password_text(field.state) == "reset";
    submit_view(ui, token);
    commit_view(ui, token);
}

test "a rejected write leaves the draft in the control" {
    ui = native_root();
    fixed = Binding[str](get=lambda -> str { return "12"; }, put=lambda (text: str) {});
    token = begin_view(ui);
    pad = bound_pad(frame_hooks(ui), "pin", fixed);
    submit_view(ui, token);
    commit_view(ui, token);
    set_pad(pad.state, "123");
    typed = pad.on_change;
    typed();

    token = begin_view(ui);
    pad = bound_pad(frame_hooks(ui), "pin", fixed);
    assert pad_value(pad.state) == "123";
    submit_view(ui, token);
    commit_view(ui, token);
}

obj Typed {
    has day: CalendarDate | None = None,
        clock: ClockTime = ClockTime(hour=0, minute=0),
        color: HexColor = HexColor(code="#000"),
        chord: KeyChord | None = None,
        writes: int = 0;

    def days -> Binding[CalendarDate | None] {
        return Binding[CalendarDate | None](
            get=lambda -> CalendarDate | None { return self.day; },
            put=lambda (value: CalendarDate | None) {
                self.day = value;
                self.writes += 1;
            },
        );
    }

    def clocks -> Binding[ClockTime] {
        return Binding[ClockTime](
            get=lambda -> ClockTime { return self.clock; },
            put=lambda (value: ClockTime) {
                self.clock = value;
                self.writes += 1;
            },
        );
    }

    def colors -> Binding[HexColor] {
        return Binding[HexColor](
            get=lambda -> HexColor { return self.color; },
            put=lambda (value: HexColor) { self.color = value; },
        );
    }

    def chords -> Binding[KeyChord | None] {
        return Binding[KeyChord | None](
            get=lambda -> KeyChord | None { return self.chord; },
            put=lambda (value: KeyChord | None) { self.chord = value; },
        );
    }
}

test "clearing temporal drafts commits an empty model only once" {
    model = Typed(day=parse_date("2024-02-29"));
    times: list[ClockTime | None] = [parse_time("08:30")];
    ui = native_root();
    token = begin_view(ui);
    me = frame_hooks(ui);
    day = bound_date(me, "day", model.days());
    clock = bound_time(
        me,
        "time",
        Binding[ClockTime | None](
            get=lambda -> ClockTime | None { return times[-1]; },
            put=lambda (value: ClockTime | None) { times.append(value); },
        ),
    );
    submit_view(ui, token);
    commit_view(ui, token);
    assert set_date(day.state, "") and set_time(clock.state, "");
    finish_date = day.on_commit;
    finish_time = clock.on_commit;
    finish_date();
    finish_time();
    finish_date();
    finish_time();
    assert model.day is None and model.writes == 1;
    assert len(times) == 2 and times[-1] is None;
}

test "a bound picker and time wheel show a value the model changed" {
    model = Typed(
        day=CalendarDate(year=2024, month=3, day=5), clock=ClockTime(hour=8, minute=30)
    );
    ui = native_root();
    token = begin_view(ui);
    me = frame_hooks(ui);
    assert picker_text(bound_picker(me, "day", model.days()).state) == "2024-03-05";
    wheel = bound_time_wheel(me, "clock", model.clocks());
    assert time_wheel_text(wheel.state) == "08:30";
    submit_view(ui, token);
    commit_view(ui, token);
    model.day = CalendarDate(year=2025, month=1, day=2);
    model.clock = ClockTime(hour=17, minute=45);

    token = begin_view(ui);
    me = frame_hooks(ui);
    assert picker_text(bound_picker(me, "day", model.days()).state) == "2025-01-02";
    wheel = bound_time_wheel(me, "clock", model.clocks());
    assert time_wheel_text(wheel.state) == "17:45";
    submit_view(ui, token);
    commit_view(ui, token);
    assert model.writes == 0;
}

test "a colour and a shortcut write typed values, and clearing a chord writes none" {
    model = Typed(color=HexColor(code="#ABC"), chord=KeyChord(chord="ctrl+k"));
    ui = native_root();
    token = begin_view(ui);
    me = frame_hooks(ui);
    picked = bound_color(me, "tint", model.colors()).on_change;
    recorded = bound_shortcut(me, "key", model.chords()).on_change;
    submit_view(ui, token);
    commit_view(ui, token);
    assert model.color.code == "#aabbcc";
    picked("#102030");
    assert model.color.code == "#102030";
    recorded("");
    assert model.chord is None;
}

test "impossible values are refused instead of replaced" {
    refused = 0;
    for text in ["2023-02-29", "2024-13-01", "2024-3"] {
        try {
            parse_date(text);
        } except ValueError {
            refused += 1;
        }
    }
    try {
        parse_time("24:00");
    } except ValueError {
        refused += 1;
    }
    try {
        HexColor(code="#12345g");
    } except ValueError {
        refused += 1;
    }
    try {
        KeyChord(chord="ctrl+");
    } except ValueError {
        refused += 1;
    }
    try {
        parse_range("2024-03-05/2024-03-01");
    } except ValueError {
        refused += 1;
    }
    assert refused == 7;
    assert parse_date("2024-02-29").format() == "2024-02-29";
}

test "a grid edit replaces one cell and leaves the given rows alone" {
    columns = [GridColumn(id="name", title="N"), GridColumn(id="age", title="A")];
    rows = [TableRow(id="1", cells=["ada"]), TableRow(id="2", cells=["bo", "4"])];
    changed = with_cell(columns, rows, "1", "age", "36");
    assert changed[0].cells == ["ada", "36"];
    assert changed[1].cells == ["bo", "4"];
    assert rows[0].cells == ["ada"];
    assert with_cell(columns, rows, "1", "gone", "x")[0].cells == ["ada"];
}
