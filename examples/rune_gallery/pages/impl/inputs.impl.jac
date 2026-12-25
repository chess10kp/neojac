impl echo(id: str, content: str) -> View {
    return Column(Text(content), id=id);
}

impl TextFields -> View {
    with use("TextFields") as me {
        name = me.text_box("name");
        token = me.text_box("token");
        locked = me.text_box("locked", "locked");
        email = me.text_box("email");
        notes = me.text_box("notes");
        source = me.text_box("source");
        query = me.text_box("query");
        secret = password_state(me, "password");
        amount = number_state(me, "amount", 5.0);
        saved = me.state("saved", "nothing");
        found = me.state("found", 0);
        closed = me.state("closed", False);
        value = number_value(amount);

        left = Column(
            [
                TextBox(name, "Name", id="name", placeholder="Your name"),
                TextBox(token, "Token", id="token", secret=True),
                TextBox(locked, "Locked", id="locked", disabled=True, spellcheck=True),
                PasswordField(
                    secret,
                    "Password",
                    id="password",
                    on_submit=lambda { saved.write("password"); },
                ),
                TextField(
                    email,
                    "Email",
                    id="email",
                    help="Where to reach you",
                    error=(
                        "needs an @"
                            if text_of(email) and "@" not in text_of(email)
                            else ""
                    ),
                ),
                TextArea(
                    notes,
                    "Notes",
                    id="notes",
                    rows=3,
                    on_submit=lambda { saved.write("notes"); },
                    spellcheck=True,
                ),
                Column(
                    CodeEditor(
                        source, "Source", "source", language="python", spellcheck=True
                    ),
                    style=code_box,
                ),
                echo("echo:name", "name " + text_of(name)),
                echo("echo:locked", "locked " + text_of(locked)),
                echo("echo:token", "token " + text_of(token)),
                echo("echo:password", "password " + password_text(secret)),
                echo("echo:email", "email " + text_of(email)),
                echo("echo:notes", "notes " + repr(text_of(notes))),
                echo("echo:source", "source " + text_of(source)),
                echo("echo:saved", "saved " + str(saved.read())),
            ],
            style=half,
            id="left",
        );

        right: list[View] = [
            NumberField(
                amount,
                "Amount",
                id="amount",
                min=0.0,
                max=100.0,
                step=5.0,
                decimals=0,
                stepper=True,
                suffix="kg",
            ),
            echo("echo:amount", "amount " + str(value)),
            Row(
                [
                    Button(
                        "Reset",
                        lambda {
                            set_number(amount, 1.0);
                            set_password(secret, "reset");
                            set_text(name, "");
                        },
                        variant="danger",
                        icon="close",
                    ),
                    Button(
                        "Disabled",
                        lambda { saved.write("disabled"); },
                        variant="outline",
                        disabled=True,
                    ),
                    Button(
                        "Find",
                        lambda { closed.write(False); },
                        variant="contrast",
                        icon="search",
                    ),
                ],
                style=strip,
            ),
        ];
        if not closed.read() {
            total = text_of(source).count(text_of(query)) if text_of(query) else 0;
            right.append(
                FindBar(
                    query,
                    active=found.read() % total if total else -1,
                    total=total,
                    on_step=lambda (forward: bool) {
                        found.write(found.read() + (1 if forward else -1));
                    },
                    on_close=lambda { closed.write(True); },
                ),
            );
        }
        right.append(echo("echo:query", "query " + text_of(query)));
        right.append(echo("echo:found", "found " + str(found.read())));
        right.append(echo("echo:closed", "closed " + str(closed.read())));
        return Row(
            [left, Column(right, style=half, id="right")], style=split, id="fields"
        );
    }
}

impl Pickers -> View {
    with use("Pickers") as me {
        day = date_state(me, "day", "2026-03-10");
        at = time_state(me, "at", "09:30:00");
        due = date_time_state(me, "due", "2026-03-10T09:30:00");
        calendar = picker_state(me, "calendar", "2026-03-10");
        pin = pad_state(me, "pin");
        choice = combobox_state(me, "fruit");
        chord = shortcut_state(me, "chord", "ctrl+j");
        chosen = me.state("chosen", "apple");
        recorded = me.state("recorded", "none");
        done = me.state("done", "nothing");

        left: list[View] = [
            DateField(day, "Day", id="day"),
            echo("echo:day", "day " + date_text(day)),
            TimeField(at, "At", id="at"),
            echo("echo:at", "at " + time_text(at)),
            DateTimeField(due, "Due", id="due"),
            echo("echo:due", "due " + date_time_text(due)),
            Combobox(
                choice,
                "Fruit",
                fruit,
                lambda (id: str) { chosen.write(id); },
                current=chosen.read(),
                id="fruit",
            ),
            echo("echo:fruit", "fruit " + str(chosen.read())),
            echo("echo:searched", "searched " + combobox_query(choice)),
            ShortcutRecorder(
                chord,
                "Show window",
                id="chord",
                on_change=lambda (keys: str) { recorded.write(keys); },
            ),
            echo("echo:chord", "chord " + shortcut_text(chord)),
            echo("echo:recorded", "recorded " + str(recorded.read())),
            Button(
                "Set all",
                lambda {
                    set_date(day, "2027-01-02");
                    set_time(at, "23:45:00");
                    set_date_time(due, "2027-01-02T23:45:00");
                    set_shortcut(chord, "alt+p");
                    set_pad(pin, "99");
                },
            ),
        ];
        right: list[View] = [
            DatePicker(calendar, id="calendar"),
            echo("echo:picked", "picked " + picker_text(calendar)),
            NumberPad(
                pin,
                id="pin",
                max_len=4,
                action="OK",
                on_complete=lambda { done.write("complete"); },
                on_submit=lambda { done.write("submitted " + pad_value(pin)); },
            ),
            echo("echo:pin", "pin " + pad_value(pin)),
            echo("echo:done", "done " + str(done.read())),
        ];
        return Row(
            [
                Column(left, style=half, id="left"),
                Column(right, style=half, id="right"),
            ],
            style=split,
            id="pickers",
        );
    }
}

