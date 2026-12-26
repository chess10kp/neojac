impl current_context -> ExecutionContext {
    found = _current.get(None);
    if found is None {
        found = ExecutionContext();
        _current.set(found);
    }
    return found;
}

impl ExecutionContext.run(fn: Callable[[], None]) {
    token = _current.set(self);
    try {
        fn();
    } finally {
        _current.reset(token);
    }
}

impl ExecutionContext.next_key -> int {
    self.keys += 1;
    return self.keys;
}

impl enqueue(
    observation: Observation, on_error: Callable[[Exception], None] | None = None
) {
    if not observation.queued {
        context = current_context();
        observation.on_error = on_error if on_error is not None else context.on_error;
        observation.queued = True;
        context.queue.append(observation);
    }
}

impl flush {
    context = current_context();
    if context.flushing or context.depth > 0 or len(context.queue) == 0 {
        return;
    }
    context.flushing = True;
    context.drains += 1;
    collecting = context.collecting;
    computing = context.computing;
    context.collecting = [];
    context.computing = 0;
    errors: list[Exception] = [];
    at = 0;
    try {
        while at < len(context.queue) {
            observation = context.queue[at];
            at += 1;
            if not observation.queued {
                continue;
            }
            observation.queued = False;
            if observation.collecting or observation.drafted {
                observation.missed = True;
                continue;
            }
            if observation.drain != context.drains {
                observation.drain = context.drains;
                observation.notified = 0;
            }
            observation.notified += 1;
            context.on_error = observation.on_error;
            observation.on_error = None;
            try {
                if observation.notified > 100 {
                    raise RuntimeError(
                        "reactive: an observation keeps invalidating itself"
                    );
                }
                observation.notify();
            } except Exception as e {
                handler = context.on_error;
                if handler is None {
                    errors.append(e);
                } else {
                    try {
                        handler(e);
                    } except Exception as failed {
                        errors.append(failed);
                    }
                }
            } finally {
                context.on_error = None;
            }
        }
    } finally {
        while at < len(context.queue) {
            context.queue[at].queued = False;
            at += 1;
        }
        context.queue = [];
        context.collecting = collecting;
        context.computing = computing;
        context.flushing = False;
    }
    if len(errors) > 0 {
        raise errors[0];
    }
}

impl untracked(fn: Callable[[], None]) {
    context = current_context();
    collecting = context.collecting;
    computing = context.computing;
    context.collecting = [];
    context.computing = 0;
    try {
        fn();
    } finally {
        context.collecting = collecting;
        context.computing = computing;
    }
}

impl stop_collecting(observation: Observation) {
    if observation.collecting {
        context = current_context();
        observation.collecting = False;
        context.collecting = [
            each
            for each in context.collecting
            if each is not observation
        ];
    }
}

impl publish_change(source: Source) {
    source.version += 1;
    if source.refresh is None {
        current_context().epoch += 1;
    }
    for observation in source.watchers.values() {
        enqueue(observation, source.on_error);
    }
    flush();
}

impl begin_update {
    current_context().depth += 1;
}

impl end_update {
    context = current_context();
    if context.depth == 0 {
        raise RuntimeError(
            "reactive: end_update() without the matching begin_update()"
        );
    }
    context.depth -= 1;
    flush();
}

impl batch(fn: Callable[[], None]) {
    begin_update();
    try {
        fn();
    } finally {
        end_update();
    }
}

impl update(fn: Callable[[], None]) {
    context = writable_context();
    context.updates += 1;
    begin_update();
    try {
        fn();
    } finally {
        context.updates -= 1;
        try {
            if context.updates == 0 {
                for read in context.collections.values() {
                    if read.previous != read.items {
                        read.previous = snapshot(read.items);
                        read.source.invalidate();
                    }
                }
            }
        } finally {
            end_update();
        }
    }
}

impl read_collection[T](items: T) -> T {
    context = current_context();
    if len(context.collecting) == 0 {
        return items;
    }
    reading = context.reading;
    context.reading = False;
    try {
        key = id(items);
        if key not in context.collections {
            if not (
                isinstance(items, list)
                or isinstance(items, dict)
                or isinstance(items, set)
            ) {
                raise TypeError("read_collection expects a list, dict or set");
            }
            context.collections[key] = CollectionRead(
                items=items,
                previous=snapshot(items),
                source=Source(idle=lambda { context.collections.pop(key, None); }),
            );
        }
        context.collections[key].source.read();
        return items;
    } finally {
        context.reading = reading;
    }
}

