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

impl Entry(post: Post) -> View {
    return <Column style={entry_style}>
        <Text content={post.author} style={author} />
        <Text content={post.body} />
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

        items: list[View] = [];
        for each in channels(inbox) {
            waiting = unseen_in(each);
            items.append(
                <SidebarItem
                    label={"# " + each.name}
                    id={"channel:" + each.name}
                    selected={each.name == now}
                    badge={str(waiting) if waiting > 0 else ""}
                    on_press={lambda { current.write(each.name); }}
                />,
            );
        }

        rows: list[View] = [<Text content={"# " + now} style={title} />];
        for post in log {
            rows.append(<Entry post={post} />);
        }

        return <Row style={stretch}>
            <Sidebar
                title="Inbox"
                footer={<Button text="Receive" id="receive" on_press={receive} />}
            >{items}</Sidebar>
            <Column style={pane} scroll={True}>{rows}</Column>
        </Row>;
    }
}
