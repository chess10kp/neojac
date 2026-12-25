impl overlays_page -> View {
    with use("OverlaysPage") as me {
        open = me.state("open", "");
        fruit = me.state("fruit", "apple");
        wrap = me.state("wrap", False);
        active = me.state("active", "build");
        hovered = me.state("hovered", False);
        name = me.text_box("name");
        now = open.read();

        hide = lambda (what: str) {
            print(f"closed {what}");
            open.write("");
        };
        hover = lambda (what: str, inside: bool) {
            if inside {
                open.write(what);
            } elif open.read() == what {
                open.write("");
            }
        };
        say = lambda (line: str) {
            print(line);
            open.write("");
        };
        picked = lambda (item: str) {
            print(f"picked {item}");
            if item == "wrap" {
                wrap.write(not wrap.read());
            }
        };

        file_items: list[MenuEntry] = [
            MenuItem(id="new", label="New file", shortcut="Ctrl+N"),
            MenuItem(
                id="export", label="Export", items=[MenuItem(id="pdf", label="As PDF")]
            ),
            MenuSeparator(),
            MenuHeading(label="View"),
            MenuItem(id="wrap", label="Wrap lines", checked=wrap.read()),
            MenuItem(id="locked", label="Locked", disabled=True),
            MenuItem(id="delete", label="Delete file", danger=True),
        ];
        fruits = [
            Choice(id="apple", label="Apple", group="Tree"),
            Choice(id="banana", label="Banana", detail="Ripe", group="Plant"),
            Choice(id="cherry", label="Cherry", group="Plant", disabled=True),
        ];
        commands = [
            Choice(id="build", label="Build the app"),
            Choice(id="run", label="Run the app"),
        ];
        notices: list[Toast] = [];
        if now == "toast" {
            notices.append(
                Toast(id="saved", title="Draft saved", action="Undo", progress=0.5)
            );
        }

        bar = Menubar(
            "bar",
            [
                MenubarMenu(
                    id="bar-file",
                    label="File",
                    items=[MenuItem(id="save", label="Save all")],
                ),
                MenubarMenu(
                    id="bar-edit",
                    label="Edit",
                    items=[MenuItem(id="undo", label="Undo typing")],
                ),
            ],
            now if now.startswith("bar-") else "",
            lambda (menu: str) {
                print(f"bar {menu or 'closed'}");
                open.write(menu);
            },
            picked,
        );
        area = ContextMenu(
            "context",
            Column(
                children=[Text("Right-click here")],
                style=Style(padding=24.0),
                id="context-area",
            ),
            [
                MenuItem(id="copy", label="Copy line"),
                MenuItem(id="paste", label="Paste"),
            ],
            now == "context",
            lambda {
                print("opened context");
                open.write("context");
            },
            lambda { hide("context"); },
            picked,
        );
        menu = Menu(
            "file",
            Button(
                "File menu", on_press=lambda { open.write("file"); }, id="file-open"
            ),
            file_items,
            now == "file",
            lambda { hide("file"); },
            picked,
        );
        popover = Popover(
            "info",
            Button("Info", on_press=lambda { open.write("info"); }, id="info-open"),
            [
                Text("Popover body"),
                Button(
                    "Inside", on_press=lambda { print("inside"); }, id="info-inside"
                ),
            ],
            now == "info",
            lambda { hide("info"); },
            title="About",
            arrow=True,
        );
        tooltip = Tooltip(
            "tip",
            Button("Save", on_press=lambda { print("save"); }, id="tip-target"),
            "Saves your work",
            now == "tip",
            lambda (inside: bool) { hover("tip", inside); },
            lambda { hide("tip"); },
        );
        card = HoverCard(
            "card",
            Button("Profile", on_press=lambda { print("profile"); }, id="card-target"),
            Text("Ada Lovelace, analyst"),
            now == "card",
            lambda (inside: bool) { hover("card", inside); },
            lambda { hide("card"); },
            width=220.0,
        );
        select = Select(
            "fruit",
            "Fruit",
            fruits,
            fruit.read(),
            now == "fruit",
            lambda { open.write("" if now == "fruit" else "fruit"); },
            lambda { hide("fruit"); },
            lambda (value: str) {
                print(f"fruit {value}");
                fruit.write(value);
            },
            width=160.0,
        );
        completions = PopupList(
            "commands",
            "Commands",
            Button(
                "Commands",
                on_press=lambda { open.write("commands"); },
                id="commands-open",
            ),
            commands,
            now == "commands",
            active.read(),
            lambda (command: str) { active.write(command); },
            lambda (command: str) {
                print(f"command {command}");
                hide("commands");
            },
            lambda { hide("commands"); },
        );

        rename = Dialog(
            "rename",
            "Rename file",
            [TextBox(box=name, label="Name", id="name")],
            now == "rename",
            lambda { hide("rename"); },
            description="Give the file a new name.",
            footer=[
                Button(
                    "Rename",
                    on_press=lambda { say(f"renamed {text_of(name)}"); },
                    id="rename-save",
                ),
            ],
            width=420.0,
        );
        wipe = AlertDialog(
            "wipe",
            "Erase everything?",
            "This cannot be undone.",
            now == "wipe",
            lambda { say("confirmed"); },
            lambda { say("cancelled"); },
            confirm="Erase",
        );
        toasts = ToastRegion(
            notices,
            lambda (toast: str) { hide(toast); },
            on_action=lambda (toast: str) { say(f"undo {toast}"); },
        );
        drawer = Drawer(
            "nav",
            [
                Text("Drawer body"),
                Button("Home", on_press=lambda { print("home"); }, id="nav-home"),
            ],
            now == "nav",
            lambda { hide("nav"); },
            title="Navigation",
            width=280.0,
        );
        share = Sheet(
            "share",
            Text("Anyone with the link can read."),
            now == "share",
            lambda { hide("share"); },
            title="Share",
            footer=[
                Button(
                    "Copy link",
                    on_press=lambda { say("link copied"); },
                    id="share-copy",
                ),
            ],
        );
        tray = Sheet(
            "tray",
            Text("Tray body"),
            now == "tray",
            lambda { hide("tray"); },
            title="Tray",
            desktop="sheet",
        );

        return Column(
            children=[
                Row(children=[Text("Overlays")], id="overlays-title"),
                bar,
                Row(children=[menu, popover, tooltip], style=Style(gap=10.0)),
                Row(children=[card, select, completions], style=Style(gap=10.0)),
                Row(
                    children=[
                        Button(
                            "Rename",
                            on_press=lambda { open.write("rename"); },
                            id="rename-open",
                        ),
                        Button(
                            "Erase",
                            on_press=lambda { open.write("wipe"); },
                            id="wipe-open",
                        ),
                        Button(
                            "Notify",
                            on_press=lambda { open.write("toast"); },
                            id="notify",
                        ),
                        Button(
                            "Drawer",
                            on_press=lambda { open.write("nav"); },
                            id="nav-open",
                        ),
                        Button(
                            "Share",
                            on_press=lambda { open.write("share"); },
                            id="share-open",
                        ),
                        Button(
                            "Tray",
                            on_press=lambda { open.write("tray"); },
                            id="tray-open",
                        ),
                    ],
                    style=Style(gap=10.0),
                ),
                area,
                Text(f"active command {active.read()}"),
                rename,
                wipe,
                toasts,
                drawer,
                share,
                tray,
            ],
            style=Style(gap=14.0),
        );
    }
}
