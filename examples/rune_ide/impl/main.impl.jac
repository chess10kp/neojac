impl changed(path: str, box: EditorId) -> bool {
    return text_of(box) != saved[path];
}

impl FileItem(
    path: str, active: str, on_open: Callable[[str], None], depth: int = 0
) -> View {
    return <SidebarItem
        label={path.split("/")[-1]}
        id={"file:" + path}
        selected={path == active}
        depth={depth}
        on_press={lambda { on_open(path); }}
    />;
}

impl Folder(name: str, active: str, on_open: Callable[[str], None]) -> View {
    with use("Folder", name) as me {
        open = me.state("open", True);
        files: list[View] = [];
        for path in saved {
            if path.startswith(name + "/") {
                files.append(
                    <FileItem path={path} active={active} on_open={on_open} depth={1} />
                );
            }
        }
        return <SidebarSection
            title={name}
            collapsed={not open.read()}
            on_toggle={lambda { open.write(not open.read()); }}
        >{files}</SidebarSection>;
    }
}

impl FindBar(source: EditorId) -> View {
    with use("FindBar") as me {
        needle = me.text_box("needle");
        typed = text_of(needle);
        hits = f"{len(text_of(source).split(typed)) - 1} matches"
            if typed != ""
            else "type to search";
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
                active.write(tabs[-1] if len(tabs) > 0 else "");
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
            bar.append(
                <Pressable
                    id={"tab:" + name}
                    style={front if name == path else tab}
                    on_press={lambda { open_file(name); }}
                >
                    <Text
                        content={name + " *" if changed(name, buffers[name]) else name}
                    />
                </Pressable>,
            );
            bar.append(
                <Pressable
                    id={"close:" + name}
                    style={closer}
                    on_press={lambda { close_tab(name); }}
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

        main_part: list[View] = [<Row style={strip} id="tabs">{bar}</Row>];
        note = "no file open";
        if path == "" {
            main_part.append(
                <Column style={editor_area} id="empty">
                    <Text content="Choose a file on the left." />
                </Column>,
            );
        } else {
            if finding.read() {
                main_part.append(<FindBar source={buffers[path]} />);
            }
            main_part.append(
                <Column style={editor_area} id="editor">
                    <CodeEditor
                        box={buffers[path]}
                        label="Empty file"
                        id={"editor:" + path}
                    />
                </Column>,
            );
            state = "modified" if changed(path, buffers[path]) else "saved";
            note = f"{path}  |  {len(text_of(buffers[path]).split(chr(10)))} lines  |  "
                f"{state}";
        }
        main_part.append(<Row style={status} id="status"><Text content={note} /></Row>);

        return <Row style={stretch}>
            <Sidebar title="EXPLORER">
                <Folder name="src" active={path} on_open={open_file} />
                <FileItem path="README.md" active={path} on_open={open_file} />
            </Sidebar>
            <Column style={stretch}>{main_part}</Column>
        </Row>;
    }
}
