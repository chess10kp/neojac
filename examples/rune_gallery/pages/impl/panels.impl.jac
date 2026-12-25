impl panels_page -> View {
    with use("panels") as me {
        shown = me.state("section", "cards");
        tabs: list[View] = [];
        for name in sections {
            tabs.append(Button(name, lambda { shown.write(name); }, id="show:" + name));
        }
        current = shown.read();
        body = cards_section;
        if current == "charts" {
            body = charts_section;
        } elif current == "shell" {
            body = shell_section;
        } elif current == "splits" {
            body = splits_section;
        } elif current == "motion" {
            body = motion_section;
        } elif current == "graph" {
            body = graph_section;
        } elif current == "code" {
            body = code_section;
        }
        return Column(
            [
                Row(tabs, style=bar),
                Column([body()], style=Style(grow=1.0), id="section:" + current),
            ],
            style=Style(grow=1.0, gap=8.0),
            id="panels",
        );
    }
}

impl cards_section -> View {
    with use("panels-cards") as me {
        note = me.text_box("panel-note");
        said = me.state("said", "nothing yet");
        open = me.state("open", False);
        folded = me.state("folded", False);
        picked = me.state("picked", "none");
        entries: list[ListEntry] = [];
        for name in ["apple", "banana", "cherry"] {
            entries.append(
                ListEntry(
                    label=name,
                    on_select=lambda {
                        picked.write(name);
                        print("picked " + name);
                    },
                    selected=picked.read() == name,
                ),
            );
        }
        left = Column(
            [
                Card(
                    [TextBox(note, "Card note", id="card-note")],
                    id="card",
                    title="Card title",
                    description="A card holds any view",
                    actions=[
                        Button("Card action", lambda { said.write("card action"); }),
                    ],
                ),
                ListRow(
                    "Row title",
                    id="list-row",
                    description="Row description",
                    chevron=True,
                    on_press=lambda {
                        said.write("row pressed");
                        print("row pressed");
                    },
                ),
                Text(said.read()),
                KitList(entries, id="fruit", search=me.text_box("fruit-search")),
            ],
            style=half,
        );
        right = Column(
            [
                Accordion(
                    [
                        Section(
                            title="Install",
                            id="install",
                            body=Text("run the installer"),
                            open=open.read(),
                            on_toggle=lambda { open.write(not open.read()); },
                        ),
                        Section(
                            title="Usage",
                            id="usage",
                            body=Text("call run_app"),
                            open=False,
                            on_toggle=lambda { print("usage toggled"); },
                        ),
                    ],
                    id="accordion",
                ),
                Collapsible(
                    "Details",
                    folded.read(),
                    lambda { folded.write(not folded.read()); },
                    Text("hidden details"),
                    id="collapsible",
                ),
                DescriptionList(
                    [
                        Fact(label="Name", value="neojac"),
                        Fact(label="Commit", value="1428705a", mono=True),
                        Fact(label="Status", value=Text("passing")),
                    ],
                    id="facts",
                    dividers=True,
                ),
            ],
            style=half,
        );
        return Row([left, right], style=bar);
    }
}

impl charts_section -> View {
    with use("panels-charts") as me {
        bars = use_chart(me, "bars");
        lines = use_chart(me, "lines");
        zoom = use_zoom(me, "zoom");
        height = me.state("height", 40.0);
        ink = oklch(0.7, 0.15, 250.0);
        warm = oklch(0.75, 0.15, 60.0);
        light = oklch(0.95, 0.0, 0.0);
        left = Column(
            [
                BarChart(
                    [("mon", 3.0), ("tue", 5.0), ("wed", 2.0)],
                    bars,
                    id="bars",
                    name="Builds",
                    unit=" runs",
                ),
                LineChart(
                    ["q1", "q2", "q3"],
                    {"cpu": [1.0, 4.0, 2.0], "gpu": [2.0, 3.0, 5.0]},
                    lines,
                    id="lines",
                ),
                Button("Grow box", lambda { height.write(height.read() + 20.0); }),
                Canvas(
                    [
                        RectMark(
                            x=10.0,
                            y=10.0,
                            width=60.0,
                            height=height.read(),
                            color=ink,
                            radius=6.0,
                        ),
                        CircleMark(x=120.0, y=45.0, radius=25.0, color=warm),
                        PathMark(
                            points=[(160.0, 70.0), (200.0, 20.0), (240.0, 70.0)],
                            color=warm,
                            width=3.0,
                        ),
                        PathMark(
                            points=[(260.0, 70.0), (290.0, 20.0), (320.0, 70.0)],
                            color=ink,
                        ),
                        TextMark(
                            x=10.0,
                            y=100.0,
                            text=f"box {int(height.read())}",
                            color=light,
                        ),
                    ],
                    width=400.0,
                    height=130.0,
                    id="drawing",
                ),
            ],
            style=half,
        );
        right = Column(
            [
                Button("Zoom in", lambda { zoom_by(zoom, f32(2.0)); }),
                ZoomCanvas(
                    Column(
                        [Text("zoomable content")],
                        style=Style(width=200.0, height=100.0, fill=ink),
                        id="zoomed",
                    ),
                    zoom,
                    content_width=200.0,
                    content_height=100.0,
                    width=440.0,
                    height=240.0,
                    id="zoom-canvas",
                ),
            ],
            style=half,
        );
        return Row([left, right], style=bar);
    }
}

