impl next_key -> int {
    _runtime.keys += 1;
    return _runtime.keys;
}

impl enqueue(observation: Observation) {
    if not observation.queued {
        observation.queued = True;
        _runtime.queue.append(observation);
    }
}

impl flush {
    if _runtime.flushing or _runtime.depth > 0 or len(_runtime.queue) == 0 {
        return;
    }
    _runtime.flushing = True;
    _runtime.drains += 1;
    collecting = _runtime.collecting;
    _runtime.collecting = [];
    errors: list[Exception] = [];
    at = 0;
    try {
        while at < len(_runtime.queue) {
            observation = _runtime.queue[at];
            at += 1;
            if not observation.queued {
                continue;
            }
            observation.queued = False;
            if observation.collecting or observation.drafted {
                observation.missed = True;
                continue;
            }
            if observation.drain != _runtime.drains {
                observation.drain = _runtime.drains;
                observation.notified = 0;
            }
            observation.notified += 1;
            if observation.notified > 100 {
                errors.append(
                    RuntimeError("reactive: an observation keeps invalidating itself")
                );
                continue;
            }
            try {
                observation.notify();
            } except Exception as e {
                errors.append(e);
            }
        }
    } finally {
        _runtime.queue = [];
        _runtime.collecting = collecting;
        _runtime.flushing = False;
    }
    if len(errors) > 0 {
        raise errors[0];
    }
}

impl untracked(fn: Callable[[], None]) {
    collecting = _runtime.collecting;
    _runtime.collecting = [];
    try {
        fn();
    } finally {
        _runtime.collecting = collecting;
    }
}

impl stop_collecting(observation: Observation) {
    if observation.collecting {
        observation.collecting = False;
        _runtime.collecting = [
            each
            for each in _runtime.collecting
            if each is not observation
        ];
    }
}

impl batch(fn: Callable[[], None]) {
    _runtime.depth += 1;
    try {
        fn();
    } finally {
        _runtime.depth -= 1;
        flush();
    }
}

impl Source.read {
    if len(_runtime.collecting) == 0 {
        return;
    }
    observation = _runtime.collecting[-1];
    if self.key == 0 {
        self.key = next_key();
    }
    if self.key not in observation.draft {
        observation.draft[self.key] = self;
        observation.seen[self.key] = self.version;
    }
}

impl Source.invalidate {
    self.version += 1;
    for observation in self.watchers.values() {
        enqueue(observation);
    }
    flush();
}

impl Observation.begin {
    if self.disposed {
        raise RuntimeError("reactive: begin() on a disposed observation");
    }
    if self.collecting {
        raise RuntimeError("reactive: the observation is already collecting");
    }
    if self.key == 0 {
        self.key = next_key();
    }
    self.draft = {};
    self.seen = {};
    self.drafted = False;
    self.collecting = True;
    _runtime.collecting.append(self);
}

impl Observation.end {
    if self.disposed {
        return;
    }
    if len(_runtime.collecting) == 0 or _runtime.collecting[-1] is not self {
        raise RuntimeError("reactive: end() without the matching begin()");
    }
    _runtime.collecting.pop();
    self.collecting = False;
    self.drafted = True;
}

impl Observation.commit {
    if self.disposed {
        return;
    }
    if not self.drafted {
        raise RuntimeError("reactive: commit() needs begin() and end()");
    }
    for (key, source) in self.live.items() {
        if key not in self.draft {
            source.watchers.pop(self.key, None);
        }
    }
    changed = False;
    for (key, source) in self.draft.items() {
        source.watchers[self.key] = self;
        if source.version != self.seen[key] {
            changed = True;
        }
    }
    self.live = self.draft;
    self.draft = {};
    self.seen = {};
    self.drafted = False;
    self.missed = False;
    self.queued = False;
    if changed {
        enqueue(self);
        flush();
    }
}

impl Observation.abort {
    if self.disposed {
        return;
    }
    stop_collecting(self);
    self.draft = {};
    self.seen = {};
    self.drafted = False;
    if self.missed {
        self.missed = False;
        enqueue(self);
        flush();
    }
}

