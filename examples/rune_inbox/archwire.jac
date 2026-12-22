graph layers {
    model | main;
}

graph spaces {
    space inbox: native { entry main; model; }
    app inbox { run inbox; }
}

graph import {
    model ++> main {
        Inbox,
        Channel,
        Post,
        open_inbox,
        channels,
        channel_named,
        posts,
        deliver,
        unseen_in,
        mark_seen,
    }
}
