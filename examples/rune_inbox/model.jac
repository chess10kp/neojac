"""The inbox's model: channels hold posts, and walks count and change them."""

node Inbox {}

node Channel {
    has name: str;
}

node Post {
    has author: str,
        body: str,
        seen: bool = False;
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

def unseen_in(channel: Channel) -> int;

def mark_seen(channel: Channel) -> int;
