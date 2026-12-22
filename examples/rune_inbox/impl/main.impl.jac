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
    return <Pressable
        id={"channel:" + channel.name}
        style={look}
        on_press={on_pick}
        children={[<Text content={label} />]}
    />;
}

impl Entry(post: Post) -> View {
    return <Column
        style={entry_style}
        children={[<Text content={post.author} style={author} />, <Text content={post.body} style={words} />]}
    />;
}

impl App -> View {
    me = use("App");
    current = me.state("channel", "general");
    revision = me.state("revision", 0);
    now = current.read();
    channel = channel_named(inbox, now);
    log = posts(channel);
    me.effect_on(
        "mark",
        [now, str(len(log))],
        lambda -> Callable[[], None] {
            if mark_seen(channel) > 0 {
                write_cell(revision, revision.read() + 1);
            }
            return noop_cleanup;
        },
    );

    picker = lambda (name: str) -> Callable[[], None] {
        return lambda { write_cell(current, name); };
    };

    tabs: list[View] = [<Text content="Inbox" style={title} />];
    for each in channels(inbox) {
        tabs.append(<Tab channel={each} active={each.name == now} on_pick={picker(each.name)} />);
    }
    tabs.append(<Spacer />);
    tabs.append(<Button text="Receive" id="receive" on_press={lambda { receive(); }} />);

    rows: list[View] = [<Text content={"# " + now} style={title} />];
    for post in log {
        rows.append(<Entry post={post} />);
    }

    return <Row
        style={window}
        children={[<Column style={sidebar} children={tabs} />, <Column style={pane} children={rows} scroll={True} />]}
    />;
}
