impl Inbox.arrivals.getter {
    self.counting.read();
    return self.received;
}

impl Inbox.arrivals.setter(value: int) {
    if value != self.received {
        self.counting.ensure_writable();
        self.received = value;
        self.counting.invalidate();
    }
}

impl Post.seen.getter {
    self.marking.read();
    return self.opened;
}

impl Post.seen.setter(value: bool) {
    if value != self.opened {
        self.marking.ensure_writable();
        self.opened = value;
        self.marking.invalidate();
    }
}

impl open_inbox(names: list[str]) -> Inbox {
    box = Inbox();
    box.counting.ensure_writable();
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
    channel.holding.read();
    return [channel ->:Holds:->];
}

impl deliver(channel: Channel, author: str, body: str) {
    update(lambda { channel spawn Deliver(author=author, body=body); });
}

impl receive_next(box: Inbox) {
    update(
        lambda {
            number = box.arrivals + 1;
            box.arrivals = number;
            into = channels(box);
            deliver(into[number % len(into)], "bot", f"post {number}");
        },
    );
}

impl unseen_in(channel: Channel) -> int {
    walk = channel spawn Unseen();
    return walk.count;
}

impl mark_seen(channel: Channel) -> int {
    walk = MarkSeen();
    update(lambda { channel spawn walk; });
    return walk.changed;
}

impl mark_deps(channel: Channel, log: list[Post]) -> list[any] {
    deps: list[any] = [channel.name];
    for post in log {
        deps.append(jid(post));
    }
    return deps;
}

impl Deliver.add with Channel entry {
    here.holding.ensure_writable();
    here +>:Holds:+> Post(author=self.author, body=self.body);
    here.holding.invalidate();
}

impl Unseen.at_channel with Channel entry {
    here.holding.read();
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

impl watch_unseen(
    channel: Channel, on_change: Callable[[int], None]
) -> Subscription[int] {
    return observe(lambda -> int { return unseen_in(channel); }).subscribe(on_change);
}