impl Source.read {
    context = current_context();
    if len(context.collecting) == 0 {
        return;
    }
    reading = context.reading;
    context.reading = False;
    try {
        record_read(self, context);
    } finally {
        context.reading = reading;
    }
}

impl Source.owned_by(context: ExecutionContext) -> bool {
    return self.owner is context;
}

impl Source.in_use -> bool {
    return len(self.watchers) > 0
        or (self.owner is not None and len(self.owner.collecting) > 0);
}

impl record_read(source: Source, context: ExecutionContext) {
    observation = context.collecting[-1];
    if not source.owned_by(context) or source.key == 0 {
        if not source.owned_by(context) and len(source.watchers) > 0 {
            raise RuntimeError(FOREIGN);
        }
        source.owner = context;
        source.key = context.next_key();
    }
    if source.key not in observation.draft {
        observation.draft[source.key] = source;
        observation.seen[source.key] = source.version;
    }
}

impl writable_context -> ExecutionContext {
    context = current_context();
    if context.computing > 0 {
        raise RuntimeError("reactive: a query may not change what is observed");
    }
    return context;
}

impl Source.ensure_writable {
    context = writable_context();
    if len(self.watchers) > 0 and not self.owned_by(context) {
        raise RuntimeError(FOREIGN);
    }
}

impl Source.invalidate {
    self.ensure_writable();
    publish_change(self);
}

impl Broadcast.read {
    context = current_context();
    if len(context.collecting) == 0 {
        return;
    }
    for source in self.sources {
        if source.owned_by(context) {
            source.read();
            return;
        }
    }
    self.sources = [each for each in self.sources if each.in_use()];
    made = Source(owner=context, on_error=self.on_error);
    self.sources.append(made);
    made.read();
}

impl Broadcast.invalidate {
    for source in list(self.sources) {
        tell_owner(source);
    }
}

impl tell_owner(source: Source) {
    (source.owner as ExecutionContext).run(lambda { publish_change(source); });
}

impl Observation.ensure_home {
    if (
        self.owner is not None
        and (len(self.live) > 0 or self.collecting or self.drafted)
        and self.owner is not current_context()
    ) {
        raise RuntimeError(FOREIGN);
    }
}

impl release_idle(source: Source) {
    idle = source.idle;
    if idle is not None and len(source.watchers) == 0 {
        idle();
    }
}

impl discard_draft(observation: Observation) {
    for source in observation.draft.values() {
        release_idle(source);
    }
    observation.draft = {};
    observation.seen = {};
    observation.drafted = False;
}

impl Observation.begin {
    if self.disposed {
        raise RuntimeError("reactive: begin() on a disposed observation");
    }
    if self.collecting {
        raise RuntimeError("reactive: the observation is already collecting");
    }
    self.ensure_home();
    context = current_context();
    if self.owner is not context {
        self.owner = context;
        self.key = context.next_key();
    }
    if self.drafted {
        discard_draft(self);
    }
    self.collecting = True;
    context.collecting.append(self);
}

