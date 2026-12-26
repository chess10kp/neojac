obj Cell {
    has held: int = 0,
        source: Source = Source();

    def get -> int {
        self.source.read();
        return self.held;
    }

    def put(value: int) {
        self.held = value;
        self.source.invalidate();
    }
}

def watch(observation: Observation, cells: list[Cell]) {
    observation.begin();
    for cell in cells {
        cell.get();
    }
    observation.end();
    observation.commit();
}

test "a batch notifies an observation once, after it, even when it raises" {
    a = Cell();
    b = Cell();
    calls: list[int] = [];
    observation = Observation(notify=lambda { calls.append(a.held + b.held); });
    watch(observation, [a, b]);

    raised = False;
    try {
        batch(
            lambda {
                batch(lambda { a.put(1); });
                assert calls == [];
                b.put(2);
                raise ValueError("stop");
            },
        );
    } except ValueError {
        raised = True;
    }

    assert raised;
    assert calls == [3];
}

test "commit replaces dependencies and dispose detaches" {
    a = Cell();
    b = Cell();
    calls: list[int] = [];
    observation = Observation(notify=lambda { calls.append(1); });
    watch(observation, [a]);
    watch(observation, [b]);

    a.put(1);
    assert calls == [];
    b.put(1);
    assert calls == [1];
    observation.dispose();
    b.put(2);
    assert calls == [1];
}

test "a change between read and commit is notified, and abort keeps what was kept" {
    a = Cell();
    b = Cell();
    calls: list[int] = [];
    observation = Observation(notify=lambda { calls.append(1); });

    observation.begin();
    a.get();
    a.put(1);
    observation.end();
    assert calls == [];
    observation.commit();
    assert calls == [1];

    observation.begin();
    b.get();
    observation.abort();
    b.put(1);
    assert calls == [1];
    a.put(2);
    assert calls == [1, 1];
}

test "a nested observation keeps its reads to itself" {
    a = Cell();
    b = Cell();
    outer: list[int] = [];
    inner: list[int] = [];
    first = Observation(notify=lambda { outer.append(1); });
    second = Observation(notify=lambda { inner.append(1); });

    first.begin();
    a.get();
    watch(second, [b]);
    first.end();
    first.commit();

    b.put(1);
    assert outer == [] and inner == [1];
    a.put(1);
    assert outer == [1] and inner == [1];
}

test "a failing notification does not stop the others, and a cycle ends" {
    a = Cell();
    calls: list[int] = [];
    def fail {
        raise ValueError("no");
    }
    failing = Observation(notify=fail);
    other = Observation(notify=lambda { calls.append(1); });
    watch(failing, [a]);
    watch(other, [a]);

    raised = False;
    try {
        a.put(1);
    } except ValueError {
        raised = True;
    }
    assert raised and calls == [1];
    failing.dispose();
    other.dispose();

    looping = Observation(notify=lambda { a.put(a.held + 1); });
    watch(looping, [a]);
    raised = False;
    try {
        a.put(0);
    } except RuntimeError {
        raised = True;
    }
    assert raised;
    looping.dispose();
}

test "a query reports only results that differ, until disposed" {
    a = Cell(held=1);
    seen: list[int] = [];
    query = observe(lambda -> int { return a.get() % 2; });
    subscription = query.subscribe(lambda (value: int) { seen.append(value); });

    a.put(3);
    assert seen == [];
    a.put(4);
    assert seen == [0];
    subscription.dispose();
    a.put(5);
    assert seen == [0];
    assert query.value() == 1;
    assert a.source.watchers == {};
}

test "a list mutated in place is still a change" {
    items: list[int] = [];
    source = Source();
    seen: list[int] = [];
    def read_items -> list[int] {
        source.read();
        return items;
    }
    query = observe(read_items);
    query.subscribe(lambda (value: list[int]) { seen.append(len(value)); });

    items.append(7);
    source.invalidate();
    assert seen == [1];
    query.dispose();
}

test "a scheduled query evaluates when its consumer runs it, once for many changes" {
    a = Cell();
    tasks: list[Callable[[], None]] = [];
    seen: list[int] = [];
    query = observe(
        lambda -> int { return a.get(); },
        schedule=lambda (task: Callable[[], None]) { tasks.append(task); },
    );
    query.subscribe(lambda (value: int) { seen.append(value); });

    a.put(1);
    a.put(2);
    assert seen == [] and len(tasks) == 1;
    tasks[0]();
    assert seen == [2];
    query.dispose();
}