impl shell_section -> View {
    with use("panels-shell") as me {
        said = me.state("said", "idle");
        chosen = me.state("chosen", "inbox");
        chips: list[View] = [];
        for at in range(30) {
            chips.append(Button(f"chip {at}", lambda { said.write(f"chip {at}"); }));
        }
        lines: list[View] = [];
        for at in range(20) {
            lines.append(Text(f"line {at}"));
        }
        folders: list[View] = [];
        for name in ["inbox", "sent"] {
            folders.append(
                Button(name, lambda { chosen.write(name); }, id="folder:" + name)
            );
        }
        return Column(
            [
                WindowTitlebar(
                    id="titlebar",
                    title="Window title",
                    trailing=[Button("Help", lambda { said.write("help pressed"); })],
                    height=36.0,
                ),
                Toolbar(
                    id="toolbar",
                    title="Toolbar title",
                    leading=[Button("Back", lambda { said.write("back pressed"); })],
                    trailing=[Button("Save", lambda { said.write("save pressed"); })],
                ),
                Text(said.read()),
                Column(
                    [
                        Page(
                            Text("page body"),
                            id="subpage",
                            title="Page title",
                            trailing=[
                                Button(
                                    "Share", lambda { said.write("share pressed"); }
                                ),
                            ],
                        ),
                    ],
                    style=Style(height=110.0),
                ),
                Column(
                    [
                        MasterDetail(
                            Column(folders),
                            Text("showing " + chosen.read()),
                            id="master",
                            master_width=160.0,
                        ),
                    ],
                    style=Style(height=90.0),
                ),
                ScrollOverflow(chips, id="chips"),
                Column([ScrollArea(lines, id="area")], style=Style(height=100.0)),
            ],
            style=Style(gap=8.0),
        );
    }
}

impl splits_section -> View {
    with use("panels-splits") as me {
        ratio = me.state("ratio", 0.5);
        moves = me.state("moves", 0);
        side = use_pane(me, "side", 160.0);
        inspect = use_pane(me, "inspect", 160.0);
        dock = use_dock(
            me,
            "dock",
            [
                ("files", "", "right"),
                ("editor", "files", "right"),
                ("output", "editor", "bottom"),
            ],
        );
        panes: list[DockPane] = [];
        for name in ["files", "editor", "output"] {
            panes.append(
                DockPane(id=name, title=name + " pane", view=Text(name + " body"))
            );
        }
        return Column(
            [
                Column(
                    [
                        SplitPane(
                            Text("left half"),
                            Text("right half"),
                            ratio.read(),
                            lambda (share: float) {
                                ratio.write(share);
                                print("split moved");
                            },
                            id="split",
                        ),
                    ],
                    style=Style(height=80.0),
                ),
                Column(
                    [
                        SplitView(
                            Text("main pane"),
                            id="views",
                            title="Split view",
                            sidebar=Text("sidebar pane"),
                            sidebar_state=side,
                            inspector=Text("inspector pane"),
                            inspector_state=inspect,
                        ),
                    ],
                    style=Style(height=160.0),
                ),
                Row(
                    [
                        Button(
                            "Maximize editor",
                            lambda {
                                dock_toggle_maximize(dock, "editor");
                                moves.write(moves.read() + 1);
                            },
                        ),
                        Text("layout " + str(dock_shape(dock).as_str())),
                    ],
                    style=bar,
                ),
                Column(
                    [
                        Dock(
                            panes,
                            dock,
                            id="dock",
                            on_change=lambda {
                                moves.write(moves.read() + 1);
                                print("dock changed");
                            },
                        ),
                    ],
                    style=Style(height=240.0),
                ),
                Column(
                    [DockPreview("left", Text("drop here"), id="preview")],
                    style=Style(height=50.0, width=200.0),
                ),
            ],
            style=Style(gap=8.0),
        );
    }
}