impl DataViews -> View {
    with use("DataViews") as me {
        table = table_state(me, "people", multi=True);
        tree = tree_state(me, "files");
        grid = grid_state(me, "stock");
        order = me.state("order", "");
        ascending = me.state("ascending", True);
        opened = me.state("opened", "none");
        leaf = me.state("leaf", "none");
        toggled = me.state("toggled", "none");
        counts = me.map_state("counts", 0, {"nails": 12, "screws": 7});
        cell = me.state("cell", "none");

        names = list(people.keys());
        column = str(order.read());
        if column == "name" {
            names = sorted(names, reverse=not ascending.read());
        } elif column == "age" {
            names = sorted(
                names,
                key=lambda (n: str) -> int { return people[n]; },
                reverse=not ascending.read(),
            );
        }
        rows = [TableRow(id=n, cells=[n, str(people[n])]) for n in names];
        stock = counts.read();
        goods = [TableRow(id=k, cells=[k, str(stock[k])]) for k in stock.keys()];

        left: list[View] = [
            Table(
                table,
                people_columns,
                rows,
                height=140.0,
                zebra=True,
                on_sort=lambda (column: str, up: bool) {
                    order.write(column);
                    ascending.write(up);
                },
                on_open=lambda (id: str) { opened.write(id); },
            ),
            echo("echo:selected", "selected " + ",".join(table_selected(table))),
            echo("echo:cursor", "cursor " + table_cursor(table)),
            echo("echo:order", "order " + table_sort_column(table)),
            echo("echo:opened", "opened " + str(opened.read())),
            Row(
                [
                    Button(
                        "Pick cy",
                        lambda {
                            table_clear_selection(table);
                            table_select(table, "cy");
                        },
                    ),
                    Button("Expand", lambda { tree_set_expanded(tree, "src", True); }),
                ],
                style=strip,
            ),
            Tree(
                tree,
                files,
                height=130.0,
                on_open=lambda (id: str) { leaf.write(id); },
                on_toggle=lambda (id: str, open: bool) {
                    toggled.write(id + " " + str(open));
                },
            ),
            echo("echo:tree", "tree " + ",".join(tree_selected(tree))),
            echo("echo:expanded", "expanded " + str(tree_is_expanded(tree, "src"))),
            echo("echo:toggled", "toggled " + str(toggled.read())),
            echo("echo:leaf", "leaf " + str(leaf.read())),
        ];
        right: list[View] = [
            EditableGrid(
                grid,
                stock_columns,
                goods,
                height=120.0,
                on_edit=lambda (row: str, column: str, value: str) {
                    if value.isdigit() {
                        counts.put(row, int(value));
                    }
                },
                on_select=lambda (row: str, column: str) {
                    cell.write(row + "." + column);
                },
            ),
            echo(
                "echo:stock",
                "stock " + ",".join([k + "=" + str(stock[k]) for k in stock.keys()]),
            ),
            echo("echo:cell", "cell " + str(cell.read())),
            echo("echo:editing", "editing " + str(grid_editing(grid))),
        ];
        return Row(
            [
                Column(left, style=half, id="left"),
                Column(right, style=half, id="right"),
            ],
            style=split,
            id="data",
        );
    }
}

impl inputs_page -> View {
    with use("inputs") as me {
        section = me.state("section", "fields");
        body = TextFields();
        if section.read() == "pickers" {
            body = Pickers();
        } elif section.read() == "data" {
            body = DataViews();
        }
        return Column(
            [
                Row(
                    [
                        Button(
                            "Fields",
                            lambda { section.write("fields"); },
                            id="section:fields",
                        ),
                        Button(
                            "Pickers",
                            lambda { section.write("pickers"); },
                            id="section:pickers",
                        ),
                        Button(
                            "Data", lambda { section.write("data"); }, id="section:data"
                        ),
                    ],
                    style=strip,
                ),
                Column([body], id="shown:" + section.read()),
            ],
            style=Style(grow=1.0, gap=8.0),
        );
    }
}