impl Observation.end {
    if self.disposed {
        return;
    }
    context = current_context();
    if len(context.collecting) == 0 or context.collecting[-1] is not self {
        raise RuntimeError("reactive: end() without the matching begin()");
    }
    context.collecting.pop();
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
    self.ensure_home();
    for (key, source) in self.live.items() {
        if key not in self.draft {
            source.watchers.pop(self.key, None);
            release_idle(source);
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
    self.ensure_home();
    if self.collecting {
        context = current_context();
        while len(context.collecting) > 0 {
            nested = context.collecting.pop();
            nested.collecting = False;
            if nested is not self {
                discard_draft(nested);
            }
            if nested is self {
                break;
            }
        }
    }
    discard_draft(self);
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
    self.ensure_home();
    stop_collecting(self);
    self.disposed = True;
    self.queued = False;
    for source in self.live.values() {
        source.watchers.pop(self.key, None);
        release_idle(source);
    }
    self.live = {};
    discard_draft(self);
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

impl Query.ensure_home {
    observation = self.observation;
    if observation is not None and len(self.subscribers) > 0 {
        observation.ensure_home();
    }
}

impl Query.value -> T {
    if self.disposed {
        raise RuntimeError("reactive: value() on a disposed query");
    }
    if self.evaluating {
        raise RuntimeError("reactive: a query depends on itself");
    }
    context = current_context();
    if len(self.subscribers) == 0 {
        self.evaluating = True;
        context.computing += 1;
        try {
            return self.compute();
        } finally {
            context.computing -= 1;
            self.evaluating = False;
        }
    }
    reading = context.reading;
    context.reading = False;
    try {
        return self.cached(context);
    } finally {
        context.reading = reading;
    }
}

impl Query.cached(context: ExecutionContext) -> T {
    self.ensure_home();
    observation = self.observation;
    if (
        self.stale
        or self.checked != context.epoch
        or (observation is not None and observation.queued)
    ) {
        batch(lambda { self.pull(); });
        if len(self.kept) == 0 {
            return self.value();
        }
    }
    self.source.read();
    return self.kept[0];
}

impl Query.subscribe(on_change: Callable[[T], None]) -> Subscription[T] {
    if self.disposed {
        raise RuntimeError("reactive: subscribe() on a disposed query");
    }
    self.ensure_home();
    subscription = Subscription[T](query=self, on_change=on_change);
    done = False;
    try {
        batch(
            lambda {
                self.pull();
                if not self.disposed {
                    self.subscribers.append(subscription);
                }
            },
        );
        done = True;
    } finally {
        if not done {
            subscription.dispose();
        }
    }
    if self.disposed {
        raise RuntimeError("reactive: the query was disposed as it was subscribed");
    }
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
    done = False;
    try {
        self.schedule(lambda { self.run(); });
        done = True;
    } finally {
        if not done {
            self.scheduled = False;
        }
    }
}

impl Query.run {
    self.scheduled = False;
    if len(self.subscribers) > 0 {
        self.ensure_home();
        batch(
            lambda {
                self.refresh();
                if len(self.subscribers) > 0 and self.kept is not self.delivered {
                    untracked(lambda { self.publish(); });
                }
            },
        );
    }
}

impl Query.refresh {
    if self.refreshing {
        return;
    }
    self.refreshing = True;
    try {
        context = current_context();
        observation = self.observation;
        if (
            observation is not None
            and not self.stale
            and not observation.queued
            and self.checked != context.epoch
        ) {
            for source in observation.live.values() {
                if source.refresh is not None {
                    source.refresh();
                }
                if self.stale or observation.queued {
                    break;
                }
            }
            self.checked = context.epoch;
        }
        if self.stale or (observation is not None and observation.queued) {
            self.evaluate();
        }
    } finally {
        self.refreshing = False;
    }
}

impl Query.pull {
    self.refresh();
    if len(self.kept) > 0 and self.kept is not self.delivered {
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
    context = current_context();
    observation: Observation = self.observation;
    self.evaluating = True;
    self.stale = False;
    done = False;
    try {
        observation.begin();
        context.computing += 1;
        try {
            reading = context.reading;
            context.reading = True;
            try {
                result: T = snapshot(self.compute());
            } finally {
                context.reading = reading;
            }
            observation.end();
            first = len(self.kept) == 0;
            changed = first or not self.equals(self.kept[0], result);
            reverted = (
                changed
                and not first
                and self.kept is not self.delivered
                and self.equals(self.delivered[0], result)
            );
        } finally {
            context.computing -= 1;
        }
        done = True;
    } finally {
        self.evaluating = False;
        if not done {
            self.stale = True;
            observation.abort();
        }
    }
    if self.observation is not observation {
        return;
    }
    if changed {
        self.kept = self.delivered if reverted else [result];
        if first {
            self.delivered = self.kept;
        }
    }
    observation.commit();
    self.checked = context.epoch;
    if changed and not first {
        publish_change(self.source);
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

impl Query.unsubscribe(subscription: Subscription[T]) {
    if subscription.query is not self {
        raise ValueError("reactive: subscription belongs to another query");
    }
    if not subscription.active {
        return;
    }
    self.ensure_home();
    subscription.active = False;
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
    self.query.unsubscribe(self);
}
