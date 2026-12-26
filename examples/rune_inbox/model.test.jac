test "a delivered post lands in its own channel, unseen, in arrival order" {
    box = open_inbox(["a", "b"]);
    a = channel_named(box, "a");
    b = channel_named(box, "b");
    deliver(a, "ada", "one");
    deliver(a, "lin", "two");
    assert [p.body for p in posts(a)] == ["one", "two"];
    assert posts(b) == [];
    assert unseen_in(a) == 2;
    assert unseen_in(b) == 0;
}

test "marking seen changes each post once, so an effect that publishes on a change "
    "settles" {
    box = open_inbox(["a"]);
    a = channel_named(box, "a");
    deliver(a, "ada", "one");
    deliver(a, "lin", "two");
    assert mark_seen(a) == 2;
    assert mark_seen(a) == 0;
    assert unseen_in(a) == 0;
    deliver(a, "sam", "three");
    assert unseen_in(a) == 1;
    assert mark_seen(a) == 1;
}

test "marking one channel seen leaves another's posts unseen" {
    box = open_inbox(["a", "b"]);
    a = channel_named(box, "a");
    b = channel_named(box, "b");
    deliver(a, "ada", "one");
    deliver(b, "lin", "two");
    assert mark_seen(a) == 1;
    assert unseen_in(a) == 0;
    assert unseen_in(b) == 1;
}

test "a service hears a channel's unseen count change, once per mutation" {
    box = open_inbox(["a", "b"]);
    a = channel_named(box, "a");
    heard: list[int] = [];
    watch = watch_unseen(a, lambda (count: int) { heard.append(count); });
    assert heard == [];
    deliver(a, "ada", "one");
    deliver(a, "lin", "two");
    assert heard == [1, 2];
    assert mark_seen(a) == 2;
    assert heard == [1, 2, 0];
    assert mark_seen(a) == 0;
    assert heard == [1, 2, 0];
    watch.dispose();
    deliver(a, "sam", "three");
    assert heard == [1, 2, 0];
}

test "selecting a channel to mark it seen notifies only that channel's watchers" {
    box = open_inbox(["a", "b"]);
    a = channel_named(box, "a");
    b = channel_named(box, "b");
    deliver(a, "ada", "one");
    deliver(b, "lin", "two");
    from_a: list[int] = [];
    from_b: list[int] = [];
    watch_a = watch_unseen(a, lambda (count: int) { from_a.append(count); });
    watch_b = watch_unseen(b, lambda (count: int) { from_b.append(count); });
    assert mark_seen(channel_named(box, "b")) == 1;
    assert from_a == [];
    assert from_b == [0];
    watch_a.dispose();
    watch_b.dispose();
}

test "replacing a post with an equal one changes the mark effect's dependencies" {
    box = open_inbox(["a"]);
    a = channel_named(box, "a");
    deliver(a, "ada", "one");
    before = mark_deps(a, posts(a));
    assert mark_deps(a, posts(a)) == before;
    old = posts(a)[0];
    a del --> old;
    deliver(a, "ada", "one");
    after = mark_deps(a, posts(a));
    assert len(after) == len(before);
    assert after != before;
}
