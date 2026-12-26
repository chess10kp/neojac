impl next_key -> int {
    _runtime.keys += 1;
    return _runtime.keys;
}

impl enqueue(
    observation: Observation, on_error: Callable[[Exception], None] | None = None
) {
    if not observation.queued {
        observation.on_error = on_error if on_error is not None else _runtime.on_error;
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
            _runtime.on_error = observation.on_error;
            observation.on_error = None;
            try {
                if observation.notified > 100 {
                    raise RuntimeError(
                        "reactive: an observation keeps invalidating itself"
                    );
                }
                observation.notify();
            } except Exception as e {
                handler = _runtime.on_error;
                if handler is None {
                    errors.append(e);
                } else {
                    handler(e);
                }
            } finally {
                _runtime.on_error = None;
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
    if self.refresh is None {
        _runtime.epoch += 1;
    }
    for observation in self.watchers.values() {
        enqueue(observation, self.on_error);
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
        enqueue(self, self.on_error);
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
    observation = self.observation;
    if (
        self.stale
        or self.checked != _runtime.epoch
        or (observation is not None and observation.queued)
    ) {
        batch(lambda { self.pull(); });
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
            self.pull();
            self.subscribers.append(subscription);
        },
    );
    return subscription;
}

impl Query.invalidated {
    self.stale = True;
    self.dispatch();
}

impl Query.dispatch {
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
    if len(self.subscribers) > 0 {
        batch(
            lambda {
                self.refresh();
                if self.kept is not self.delivered {
                    untracked(lambda { self.publish(); });
                }
            },
        );
    }
}

impl Query.refresh {
    observation = self.observation;
    if (
        observation is not None
        and not self.stale
        and not observation.queued
        and self.checked != _runtime.epoch
    ) {
        for source in observation.live.values() {
            if source.refresh is not None {
                source.refresh();
            }
            if self.stale or observation.queued {
                break;
            }
        }
        self.checked = _runtime.epoch;
    }
    if self.stale or (observation is not None and observation.queued) {
        self.evaluate();
    }
}

impl Query.pull {
    self.refresh();
    if self.kept is not self.delivered {
        if self.delivery is None {
            self.delivery = Observation(notify=lambda { self.dispatch(); });
        }
        enqueue(self.delivery);
    }
}

impl Query.equals(left: T, right: T) -> bool {
    return left == right if self.same is None else self.same(left, right);
}

impl Query.evaluate {
    if self.evaluating {
        raise RuntimeError("reactive: a query depends on itself");
    }
    if self.observation is None {
        self.observation = Observation(notify=lambda { self.invalidated(); });
        self.source.refresh = lambda {
            if len(self.subscribers) > 0 and not self.evaluating {
                self.pull();
            }
        };
    }
    observation: Observation = self.observation;
    self.evaluating = True;
    self.stale = False;
    done = False;
    try {
        observation.begin();
        result: T = snapshot(self.compute());
        observation.end();
        first = len(self.kept) == 0;
        changed = first or not self.equals(self.kept[0], result);
        reverted = (
            changed
            and not first
            and self.kept is not self.delivered
            and self.equals(self.delivered[0], result)
        );
        done = True;
    } finally {
        self.evaluating = False;
        if not done {
            self.stale = True;
            observation.abort();
        }
    }
    if changed {
        self.kept = self.delivered if reverted else [result];
        if first {
            self.delivered = self.kept;
        }
    }
    observation.commit();
    self.checked = _runtime.epoch;
    if changed and not first {
        self.source.invalidate();
    }
}

impl Query.publish {
    self.delivered = self.kept;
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
        if self.delivery is not None {
            self.delivery.dispose();
            self.delivery = None;
        }
        self.kept = [];
        self.delivered = [];
        self.checked = -1;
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
