import from stdjac { ExecutionContext, batch, observe }

test "clients of one service hear a batch once, and unchanged counts are silent" {
    service = open_service();
    first: list[int] = [];
    second: list[int] = [];
    service.subscribe(lambda (count: int) { first.append(count); });
    service.subscribe(lambda (count: int) { second.append(count); });
    added: list[Task] = [];
    batch(
        lambda {
            added.append(service.add("a"));
            added.append(service.add("b"));
        },
    );
    assert first == [2] and second == [2];
    service.complete(added[0]);
    service.complete(added[0]);
    assert first == [2, 1] and second == [2, 1];
    service.drop(added[0]);
    assert first == [2, 1], "dropping a finished task leaves the count";
    service.close();
}

test "a dropped task is no longer a dependency" {
    service = open_service();
    heard: list[int] = [];
    service.subscribe(lambda (count: int) { heard.append(count); });
    old = service.add("a");
    service.drop(old);
    assert len(old.completion.watchers) == 0;
    service.complete(old);
    assert heard == [1, 0];
    service.close();
}

test "the last client to leave releases the dependencies, and a later one starts fresh" {
    service = open_service();
    task = service.add("a");
    heard: list[int] = [];
    first = service.subscribe(lambda (count: int) { heard.append(count); });
    second = service.subscribe(lambda (count: int) { heard.append(count); });
    first.dispose();
    first.dispose();
    assert len(task.completion.watchers) == 1;
    second.dispose();
    assert len(task.completion.watchers) == 0;
    assert len(service.project.holding.watchers) == 0;

    service.add("b");
    later: list[int] = [];
    service.subscribe(lambda (count: int) { later.append(count); });
    service.add("c");
    assert heard == [];
    assert later == [3];
    service.close();
}

test "a client that leaves from its own callback hears nothing more" {
    service = open_service();
    heard: list[int] = [];
    held: list[Subscription[int]] = [];
    held.append(
        service.subscribe(
            lambda (count: int) {
                heard.append(count);
                held[0].dispose();
            },
        ),
    );
    task = service.add("a");
    service.complete(task);
    assert heard == [1];
    assert len(task.completion.watchers) == 0;
    assert len(service.project.holding.watchers) == 0;
    service.close();
}

test "closing the service detaches its clients and refuses new ones" {
    service = open_service();
    task = service.add("a");
    heard: list[int] = [];
    watch = service.subscribe(lambda (count: int) { heard.append(count); });
    service.close();
    assert not watch.active;
    assert len(task.completion.watchers) == 0;
    assert len(service.project.holding.watchers) == 0;
    service.complete(task);
    assert heard == [];
    refused = False;
    try {
        service.subscribe(lambda (count: int) { heard.append(count); });
    } except RuntimeError {
        refused = True;
    }
    assert refused;
}

test "a write through any reference to a task notifies in both directions" {
    service = open_service();
    task = service.add("a");
    alias = service.tasks()[0];
    heard: list[int] = [];
    service.subscribe(lambda (count: int) { heard.append(count); });
    alias.done = True;
    assert task.done;
    task.done = True;
    alias.done = False;
    assert heard == [0, 1];
    service.close();
}

test "a refused write changes neither a task nor the topology" {
    service = open_service();
    task = service.add("a");
    service.subscribe(lambda (count: int) {});
    writes: list[Callable[[], None]] = [
        lambda { task.done = True; },
        lambda { service.complete(task); },
        lambda { service.add("b"); },
        lambda { service.drop(task); },
    ];
    for write in writes {
        query = observe(
            lambda -> int {
                write();
                return 0;
            },
        );
        in_query = False;
        try {
            query.value();
        } except RuntimeError {
            in_query = True;
        }
        foreign = False;
        try {
            ExecutionContext().run(write);
        } except RuntimeError {
            foreign = True;
        }
        assert in_query and foreign;
        assert service.tasks() == [task] and not task.done;
    }
    service.close();
}
