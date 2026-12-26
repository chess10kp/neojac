walker Add {
    can enter with Folder entry {
        here +>:Holds:+> Item();
    }
}

walker AddTwo {
    has fail: bool = False;

    can enter with Folder entry {
        here spawn Add();
        here spawn Add();
        if self.fail {
            raise ValueError("after writes");
        }
    }
}

test "topology, nested walkers and exceptional exits" {
    hooks = NativeObservation();
    hooks.install();
    folder = Folder();
    item = Item();
    sizes: list[int] = [];
    parents: list[int] = [];
    outgoing = observe(lambda -> int { return len([folder ->:Holds:->]); });
    incoming = observe(lambda -> int { return len([item <-:Holds:<-]); });
    outgoing.subscribe(lambda (count: int) { sizes.append(count); });
    incoming.subscribe(lambda (count: int) { parents.append(count); });
    folder +>:Holds:+> item;
    folder del --> item;
    folder +>:Holds:+> item;
    rt_detach_node(id(item));
    assert parents == [1, 0, 1, 0];
    folder spawn AddTwo();
    try {
        folder spawn AddTwo(fail=True);
    } except ValueError {
        assert hooks.depth == 0;
    }
    folder spawn Add();
    assert sizes == [1, 0, 1, 0, 2, 4, 5];
    incoming.dispose();
    outgoing.dispose();
    hooks.close();
}

test "collections a query reads are observed through aliases" {
    hooks = NativeObservation();
    hooks.install();
    items: list[int] = [2];
    names: dict[str, int] = {"a": 1};
    flags: set[int] = {1};
    a = items;
    b = names;
    c = flags;
    heard: list[int] = [];
    total = observe(
        lambda -> int { return sum(items) + names["a"] + (100 if 2 in flags else 0); }
    );
    total.subscribe(lambda (count: int) { heard.append(count); });
    a.append(3);
    a[0] = 4;
    b["a"] = 2;
    c.add(2);
    a.pop();
    c.discard(2);
    assert heard == [6, 8, 9, 109, 106, 6];
    total.dispose();
    assert len(hooks.locations) == 0;
    hooks.close();
}

test "an observed collection may not be written by a query" {
    hooks = NativeObservation();
    hooks.install();
    items: list[int] = [3, 1];
    alias = items;
    heard: list[int] = [];
    query = observe(lambda -> int { return sum(items); });
    query.subscribe(lambda (count: int) { heard.append(count); });
    alias.extend([2, 4]);
    alias.insert(0, 5);
    alias.sort();
    alias.reverse();
    assert heard == [10, 15];
    bad = observe(
        lambda -> int {
            alias.append(10);
            return 0;
        },
    );
    refused = False;
    try {
        bad.value();
    } except RuntimeError {
        refused = True;
    }
    assert refused and items == [5, 4, 3, 2, 1];
    query.dispose();
    bad.dispose();
    hooks.close();
}

test "a query may build, read and change its own collections" {
    hooks = NativeObservation();
    hooks.install();
    items: list[int] = [1];
    heard: list[int] = [];
    query = observe(
        lambda -> int {
            local: list[int] = [];
            local.extend(items);
            before = sum(local);
            local.append(10);
            return before + sum(local);
        },
    );
    query.subscribe(lambda (count: int) { heard.append(count); });
    items.append(2);
    items.append(3);
    assert heard == [16, 22];
    query.dispose();
    assert len(hooks.locations) == 0;
    hooks.close();
}

test "dependencies a query stops reading are released" {
    hooks = NativeObservation();
    hooks.install();
    pick: list[int] = [0];
    first: list[int] = [1];
    second: list[int] = [2];
    heard: list[int] = [];
    inner = observe(
        lambda -> int { return sum(first) if sum(pick) == 0 else sum(second); }
    );
    inner.subscribe(lambda (count: int) {});
    outer = observe(lambda -> int { return inner.value() * 10; });
    outer.subscribe(lambda (count: int) { heard.append(count); });
    # Only user collections are held, none of the reactive runtime's.
    assert len(hooks.locations) == 2;
    pick[0] = 1;
    assert len(hooks.locations) == 2;
    first.append(5);
    second.append(5);
    assert heard == [20, 70];
    outer.dispose();
    inner.dispose();
    assert len(hooks.locations) == 0;
    hooks.close();
}

test "a query that raises keeps no collection" {
    hooks = NativeObservation();
    hooks.install();
    items: list[int] = [1];
    query = observe(
        lambda -> int {
            if sum(items) == 1 {
                raise ValueError("stop");
            }
            return 0;
        },
    );
    raised = False;
    try {
        query.subscribe(lambda (count: int) {});
    } except ValueError {
        raised = True;
    }
    assert raised and len(hooks.locations) == 0;
    query.dispose();
    hooks.close();
}