test "a query over a query is told when the inner result changes" {
    a = Cell(held=1);
    seen: list[int] = [];
    inner = observe(lambda -> int { return a.get(); });
    inner.subscribe(lambda (value: int) {});
    outer = observe(lambda -> int { return inner.value() * 10; });
    outer.subscribe(lambda (value: int) { seen.append(value); });

    a.put(2);
    assert seen == [20];
    outer.dispose();
    inner.dispose();
}

test "a subscribed query read inside a batch is current at every level" {
    a = Cell(held=1);
    seen: list[int] = [];
    inner = observe(lambda -> int { return a.get(); });
    middle = observe(lambda -> int { return inner.value() * 10; });
    outer = observe(lambda -> int { return middle.value() + 1; });
    inner.subscribe(lambda (value: int) {});
    middle.subscribe(lambda (value: int) {});
    outer.subscribe(lambda (value: int) { seen.append(value); });

    batch(
        lambda {
            a.put(2);
            assert outer.value() == 21;
            a.put(3);
            assert outer.value() == 31;
            assert seen == [];
        },
    );
    assert seen == [31];
    batch(
        lambda {
            a.put(4);
            assert outer.value() == 41;
            a.put(3);
        },
    );
    assert seen == [31];
    outer.dispose();
    middle.dispose();
    inner.dispose();
}

test "a read during a flush is current before the queries it depends on are notified" {
    a = Cell(held=1);
    read: list[int] = [];
    seen: list[int] = [];
    held: list[Query[int]] = [];
    first = Observation(notify=lambda { read.append(held[0].value()); });
    watch(first, [a]);
    inner = observe(lambda -> int { return a.get() * 10; });
    inner.subscribe(lambda (value: int) {});
    outer = observe(lambda -> int { return inner.value() + a.get(); });
    outer.subscribe(lambda (value: int) { seen.append(value); });
    held.append(outer);

    a.put(2);
    assert read == [22];
    assert seen == [22];
    outer.dispose();
    inner.dispose();
}

test "reading through a scheduled query keeps delivery on its schedule" {
    a = Cell(held=1);
    tasks: list[Callable[[], None]] = [];
    seen: list[int] = [];
    inner = observe(
        lambda -> int { return a.get(); },
        schedule=lambda (task: Callable[[], None]) { tasks.append(task); },
    );
    inner.subscribe(lambda (value: int) { seen.append(value); });
    outer = observe(lambda -> int { return inner.value() * 10; });
    outer.subscribe(lambda (value: int) {});

    batch(
        lambda {
            a.put(2);
            assert outer.value() == 20;
        },
    );
    assert seen == [] and len(tasks) == 1;
    tasks[0]();
    assert seen == [2] and len(tasks) == 1;
    outer.dispose();
    inner.dispose();
}

test "a query recovers after its comparator raises" {
    a = Cell(held=1);
    broken = Cell(held=0);
    seen: list[int] = [];
    def same(left: int, right: int) -> bool {
        if broken.held == 1 {
            raise ValueError("no");
        }
        return left == right;
    }
    query = observe(lambda -> int { return a.get(); }, same=same);
    query.subscribe(lambda (value: int) { seen.append(value); });

    broken.held = 1;
    raised = False;
    try {
        a.put(2);
    } except ValueError {
        raised = True;
    }
    assert raised and seen == [];
    broken.held = 0;
    assert query.value() == 2;
    assert seen == [2];
    a.put(3);
    assert seen == [2, 3];
    query.dispose();
}

test "a query may not write what is observed, and a refused write changes nothing" {
    a = Cell(held=1);
    target = Cell(held=1);
    def writes -> int {
        target.source.ensure_writable();
        target.held = 2;
        target.source.invalidate();
        return a.get();
    }
    query = observe(writes);
    for subscribed in [False, True] {
        raised = False;
        try {
            if subscribed {
                query.subscribe(lambda (value: int) {});
            } else {
                query.value();
            }
        } except RuntimeError {
            raised = True;
        }
        assert raised and target.held == 1;
    }
    assert a.source.watchers == {};
    target.put(3);
    assert target.held == 3;
}

test "another context may neither write nor observe what one observes" {
    a = Cell();
    calls: list[int] = [];
    observation = Observation(notify=lambda { calls.append(a.held); });
    watch(observation, [a]);

    other = ExecutionContext();
    refused: list[str] = [];
    def intrude {
        try {
            a.source.invalidate();
        } except RuntimeError {
            refused.append("write");
        }
        try {
            watch(Observation(notify=lambda {}), [a]);
        } except RuntimeError {
            refused.append("read");
        }
    }
    other.run(intrude);
    assert refused == ["write", "read"] and calls == [];

    a.put(1);
    assert calls == [1];
    observation.dispose();
    other.run(lambda { a.put(2); });
    assert a.held == 2;
}

