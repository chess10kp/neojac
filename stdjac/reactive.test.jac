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
