impl timing(name: str, started: float, operations: int) {
    each = (time.perf_counter() - started) * 1000000.0 / operations;
    print(f"{name}: {each:.3f} us/op over {operations}");
}

impl require(held: bool, fault: str) {
    if not held {
        raise RuntimeError(fault);
    }
}

impl ignore(count: int) {}

impl filled(count: int) -> tuple[TaskService, list[Task]] {
    service = open_service();
    tasks: list[Task] = [service.add(f"task {i}") for i in range(count)];
    return (service, tasks);
}

impl untracked_reads {
    source = Source();
    started = time.perf_counter();
    for _ in range(READS) {
        source.read();
    }
    timing("read outside an observation", started, READS);
}

impl recompute {
    (service, tasks) = filled(TASKS);
    runs: list[int] = [];
    heard: list[int] = [];
    query = observe(
        lambda -> int {
            runs.append(1);
            return service.unfinished();
        },
    );
    query.subscribe(lambda (count: int) { heard.append(count); });

    started = time.perf_counter();
    for task in tasks[:100] {
        service.complete(task);
    }
    timing(f"change and recompute over {TASKS} tasks", started, 100);
    require(len(runs) == 101 and len(heard) == 100, "a change did not recompute once");

    started = time.perf_counter();
    batch(
        lambda {
            for task in tasks[100:] {
                service.complete(task);
            }
        },
    );
    timing("batched change, one recompute", started, TASKS - 100);
    require(len(runs) == 102 and heard[-1] == 0, "a batch was not coalesced");
    query.dispose();
}

impl fan_out {
    (service, tasks) = filled(CLIENTS);
    heard: list[int] = [];
    for _ in range(CLIENTS) {
        service.subscribe(lambda (count: int) { heard.append(count); });
    }
    started = time.perf_counter();
    for task in tasks {
        service.complete(task);
    }
    timing("delivery to one client", started, CLIENTS * CLIENTS);
    require(len(heard) == CLIENTS * CLIENTS, "a client missed a change");
    require(
        len(service.project.holding.watchers) == 1,
        "clients of one query did not share its observation",
    );
    service.close();
}

impl churn {
    (service, tasks) = filled(10);
    started = time.perf_counter();
    for _ in range(ROUNDS) {
        watch = service.subscribe(ignore);
        task = service.add("passing");
        service.drop(task);
        watch.dispose();
        require(len(task.completion.watchers) == 0, "a dropped task is still watched");
    }
    timing("subscribe, add, drop, dispose", started, ROUNDS);
    require(
        len(service.project.holding.watchers) == 0,
        "a disposed subscription left the project watched",
    );
    require(
        all([len(task.completion.watchers) == 0 for task in tasks]),
        "a disposed subscription left a task watched",
    );

    service.subscribe(ignore);
    for _ in range(ROUNDS) {
        task = service.add("passing");
        service.drop(task);
        require(len(task.completion.watchers) == 0, "a dependency was not released");
    }
    require(
        len(service.project.holding.watchers) == 1,
        "a live query's dependencies accumulated",
    );
    service.close();
    require(
        len(service.project.holding.watchers) == 0, "close left the project watched"
    );
    print("lifetime checks passed");
}

impl benchmark {
    untracked_reads();
    recompute();
    fan_out();
    churn();
}