test "an update held in one context delays no other" {
    calls: list[int] = [];
    other = ExecutionContext();
    def elsewhere {
        b = Cell();
        watch(Observation(notify=lambda { calls.append(b.held); }), [b]);
        b.put(1);
    }
    begin_update();
    try {
        other.run(elsewhere);
        assert calls == [1];
    } finally {
        end_update();
    }
    raised = False;
    try {
        end_update();
    } except RuntimeError {
        raised = True;
    }
    assert raised;
}

test "each context is told of a broadcast it observes" {
    shared = Broadcast();
    told: list[str] = [];
    def listen(name: str) {
        observation = Observation(notify=lambda { told.append(name); });
        observation.begin();
        shared.read();
        observation.end();
        observation.commit();
    }
    other = ExecutionContext();
    listen("here");
    other.run(lambda { listen("there"); });
    shared.invalidate();
    assert sorted(told) == ["here", "there"];
}

test "a query disposed while it computes keeps no source" {
    a = Cell();
    held: list[Query[int]] = [];
    armed: list[bool] = [False];
    def compute -> int {
        value = a.get();
        if armed[0] {
            held[0].dispose();
        }
        return value;
    }
    query = observe(compute);
    held.append(query);
    seen: list[int] = [];
    query.subscribe(lambda (value: int) { seen.append(value); });
    armed[0] = True;
    a.put(1);
    assert seen == [] and a.source.watchers == {};
}

test "queries that come to read each other raise instead of recursing" {
    flip = Cell();
    a = Cell(held=1);
    held: list[Query[int]] = [];
    first = observe(
        lambda -> int { return a.get() if flip.get() == 0 else held[1].value() + 1; }
    );
    second = observe(
        lambda -> int { return held[0].value() + (flip.get() if flip.held > 0 else 0); }
    );
    held.append(first);
    held.append(second);
    first.subscribe(lambda (value: int) {});
    second.subscribe(lambda (value: int) {});

    message = "";
    try {
        flip.put(1);
    } except RuntimeError as e {
        message = str(e);
    }
    assert "depends on itself" in message or "keeps invalidating" in message;
    first.dispose();
    second.dispose();
}

test "a broadcast forgets idle contexts and keeps one that is still collecting" {
    shared = Broadcast();
    other = ExecutionContext();
    def glance {
        observation = Observation(notify=lambda {});
        observation.begin();
        shared.read();
        observation.abort();
    }
    first = Observation(notify=lambda {});
    first.begin();
    shared.read();
    other.run(glance);
    assert len(shared.sources) == 2;
    first.end();
    first.commit();

    ExecutionContext().run(glance);
    assert len(shared.sources) == 2, "the watched source stays, the idle one goes";
    first.dispose();
}

test "a client disposed by an earlier one is not told of the change under delivery" {
    a = Cell();
    heard: list[int] = [];
    held: list[Subscription[int]] = [];
    query = observe(lambda -> int { return a.get(); });
    query.subscribe(lambda (value: int) { held[0].dispose(); });
    held.append(query.subscribe(lambda (value: int) { heard.append(value); }));

    a.put(1);
    assert heard == [] and not held[0].active;
    query.dispose();
}

test "another context may not dispose a subscription, which stays active" {
    a = Cell();
    heard: list[int] = [];
    query = observe(lambda -> int { return a.get(); });
    subscription = query.subscribe(lambda (value: int) { heard.append(value); });

    refused = False;
    try {
        ExecutionContext().run(lambda { subscription.dispose(); });
    } except RuntimeError {
        refused = True;
    }
    assert refused and subscription.active;
    a.put(1);
    assert heard == [1];
    query.dispose();
}

test "stock updates observe aliases and inlined reads across nested failures" {
    items = [1];
    names = {"a": 1};
    flags = {1};
    alias = items;
    values = names;
    selected = flags;
    seen: list[int] = [];
    calls: list[int] = [];
    query = observe(
        lambda -> int {
            calls.append(1);
            return len(read_collection(items))
                + read_collection(names)["a"]
                + len(read_collection(flags));
        },
    );
    query.subscribe(lambda (n: int) { seen.append(n); });
    try {
        update(
            lambda {
                alias.append(2);
                update(lambda { values["a"] = 4; });
                assert seen == [];
                selected.add(2);
                raise ValueError("stop");
            },
        );
    } except ValueError {
        assert seen == [8];
    }
    update(lambda { values["a"] = 4; });
    assert len(calls) == 2;
    update(lambda { alias.pop(); });
    update(lambda { selected.remove(1); });
    update(lambda { values["a"] = 5; });
    assert seen == [8, 7, 6, 7];
    query.dispose();
    assert len(current_context().collections) == 0;
}
