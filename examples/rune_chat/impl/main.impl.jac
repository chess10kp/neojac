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

impl draft_for(channel: str) -> EditorId {
    if channel not in drafts {
        drafts[channel] = text_box("");
    }
    return drafts[channel].clone();
}

impl send(channel: str) {
    box = draft_for(channel);
    typed = text_of(box);
    if typed != "" {
        history[channel].append(Message(author="you", body=typed));
        box_set(box, "");
        print(f"sent to {channel}: {typed}");
    }
}

impl ChannelItem(name: str, active: bool, on_pick: Callable[[], None]) -> View {
    look = idle;
    if active {
        look = chosen;
    }
    return <Pressable
        id={"channel:" + name}
        style={look}
        on_press={on_pick}
        children={[<Text content={"# " + name} />]}
    />;
}

impl UserBar -> View {
    me = use("UserBar");
    muted = me.state("muted", False);
    label = "Mute";
    status = "you: online";
    if muted.read() {
        label = "Unmute";
        status = "you: muted";
    }
    return <Row
        style={user_bar}
        children={[<Text content={status} style={words} />, <Spacer />, <Button text={label} id="mute" on_press={lambda { write_cell(muted, not muted.read()); }} />]}
    />;
}

impl Entry(message: Message) -> View {
    mark = "+1";
    if message.likes > 0 {
        mark = f"+1  {message.likes}";
    }
    return <Column
        style={entry_style}
        children={[<Row style={byline} children={[<Text content={message.author} style={author} />, <Pressable id="like" style={like} on_press={lambda { like_message(message); }} children={[<Text content={mark} />]} />]} />, <Text content={message.body} style={words} />]}
    />;
}

impl like_message(message: Message) {
    message.likes += 1;
    print(f"liked {message.author}: {message.likes}");
}

impl App -> View {
    me = use("App");
    current = me.state("channel", "general");
    now = current.read();
    log = history[now];

    picker = lambda (name: str) -> Callable[[], None] {
        return lambda { write_cell(current, name); };
    };

    items: list[View] = [<Text content="Runecord" style={title} />];
    for name in channels {
        items.append(<ChannelItem name={name} active={name == now} on_pick={picker(name)} />);
    }
    items.append(<Spacer />);
    items.append(<UserBar />);

    return <Row
        style={window}
        children={[<Column style={sidebar} children={items} />, <Column style={main_pane} children={[<Text content={"# " + now} style={header} />, <LazyList id={"log:" + now} count={len(log)} row_height={46.0} follow_end={True} row_id={lambda (at: int) -> int { return at; }} item={lambda (at: int) -> View { return <Entry message={log[at]} />; }} />, <Row style={composer} children={[<Column style={field} children={[<TextBox box={draft_for(now)} label={"Message #" + now} id="composer" on_submit={lambda { send(now); }} />]} />, <Button text="Send" id="send" on_press={lambda { send(now); }} />]} />]} />]}
    />;
}
