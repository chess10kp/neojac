impl total_of(limit: int) -> int {
    total = 0;
    for n in range(limit) {
        total += n;
    }
    return total;
}

impl declare_app_options {
    app_menu([
        ("Gallery", "gallery.hello", "Say hello", "cmd+shift+h"),
        ("Gallery", "", "", ""),
        ("Gallery", "gallery.again", "Again", ""),
    ]);
    global_shortcut("ctrl+shift+k", "ping");
    min_size(640.0, 480.0);
    tray("rune-gallery", [("tray.open", "Open gallery")], tooltip="Rune gallery");
}

impl listen_to_app(me: WindowHooks) {
    on_menu(me, lambda (id: str) { print("menu " + id); });
    on_shortcut(me, lambda (id: str) { print("shortcut " + id); });
    on_tray(me, lambda (id: str) { print("tray " + id); });
    on_open_url(me, lambda (url: str) { print("url " + url); });
    on_open_files(me, lambda (paths: list[str]) { print("files " + " ".join(paths)); });
    on_app_error(me, lambda (error: str) { print("error " + error); });
    on_app_key(
        me,
        lambda (key: KeyEvent) -> bool {
            name = key_name(key);
            if name != "Insert" {
                return False;
            }
            print("key " + name);
            return True;
        },
    );
}

impl Ticker -> View {
    with use("Ticker") as me {
        ticks = me.state("ticks", 0);
        every(me, "tick", 0.4, lambda { ticks.write(ticks.read() + 1); });
        me.effect(
            "life",
            [],
            lambda -> Callable[[], None] {
                return lambda { print("ticker stopped"); };
            },
        );
        return Text("ticking" if ticks.read() >= 2 else "starting");
    }
}

impl Commands(me: WindowHooks) -> View {
    field = me.text_box("field");
    return Column(
        [
            TextBox(field, "Focus me", id="shell-field"),
            Row(
                [
                    Button("Focus", lambda { focus("shell-field"); }, id="focus"),
                    Button("Blur", lambda { blur(); }, id="blur"),
                    Button(
                        "Field",
                        lambda { print("field " + text_of(field)); },
                        id="field",
                    ),
                    Button(
                        "Into view",
                        lambda { scroll_into_view("row-20"); },
                        id="into-view",
                    ),
                    Button("Top", lambda { scroll_to("shell-list"); }, id="top"),
                    Button(
                        "Bottom",
                        lambda { scroll_to_bottom("shell-list"); },
                        id="bottom",
                    ),
                ],
                style=tight,
            ),
            Row(
                [
                    Button("Title", lambda { set_title("Shell page"); }, id="title"),
                    Button("Resize", lambda { resize(900.0, 720.0); }, id="resize"),
                    Button("Restore", lambda { resize(1000.0, 720.0); }, id="restore"),
                    Button(
                        "Limits",
                        lambda { size_limits(640.0, 480.0, 1600.0, 1200.0); },
                        id="limits",
                    ),
                    Button("Minimize", lambda { minimize(); }, id="minimize"),
                    Button("Maximize", lambda { toggle_maximized(); }, id="maximize"),
                    Button("Full screen", lambda { set_full_screen(True); }, id="full"),
                    Button("Leave", lambda { toggle_full_screen(); }, id="leave-full"),
                ],
                style=tight,
            ),
            Row(
                [
                    Button("Copy", lambda { copy_text("copied by jac"); }, id="copy"),
                    Button(
                        "Paste",
                        lambda {
                            read_clipboard(
                                me, lambda (text: str) { print("clipboard " + text); }
                            );
                        },
                        id="paste",
                    ),
                    Button(
                        "Announce", lambda { announce("Saved", True); }, id="announce"
                    ),
                    Button(
                        "Link", lambda { open_url("https://example.com/"); }, id="link"
                    ),
                    Button(
                        "Bad link",
                        lambda { open_url("file:///etc/passwd"); },
                        id="bad-link",
                    ),
                    Button(
                        "Menu",
                        lambda {
                            popup_menu(
                                me,
                                [("alpha", "Alpha"), ("", ""), ("beta", "Beta")],
                                lambda (id: str) { print("picked " + id); },
                                anchor="popup",
                            );
                        },
                        id="popup",
                    ),
                ],
                style=tight,
            ),
            Column(
                [Row([Text("row " + str(n))], id="row-" + str(n)) for n in range(30)],
                style=panel,
                id="shell-list",
                scroll=True,
            ),
        ],
        style=tight,
    );
}

