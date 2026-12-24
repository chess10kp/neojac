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
