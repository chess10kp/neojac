impl changed(path: str, box: EditorId) -> bool {
    return text_of(box) != saved[path];
}

impl FileItem(
    path: str, label: str, look: Style, on_open: Callable[[str], None]
) -> View {
    return <Pressable
        id={"file:" + path}
        style={look}
        on_press={lambda { on_open(path); }}
    ><Text content={label} /></Pressable>;
}

impl Folder(name: str, on_open: Callable[[str], None]) -> View {
    with use("Folder", name) as me {
        open = me.state("open", True);
        mark = "- ";
        if not open.read() {
            mark = "+ ";
        }
        items: list[View] = [
            <Pressable
                id={"folder:" + name}
                style={leaf}
                on_press={lambda { open.write(not open.read()); }}
            ><Text content={mark + name} /></Pressable>,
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
        return <Column>{items}</Column>;
    }
}

impl FindBar(source: EditorId) -> View {
    with use("FindBar") as me {
        needle = me.text_box("needle");
        typed = text_of(needle);
        hits = "type to search";
        if typed != "" {
            hits = f"{len(text_of(source).split(typed)) - 1} matches";
        }
        return <Row style={find_bar}>
            <Column style={find_field}>
                <TextBox box={needle} label="Find" id="find" />
            </Column>
            <Text content={hits} />
        </Row>;
    }
}

impl App -> View {
    with use("App") as me {
        active = me.state("active", "README.md");
        finding = me.state("finding", False);
        buffers = {file: me.text_box(file, saved[file]) for file in saved};
        path = active.read();

        open_file = lambda (target: str) {
            if target not in tabs {
                tabs.append(target);
            }
            active.write(target);
        };
        close_tab = lambda (target: str) {
            tabs.remove(target);
            if active.read() == target {
                next_tab = "";
                if len(tabs) > 0 {
                    next_tab = tabs[len(tabs) - 1];
                }
                active.write(next_tab);
            }
        };
        save = lambda {
            now = active.read();
            if now != "" {
                saved[now] = text_of(buffers[now]);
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
            if changed(name, buffers[name]) {
                title = name + " *";
            }
            bar.append(
                <Pressable
                    id={"tab:" + name}
                    style={look}
                    on_press={chooser(open_file, name)}
                ><Text content={title} /></Pressable>,
            );
            bar.append(
                <Pressable
                    id={"close:" + name}
                    style={closer}
                    on_press={chooser(close_tab, name)}
                ><Text content="x" /></Pressable>,
            );
        }
        bar.append(<Spacer />);
        bar.append(
            <Button
                text="Find"
                id="find-toggle"
                on_press={lambda { finding.write(not finding.read()); }}
            />,
        );
        bar.append(<Button text="Save" id="save" on_press={save} />);

        main_part: list[View] = [<Row style={strip}>{bar}</Row>];
        note = "no file open";
        if path == "" {
            main_part.append(
                <Column style={editor_area}>
                    <Text content="Choose a file on the left." />
                </Column>,
            );
        } else {
            if finding.read() {
                main_part.append(<FindBar source={buffers[path]} />);
            }
            main_part.append(
                <Column style={editor_area}>
                    <CodeEditor
                        box={buffers[path]}
                        label="Empty file"
                        id={"editor:" + path}
                    />
                </Column>,
            );
            state = "saved";
            if changed(path, buffers[path]) {
                state = "modified";
            }
            note = f"{path}  |  {len(text_of(buffers[path]).split(chr(10)))} lines  |  "
                f"{state}";
        }
        main_part.append(<Row style={status}><Text content={note} /></Row>);

        return <Row style={window}>
            <Column style={tree}>
                <Text content="EXPLORER" style={heading} />
                <Folder name="src" on_open={open_file} />
                <FileItem
                    path="README.md"
                    label="README.md"
                    look={leaf}
                    on_open={open_file}
                />
            </Column>
            <Column style={work}>{main_part}</Column>
        </Row>;
    }
}

impl chooser(action: Callable[[str], None], name: str) -> Callable[[], None] {
    return lambda { action(name); };
}