impl Observation.dispose {
    if self.disposed {
        return;
    }
    stop_collecting(self);
    self.disposed = True;
    self.queued = False;
    for source in self.live.values() {
        source.watchers.pop(self.key, None);
    }
    self.live = {};
    self.draft = {};
    self.seen = {};
}

impl observe[T](
    compute: Callable[[], T],
    same: Callable[[T, T], bool] | None = None,
    schedule: Callable[[Callable[[], None]], None] | None = None,
) -> Query[T] {
    return Query(compute=compute, same=same, schedule=schedule);
}

impl snapshot(v: any) -> any {
    if isinstance(v, list) {
        return list(v);
    }
    if isinstance(v, dict) {
        return dict(v);
    }
    if isinstance(v, set) {
        return set(v);
    }
    return v;
}

impl Query.value -> T {
    if self.disposed {
        raise RuntimeError("reactive: value() on a disposed query");
    }
    if self.evaluating {
        raise RuntimeError("reactive: a query depends on itself");
    }
    if len(self.subscribers) == 0 {
        self.evaluating = True;
        try {
            return self.compute();
        } finally {
            self.evaluating = False;
        }
    }
    if self.stale {
        batch(lambda { self.evaluate(); });
    }
    self.source.read();
    return self.kept[0];
}

impl Query.subscribe(on_change: Callable[[T], None]) -> Subscription {
    if self.disposed {
        raise RuntimeError("reactive: subscribe() on a disposed query");
    }
    subscription = Subscription(query=self, on_change=on_change);
    batch(
        lambda {
            if self.stale {
                self.evaluate();
            }
            self.subscribers.append(subscription);
        },
    );
    return subscription;
}

impl Query.invalidated {
    self.stale = True;
    if self.scheduled or len(self.subscribers) == 0 {
        return;
    }
    if self.schedule is None {
        self.run();
        return;
    }
    self.scheduled = True;
    self.schedule(lambda { self.run(); });
}

impl Query.run {
    self.scheduled = False;
    if self.stale and len(self.subscribers) > 0 {
        batch(lambda { self.evaluate(); });
    }
}

impl Query.evaluate {
    if self.evaluating {
        raise RuntimeError("reactive: a query depends on itself");
    }
    if self.observation is None {
        self.observation = Observation(notify=lambda { self.invalidated(); });
    }
    observation: Observation = self.observation;
    self.evaluating = True;
    self.stale = False;
    done = False;
    try {
        observation.begin();
        result: T = snapshot(self.compute());
        observation.end();
        done = True;
    } finally {
        self.evaluating = False;
        if not done {
            self.stale = True;
            observation.abort();
        }
    }
    first = len(self.kept) == 0;
    changed = first
        or not (
            self.kept[0] == result
                if self.same is None
                else self.same(self.kept[0], result)
        );
    if changed {
        self.kept = [result];
    }
    observation.commit();
    if changed and not first {
        untracked(lambda { self.publish(); });
    }
}

impl Query.publish {
    self.source.invalidate();
    result = self.kept[0];
    errors: list[Exception] = [];
    for subscription in list(self.subscribers) {
        if subscription.active {
            try {
                subscription.on_change(result);
            } except Exception as e {
                errors.append(e);
            }
        }
    }
    if len(errors) > 0 {
        raise errors[0];
    }
}

impl Query.unsubscribe(subscription: Subscription) {
    self.subscribers = [each for each in self.subscribers if each is not subscription];
    if len(self.subscribers) == 0 {
        if self.observation is not None {
            self.observation.dispose();
            self.observation = None;
        }
        self.kept = [];
        self.stale = True;
        self.scheduled = False;
    }
}

impl Query.dispose {
    for subscription in list(self.subscribers) {
        subscription.dispose();
    }
    self.disposed = True;
}

impl Subscription.dispose {
    if self.active {
        self.active = False;
        self.query.unsubscribe(self);
    }
}
