impl open_inbox(names: list[str]) -> Inbox {
    box = Inbox();
    root ++> box;
    for name in names {
        box +>:Lists:+> Channel(name=name);
    }
    return box;
}

impl channels(box: Inbox) -> list[Channel] {
    return [box ->:Lists:->];
}

impl channel_named(box: Inbox, name: str) -> Channel {
    for channel in channels(box) {
        if channel.name == name {
            return channel;
        }
    }
    raise KeyError(name);
}

impl posts(channel: Channel) -> list[Post] {
    return [channel ->:Holds:->];
}

impl deliver(channel: Channel, author: str, body: str) {
    channel spawn Deliver(author=author, body=body);
}

impl unseen_in(channel: Channel) -> int {
    walk = channel spawn Unseen();
    return walk.count;
}

impl mark_seen(channel: Channel) -> int {
    walk = channel spawn MarkSeen();
    return walk.changed;
}

impl Deliver.add with Channel entry {
    here +>:Holds:+> Post(author=self.author, body=self.body);
}

impl Unseen.at_channel with Channel entry {
    visit [->:Holds:->];
}

impl Unseen.at_post with Post entry {
    if not here.seen {
        self.count += 1;
    }
}

impl MarkSeen.at_channel with Channel entry {
    visit [->:Holds:->];
}

impl MarkSeen.at_post with Post entry {
    if not here.seen {
        here.seen = True;
        self.changed += 1;
    }
}
