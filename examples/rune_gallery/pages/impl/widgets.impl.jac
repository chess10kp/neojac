impl widgets_page -> View {
    with use("widgets") as me {
        section = me.state("section", 0);
        shown = section.read();
        sections: list[View] = [
            display_section(me) if shown == 0 else Column(children=[]),
            choice_section(me) if shown == 1 else Column(children=[]),
            slider_section(me) if shown == 2 else Column(children=[]),
            picker_section(me) if shown == 3 else Column(children=[]),
            wheel_section(me) if shown == 4 else Column(children=[]),
            strip_section(me) if shown == 5 else Column(children=[]),
        ];
        return Tabs(
            ["Display", "Choices", "Sliders", "Pickers", "Wheels", "Documents"],
            shown,
            lambda (at: int) { section.write(at); },
            sections,
            id="sections",
            style=page,
        );
    }
}

impl display_section(me: WindowHooks) -> View {
    count = me.state("count", 0);
    closed = me.state("closed", False);
    number = count.read();
    notes: list[View] = [];
    if not closed.read() {
        notes.append(
            Callout(
                "Heads up",
                description="This note can be closed.",
                variant="warning",
                children=Text("It holds views too."),
                on_close=lambda { closed.write(True); },
            ),
        );
    }
    return Column(
        children=[
            Row(
                children=[
                    Badge("stable", variant="success"),
                    Badge("beta", variant="accent", icon="sparkle"),
                    <KitBadge label="generated" id="generated-badge" />,
                    Keybind("Ctrl K", id="keys"),
                    Icon("star-filled", size=20.0, id="star"),
                    SvgIcon("square", square, size=20.0, id="square"),
                ],
                style=line,
            ),
            Row(children=[Divider()], id="rule"),
            Column(children=notes),
            Progress(value=0.25, label="Upload", show_value=True, id="upload"),
            Row(
                children=[
                    ProgressCircle(0.5, label="Half", id="circle"),
                    Spinner(id="spinner"),
                    Loader(id="loader"),
                    Skeleton(width=160.0, height=12.0, lines=2, id="skeleton"),
                ],
                style=line,
            ),
            Row(
                children=[
                    RollingText(f"count {number}", id="counter"),
                    Button(
                        "Bump", on_press=lambda { count.write(number + 1); }, id="bump"
                    ),
                    KitTooltip(
                        id="count-tip",
                        configure=lambda (tip: Tooltip) -> Tooltip {
                            return tip.trigger(rune_text("Info")).label(
                                "Counter updated"
                            ).open(number > 0);
                        },
                    ),
                ],
                style=line,
            ),
            <Note source="Press Bump to update the counter." id="counter-note" />,
        ],
        style=page,
    );
}

impl fruit_data -> ComboData {
    data = ComboData.new();
    data.add("apple", "Apple", "Crisp", False);
    data.add("banana", "Banana", "Sweet", False);
    data.add("cherry", "Cherry", "Tart", False);
    return data;
}

impl choice_section(me: WindowHooks) -> View {
    agree = me.state("agree", False);
    wifi = me.state("wifi", False);
    bold = me.state("bold", False);
    size = me.state("size", 0);
    view = me.state("view", 0);
    name = me.text_box("name");
    typed = me.state("typed", "");
    fruits = combobox_state(me, "basket");
    basket = me.list_state("basket", "", ["apple"]);
    chosen = basket.read();
    return Column(
        children=[
            Checkbox(
                "I agree",
                agree.read(),
                lambda (on: bool) {
                    agree.write(on);
                    print(f"agree {on}");
                },
                description="Needed to continue",
                id="agree",
            ),
            Switch(
                "Wi-Fi",
                wifi.read(),
                lambda (on: bool) {
                    wifi.write(on);
                    print(f"wifi {on}");
                },
                id="wifi",
            ),
            Toggle(
                "Bold",
                bold.read(),
                lambda (on: bool) {
                    bold.write(on);
                    print(f"bold {on}");
                },
                id="bold",
            ),
            RadioGroup(
                ["Small", "Medium", "Large"],
                size.read(),
                lambda (at: int) {
                    size.write(at);
                    print(f"size {at}");
                },
                id="size",
                label="Size",
                horizontal=True,
            ),
            SegmentedControl(
                ["List", "Grid"],
                view.read(),
                lambda (at: int) {
                    view.write(at);
                    print(f"view {at}");
                },
                id="view",
                label="Layout",
            ),
            Row(
                children=[
                    IconButton("plus", "Add item", lambda { print("add"); }, id="add"),
                    Link("Read the docs", lambda { print("docs"); }, id="docs"),
                ],
                style=line,
            ),
            Field(
                "Name",
                TextBox(
                    name,
                    "Your name",
                    id="name",
                    on_change=lambda { typed.write(text_of(name)); },
                ),
                error="A name is required" if typed.read() == "" else "",
                suffix="Shown to others",
            ),
            <KitHeadlessCombobox
                state={fruits}
                options={fruit_data}
                id="basket"
                selected={chosen}
                on_choose={lambda (picked: str) -> int {
                    kept = [other for other in chosen if other != picked];
                    if len(kept) == len(chosen) {
                        kept.append(picked);
                    }
                    basket.write(kept);
                    print("basket " + " ".join(kept));
                    return 1;
                }}
                render_option={lambda (st) { return Row(children=[Text(str(st.option.label)), <KitBadge label={str(st.option.detail)} />], style=line); }}
                render_chip={lambda (st) { return <KitBadge label={str(st.label) + " picked"} />; }}
                configure={lambda (combo: ErasedCombobox) -> ErasedCombobox { return combo.multiple(True); }}
            />,
        ],
        style=page,
    );
}