impl motion_section -> View {
    with use("panels-motion") as me {
        nav = use_nav(me, "nav", "home");
        order = me.list_state("order", "", ["alpha", "beta", "gamma"]);
        held = use_sortable(me, "sort");
        swipes = use_swipes(me, "swipes");
        said = me.state("said", "idle");
        items: list[SortItem] = [];
        for name in order.read() {
            items.append(
                SortItem(
                    id=name,
                    label=name,
                    view=Column([Text(name)], style=Style(padding=8.0)),
                ),
            );
        }
        pages = [
            NavPage(
                id="home",
                title="Home",
                view=Button(
                    "Open settings",
                    lambda {
                        nav_push(nav, "settings");
                        said.write("pushed");
                    },
                ),
            ),
            NavPage(id="settings", title="Settings", view=Text("settings page")),
        ];
        return Row(
            [
                Column(
                    [
                        Column(
                            [
                                NavigationStack(
                                    pages,
                                    nav,
                                    id="stack",
                                    on_pop=lambda (page: str) {
                                        said.write("popped " + page);
                                        print("popped " + page);
                                    },
                                ),
                            ],
                            style=Style(height=260.0),
                        ),
                        Text(said.read()),
                    ],
                    style=half,
                ),
                Column(
                    [
                        SortableList(
                            items,
                            held,
                            lambda (name: str, from_at: int, to_at: int) {
                                now = [each for each in order.read() if each != name];
                                now.insert(to_at, name);
                                order.write(now);
                                print(f"moved {name} {from_at} {to_at}");
                            },
                            id="sort",
                        ),
                        Text("order " + " ".join(order.read())),
                        SwipeRow(
                            Column(
                                [Text("swipe or right-click me")],
                                style=Style(padding=12.0),
                            ),
                            [
                                SwipeButton(
                                    id="pin",
                                    label="Pin",
                                    leading=True,
                                    on_press=lambda {
                                        said.write("pinned");
                                        print("pinned");
                                    },
                                ),
                                SwipeButton(
                                    id="delete",
                                    label="Delete",
                                    danger=True,
                                    on_press=lambda {
                                        said.write("deleted");
                                        print("deleted");
                                    },
                                ),
                            ],
                            swipes,
                            id="swipe",
                        ),
                    ],
                    style=half,
                ),
            ],
            style=bar,
        );
    }
}

impl build_graph(net: StateId) {
    graph_node(net, "load", "Load", "read file", f32(40.0), f32(40.0));
    graph_node(net, "save", "Save", "write file", f32(360.0), f32(120.0));
    graph_port(net, "load", "out", "data", True);
    graph_port(net, "save", "in", "data", False);
    graph_edge(net, "wire", "load", "out", "save", "in");
}

impl build_timeline(timeline: StateId) {
    timeline_track(timeline, "video", "Video");
    timeline_track(timeline, "audio", "Audio");
    timeline_clip(timeline, "intro", "video", "Intro", 0, 72);
    timeline_clip(timeline, "music", "audio", "Music", 24, 120);
}

impl graph_section -> View {
    with use("panels-graph") as me {
        net = use_graph(me, "graph", build_graph);
        timeline = use_timeline(me, "timeline", build_timeline);
        seen = me.state("seen", 0);
        chosen = str(graph_selected(net).as_str());
        return Column(
            [
                Text(f"edges {graph_edge_count(net)} selected {chosen}"),
                NodeGraph(
                    net,
                    width=900.0,
                    height=280.0,
                    id="graph",
                    on_change=lambda (kind: str) {
                        seen.write(seen.read() + 1);
                        print("graph " + kind);
                    },
                ),
                Button(
                    "Seek",
                    lambda {
                        timeline_seek(timeline, 48);
                        seen.write(seen.read() + 1);
                    },
                ),
                Text(
                    f"playhead {timeline_playhead(timeline)} intro at "
                    f"{timeline_clip_start(timeline, 'intro')}",
                ),
                Timeline(
                    timeline,
                    width=900.0,
                    height=200.0,
                    id="timeline",
                    on_change=lambda (kind: str) {
                        seen.write(seen.read() + 1);
                        print("timeline " + kind);
                    },
                ),
            ],
            style=Style(gap=8.0),
        );
    }
}

impl code_section -> View {
    with use("panels-code") as me {
        log = use_log(me, "log", 100);
        short = use_log(me, "short", 100);
        line = me.state("line", 1);
        count = me.state("count", 0);
        if log_line_count(short) == 0 {
            log_push(short, "\x1b[31merror\x1b[0m plain block\n");
        }
        return Column(
            [
                Row(
                    [
                        Column(
                            [
                                LineNumberGutter(
                                    code,
                                    id="gutter",
                                    on_press=lambda (at: int) {
                                        line.write(at);
                                        print(f"gutter {at}");
                                    },
                                ),
                            ],
                            style=Style(width=60.0),
                        ),
                        Text(f"active line {line.read()}"),
                    ],
                    style=bar,
                ),
                Button(
                    "Append log",
                    lambda {
                        count.write(count.read() + 1);
                        log_push(log, f"\x1b[32mok\x1b[0m step {count.read()}\n");
                    },
                ),
                Column(
                    [LogView(log, 120.0, id="log", line_numbers=True)],
                    style=Style(height=130.0),
                ),
                LogView(short, 60.0, id="short-log", virtual_rows=False),
            ],
            style=Style(gap=8.0),
        );
    }
}
