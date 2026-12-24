impl seeded -> Inbox {
    box = open_inbox(["general", "random", "help"]);
    for channel in channels(box) {
        deliver(channel, "ada", "welcome to " + channel.name);
        deliver(channel, "lin", "a second post in " + channel.name);
    }
    return box;
}

impl receive {
    arrivals[0] += 1;
    names = channels(inbox);
    deliver(names[arrivals[0] % len(names)], "bot", f"post {arrivals[0]}");
}

impl Tab(channel: Channel, active: bool, on_pick: Callable[[], None]) -> View {
    look = idle;
    if active {
        look = chosen;
    }
    label = "# " + channel.name;
    waiting = unseen_in(channel);
    if waiting > 0 {
        label = f"{label}  ({waiting})";
    }
    return <Pressable id={"channel:" + channel.name} style={look} on_press={on_pick}>
        <Text content={label} />
    </Pressable>;
}

impl Entry(post: Post) -> View {
    return <Column style={entry_style}>
        <Text content={post.author} style={author} />
        <Text content={post.body} style={words} />
    </Column>;
}

impl App -> View {
    with use("App") as me {
        current = me.state("channel", "general");
        revision = me.state("revision", 0);
        now = current.read();
        channel = channel_named(inbox, now);
        log = posts(channel);
        me.effect(
            "mark",
            [now, len(log)],
            lambda {
                if mark_seen(channel) > 0 {
                    revision.write(revision.read() + 1);
                }
            },
        );

        picker = lambda (name: str) -> Callable[[], None] {
            return lambda { current.write(name); };
        };

        tabs: list[View] = [<Text content="Inbox" style={title} />];
        for each in channels(inbox) {
            tabs.append(
                <Tab
                    channel={each}
                    active={each.name == now}
                    on_pick={picker(each.name)}
                />,
            );
        }
        tabs.append(<Spacer />);
        tabs.append(
            <Button text="Receive" id="receive" on_press={lambda { receive(); }} />
        );

        rows: list[View] = [<Text content={"# " + now} style={title} />];
        for post in log {
            rows.append(<Entry post={post} />);
        }

        return <Row style={window}>
            <Column style={sidebar}>{tabs}</Column>
            <Column style={pane} scroll={True}>{rows}</Column>
        </Row>;
    }
}