impl Dialogs(me: WindowHooks) -> View {
    chosen = lambda (kind: str) -> Callable[[list[str]], None] {
        return lambda (paths: list[str]) {
            print(kind + " [" + " ".join(paths) + "]");
        };
    };
    return Row(
        [
            Button(
                "Open",
                lambda {
                    open_files(
                        me,
                        chosen("open"),
                        title="Open files",
                        filters={"Text": ["txt", "md"]},
                    );
                },
                id="open",
            ),
            Button(
                "Save",
                lambda { save_file(me, chosen("save"), file_name="notes.txt"); },
                id="save",
            ),
            Button(
                "Folder", lambda { open_folder(me, chosen("folder")); }, id="folder"
            ),
        ],
        style=tight,
    );
}

impl shell_page -> View {
    with use("shell_page") as me {
        ticking = me.state("ticking", False);
        second = me.state("second", False);
        pings = me.state("pings", 0);
        rounds = me.state("rounds", 0);
        me.effect("options", [], lambda { declare_app_options(); });
        summed = me.state("summed", 0);
        failed = me.state("failed", False);
        listen_to_app(me);
        after(me, "welcome", 0.2, lambda { print("after"); });
        rounds_now = rounds.read();
        if rounds_now > 0 {
            limit = 1000 * rounds_now;
            use_background(
                me,
                "total",
                [rounds_now],
                lambda -> int { return total_of(limit); },
                lambda (total: any) {
                    print("hooked " + str(total));
                    summed.write(int(total));
                },
            );
        }
        parts: list[View] = [
            Commands(me),
            Dialogs(me),
            Row(
                [
                    Button(
                        "Ticker",
                        lambda { ticking.write(not ticking.read()); },
                        id="ticker",
                    ),
                    Button(
                        "Crunch",
                        lambda {
                            run_background(
                                me,
                                lambda -> int { return total_of(2000000); },
                                lambda (total: any) {
                                    print("crunched " + str(total));
                                    pings.write(100);
                                },
                            );
                        },
                        id="crunch",
                    ),
                    Button(
                        "Fail",
                        lambda {
                            run_background(
                                me,
                                lambda -> int { return int("seven"); },
                                lambda (total: any) { print("unreachable"); },
                                failed=lambda (error: Exception) {
                                    print("work failed");
                                    failed.write(True);
                                },
                            );
                        },
                        id="fail",
                    ),
                    Button(
                        "Hooked",
                        lambda { rounds.write(rounds.read() + 1); },
                        id="hooked",
                    ),
                    Button(
                        "Window",
                        lambda { second.write(not second.read()); },
                        id="window",
                    ),
                    Button("Front", lambda { focus_window("tools"); }, id="front"),
                    Button("Quit", lambda { quit_app(); }, id="quit"),
                ],
                style=tight,
            ),
            Text("pings " + str(pings.read())),
        ];
        if summed.read() > 0 {
            parts.append(Row([Text("hooked done")], id="hooked-done"));
        }
        if failed.read() {
            parts.append(Row([Text("failure reported")], id="fail-done"));
        }
        if ticking.read() {
            parts.append(Ticker());
        }
        if pings.read() >= 100 {
            parts.append(Row([Text("work done")], id="work-done"));
        }
        if second.read() {
            parts.append(
                Window(
                    "tools",
                    "Tools " + str(pings.read()),
                    [
                        Text("tools window"),
                        Button(
                            "Ping",
                            lambda {
                                pings.write(pings.read() + 1);
                                print("ping " + str(pings.read()));
                            },
                            id="tool-ping",
                        ),
                    ],
                    width=320.0,
                    height=200.0,
                    on_close=lambda {
                        print("tools closed");
                        second.write(False);
                    },
                ),
            );
        }
        return Column(parts, style=tight, id="shell-page", scroll=True);
    }
}
