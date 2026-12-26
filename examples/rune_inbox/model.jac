"""The inbox's model: channels hold posts, and walks count and change them."""

import from stdjac { Source, Subscription, observe, update }

node Inbox {
    has counting: Source = Source();

    has:priv received: int = 0;

    has arrivals: int {
        getter;
        setter(value: int);
    }
}

node Channel {
    has name: str,
        holding: Source = Source();
}

node Post {
    has author: str,
        body: str,
        marking: Source = Source();

    has:priv opened: bool = False;

    has seen: bool {
        getter;
        setter(value: bool);
    }
}

edge Lists: Inbox --> Channel {}

edge Holds: Channel --> Post {}

walker Deliver {
    has author: str,
        body: str;

    can add with Channel entry;
}

walker Unseen {
    has count: int = 0;

    can at_channel with Channel entry;

    can at_post with Post entry;
}

walker MarkSeen {
    has changed: int = 0;

    can at_channel with Channel entry;

    can at_post with Post entry;
}

def open_inbox(names: list[str]) -> Inbox;

def channels(box: Inbox) -> list[Channel];

def channel_named(box: Inbox, name: str) -> Channel;

def posts(channel: Channel) -> list[Post];

def deliver(channel: Channel, author: str, body: str);

def receive_next(box: Inbox);

def unseen_in(channel: Channel) -> int;

def mark_seen(channel: Channel) -> int;

def mark_deps(channel: Channel, log: list[Post]) -> list[any];

def watch_unseen(
    channel: Channel, on_change: Callable[[int], None]
) -> Subscription[int];
