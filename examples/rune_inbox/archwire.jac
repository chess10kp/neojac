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
        Post,
        open_inbox,
        channels,
        channel_named,
        posts,
        deliver,
        receive_next,
        unseen_in,
        mark_seen,
        mark_deps,
    }
}
