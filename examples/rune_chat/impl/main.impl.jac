impl seed -> dict[str, list[Message]] {
    people = ["ada", "lin", "sam"];
    out: dict[str, list[Message]] = {};
    for name in ["general", "random", "help"] {
        out[name] = [
            Message(author=people[i % 3], body=f"{name} message {i}")
            for i in range(3000)
        ];
    }
    return out;
}

impl send(channel: str, box: EditorId) {
    typed = text_of(box);
    if typed != "" {
        history[channel].append(Message(author="you", body=typed));
        set_text(box, "");
        print(f"sent to {channel}: {typed}");
    }
}

impl UserBar -> View {
    with use("UserBar") as me {
        muted = me.state("muted", False);
        return <Row style={user_bar}>
            <Text content={"you: muted" if muted.read() else "you: online"} />
            <Spacer />
            <Button
                text={"Unmute" if muted.read() else "Mute"}
                id="mute"
                on_press={lambda { muted.write(not muted.read()); }}
            />
        </Row>;
    }
}

impl Entry(message: Message) -> View {
    return <Column style={entry_style}>
        <Row style={byline}>
            <Text content={message.author} style={author} />
            <Pressable
                id="like"
                style={like}
                on_press={lambda { like_message(message); }}
            >
                <Text content={f"+1  {message.likes}" if message.likes > 0 else "+1"} />
            </Pressable>
        </Row>
        <Text content={message.body} />
    </Column>;
}

impl like_message(message: Message) {
    message.likes += 1;
    print(f"liked {message.author}: {message.likes}");
}

impl App -> View {
    with use("App") as me {
        current = me.state("channel", "general");
        now = current.read();
        log = history[now];
        boxes = {name: me.text_box("draft:" + name) for name in channels};
        box = boxes[now];

        items: list[View] = [];
        for name in channels {
            items.append(
                <SidebarItem
                    label={"# " + name}
                    id={"channel:" + name}
                    selected={name == now}
                    on_press={lambda { current.write(name); }}
                />,
            );
        }

        return <Row style={stretch}>
            <Sidebar title="Runecord" footer={<UserBar />}>{items}</Sidebar>
            <Column style={stretch}>
                <Text content={"# " + now} style={header} />
                <LazyList
                    id={"log:" + now}
                    count={len(log)}
                    row_height={46.0}
                    follow_end={True}
                    row_id={lambda (at: int) -> int { return at; }}
                    item={lambda (at: int) -> View { return <Entry message={log[at]} />; }}
                />
                <Row style={composer}>
                    <Column style={stretch}>
                        <TextBox
                            box={box}
                            label={"Message #" + now}
                            id="composer"
                            on_submit={lambda { send(now, box); }}
                        />
                    </Column>
                    <Button
                        text="Send"
                        id="send"
                        on_press={lambda { send(now, box); }}
                    />
                </Row>
            </Column>
        </Row>;
    }
}
