impl buffer(path: str) -> EditorId {
    if path not in buffers {
        buffers[path] = text_box(saved[path]);
    }
    return buffers[path].clone();
}

impl changed(path: str) -> bool {
    return path in buffers and text_of(buffers[path]) != saved[path];
}

impl FileItem(path: str, label: str, look: Style, on_open: Callable[[str], None]) -> View {
    return <Pressable
        id={"file:" + path}
        style={look}
        on_press={lambda { on_open(path); }}
        children={[<Text content={label} />]}
    />;
}

impl Folder(name: str, on_open: Callable[[str], None]) -> View {
    me = use("Folder", name);
    open = me.state("open", True);
    mark = "- ";
    if not open.read() {
        mark = "+ ";
    }
    items: list[View] = [
        <Pressable
            id={"folder:" + name}
            style={leaf}
            on_press={lambda { write_cell(open, not open.read()); }}
            children={[<Text content={mark + name} />]}
        />,
    ];
    if open.read() {
        for path in saved {
            if path.startswith(name + "/") {
                items.append(
                    <FileItem
                        path={path}
                        label={path[len(name) + 1:]}
                        look={nested}
                        on_open={on_open}
                    />,
                );
            }
        }
    }
    return <Column children={items} />;
}

impl FindBar(path: str) -> View {
    me = use("FindBar");
    needle = me.text_box("needle");
    typed = text_of(needle);
    hits = "type to search";
    if typed != "" {
        hits = f"{len(text_of(buffer(path)).split(typed)) - 1} matches";
    }
    return <Row
        style={find_bar}
        children={[<Column style={find_field} children={[<TextBox box={needle} label="Find" id="find" />]} />, <Text content={hits} />]}
    />;
}

impl App -> View {
    me = use("App");
    active = me.state("active", "README.md");
    finding = me.state("finding", False);
    path = active.read();

    open_file = lambda (target: str) {
        if target not in tabs {
            tabs.append(target);
        }
        write_cell(active, target);
    };
    close_tab = lambda (target: str) {
        tabs.remove(target);
        if active.read() == target {
            next_tab = "";
            if len(tabs) > 0 {
                next_tab = tabs[len(tabs) - 1];
            }
            write_cell(active, next_tab);
        }
    };
    save = lambda {
        now = active.read();
        if now != "" {
            saved[now] = text_of(buffer(now));
            print(f"saved {now}: {len(saved[now])} characters");
        }
    };

    bar: list[View] = [];
    for name in tabs {
        look = tab;
        if name == path {
            look = front;
        }
        title = name;
        if changed(name) {
            title = name + " *";
        }
        bar.append(
            <Pressable
                id={"tab:" + name}
                style={look}
                on_press={chooser(open_file, name)}
                children={[<Text content={title} />]}
            />,
        );
        bar.append(
            <Pressable
                id={"close:" + name}
                style={closer}
                on_press={chooser(close_tab, name)}
                children={[<Text content="x" />]}
            />,
        );
    }
    bar.append(<Spacer />);
    bar.append(
        <Button
            text="Find"
            id="find-toggle"
            on_press={lambda { write_cell(finding, not finding.read()); }}
        />,
    );
    bar.append(<Button text="Save" id="save" on_press={save} />);

    main_part: list[View] = [<Row style={strip} children={bar} />];
    note = "no file open";
    if path == "" {
        main_part.append(
            <Column
                style={editor_area}
                children={[<Text content="Choose a file on the left." />]}
            />,
        );
    } else {
        if finding.read() {
            main_part.append(<FindBar path={path} />);
        }
        main_part.append(
            <Column
                style={editor_area}
                children={[<CodeEditor box={buffer(path)} label="Empty file" id={"editor:" + path} />]}
            />,
        );
        state = "saved";
        if changed(path) {
            state = "modified";
        }
        note = f"{path}  |  {len(text_of(buffer(path)).split(chr(10)))} lines  |  {state}";
    }
    main_part.append(<Row style={status} children={[<Text content={note} />]} />);

    return <Row
        style={window}
        children={[<Column style={tree} children={[<Text content="EXPLORER" style={heading} />, <Folder name="src" on_open={open_file} />, <FileItem path="README.md" label="README.md" look={leaf} on_open={open_file} />]} />, <Column style={work} children={main_part} />]}
    />;
}

impl chooser(action: Callable[[str], None], name: str) -> Callable[[], None] {
    return lambda { action(name); };
}