impl slider_section(me: WindowHooks) -> View {
    volume = me.state("volume", 20.0);
    low = me.state("low", 20.0);
    high = me.state("high", 80.0);
    loud = int(volume.read());
    from_price = int(low.read());
    to_price = int(high.read());
    return Column(
        children=[
            Slider(
                volume.read(),
                lambda (now: float) { volume.write(now); },
                id="volume",
                label="Volume",
                maximum=100.0,
                step=10.0,
            ),
            Text(f"volume {loud}"),
            RangeSlider(
                low.read(),
                high.read(),
                lambda (first: float, last: float) {
                    low.write(first);
                    high.write(last);
                },
                id="price",
                label="Price",
                maximum=100.0,
                step=10.0,
            ),
            Text(f"price {from_price} to {to_price}"),
        ],
        style=page,
    );
}

impl picker_section(me: WindowHooks) -> View {
    color = color_state(me, "tint");
    code = me.state("code", "#3366ff");
    copy = copy_state(me, "link");
    wheel = wheel_state(me, "fruit");
    fruit = me.state("fruit", 0);
    return Row(
        children=[
            Column(
                children=[
                    ColorPicker(
                        color,
                        lambda (hex: str) {
                            code.write(hex);
                            print(f"color {hex}");
                        },
                        id="tint",
                        label="Tint",
                        swatches=["#ff0000", "#00ff00", "#0000ff"],
                    ),
                    Text(f"colour {code.read()}"),
                    Button(
                        "Reset colour",
                        on_press=lambda {
                            set_color(color, "#3366ff");
                            code.write(color_hex(color));
                        },
                        id="reset",
                    ),
                ],
                style=page,
            ),
            Column(
                children=[
                    CopyButton(
                        copy,
                        "https://jaseci.org",
                        id="copy",
                        label="Copy link",
                        seconds=1.5,
                        on_copy=lambda { print("copied"); },
                    ),
                    WheelPicker(
                        wheel,
                        ["Apple", "Banana", "Cherry", "Date"],
                        fruit.read(),
                        lambda (at: int) {
                            fruit.write(at);
                            print(f"fruit {at}");
                        },
                        id="fruit",
                        label="Fruit",
                    ),
                ],
                style=page,
            ),
        ],
        style=Style(gap=40.0),
    );
}

impl wheel_section(me: WindowHooks) -> View {
    date = date_wheel_state(me, "due", 2026, 3, 10);
    time = time_wheel_state(me, "alarm", 9, 30);
    due = me.state("due", date_wheel_text(date));
    alarm = me.state("alarm", time_wheel_text(time));
    return Row(
        children=[
            Column(
                children=[
                    DateWheel(
                        date,
                        lambda (now: str) {
                            due.write(now);
                            print(f"date {now}");
                        },
                        id="date",
                    ),
                    Text(f"due {due.read()}"),
                ],
                style=wheels,
            ),
            Column(
                children=[
                    TimeWheel(
                        time,
                        lambda (now: str) {
                            alarm.write(now);
                            print(f"time {now}");
                        },
                        id="time",
                    ),
                    Text(f"alarm {alarm.read()}"),
                ],
                style=wheels,
            ),
        ],
        style=Style(gap=40.0),
    );
}

impl strip_section(me: WindowHooks) -> View {
    order = me.list_state("order", "", ["a", "b", "c"]);
    active = me.state("active", "a");
    strip = tabs_state(me, "docs");
    names = order.read();
    return Column(
        children=[
            TabStrip(
                [DocTab(id=name, title=name + ".jac") for name in names],
                active.read(),
                strip,
                lambda (name: str) {
                    active.write(name);
                    print(f"select {name}");
                },
                lambda (name: str) {
                    order.write([other for other in names if other != name]);
                    print(f"close {name}");
                },
                lambda (start: int, to: int) {
                    moved = list(names);
                    moved.insert(to, moved.pop(start));
                    order.write(moved);
                    print(f"reorder {start} {to}");
                },
                id="docs",
            ),
            Text(f"open {active.read()}"),
            Text("order " + " ".join(names)),
        ],
        style=page,
    );
}
