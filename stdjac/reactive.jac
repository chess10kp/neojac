"""Observe computations and notify them when their sources change.

Observed code says `Source.read()` where it reads a piece of state and
`Source.invalidate()` where it writes it. Outside an observation a read records
nothing.

On stock runtimes, read a list, dict or set with `read_collection(items)` and
run commands and mutating walkers inside `update(fn)`. The outermost update
compares shallow snapshots of observed collections, even on exceptional exit.
This catches structural writes through aliases, including for `len` queries.
It does not intercept writes outside an update or changes inside the elements.

Scheduling state belongs to an `ExecutionContext`: the current one of the running
thread, or the one whose `run` is on the stack. What a context observes is its own:
another may not write or observe it until the observations of it are disposed, and
is refused with a `RuntimeError`. The runtime is not synchronized, so one context
runs on one thread at a time. A thread or task that copies its starter's
`contextvars` also shares its context; give it one of its own with `run`.

A query derives a value and may not change what is observed while it computes."""

import from contextvars { ContextVar }

obj:pub ExecutionContext {
    has collecting: list[Observation] = [],
        queue: list[Observation] = [],
        depth: int = 0,
        updates: int = 0,
        collections: dict[int, CollectionRead] = {},
        flushing: bool = False,
        computing: int = 0,
        reading: bool = False,
        drains: int = 0,
        keys: int = 0,
        epoch: int = 0,
        on_error: Callable[[Exception], None] | None = None;

    def run(fn: Callable[[], None]);

    def next_key -> int;
}

obj:pub Source {
    has key: int = 0,
        version: int = 0,
        watchers: dict[int, Observation] = {},
        refresh: Callable[[], None] | None = None,
        on_error: Callable[[Exception], None] | None = None,
        idle: Callable[[], None] | None = None,
        owner: ExecutionContext | None = None;

    def read;

    def owned_by(context: ExecutionContext) -> bool;

    def in_use -> bool;

    def ensure_writable;

    def invalidate;
}

obj CollectionRead {
    has items: any,
        previous: any,
        source: Source;
}

obj:pub Broadcast {
    has on_error: Callable[[Exception], None] | None = None,
        sources: list[Source] = [];

    def read;

    def invalidate;
}

obj:pub Observation {
    has notify: Callable[[], None],
        key: int = 0,
        live: dict[int, Source] = {},
        draft: dict[int, Source] = {},
        seen: dict[int, int] = {},
        collecting: bool = False,
        drafted: bool = False,
        missed: bool = False,
        queued: bool = False,
        disposed: bool = False,
        drain: int = 0,
        notified: int = 0,
        on_error: Callable[[Exception], None] | None = None,
        owner: ExecutionContext | None = None;

    def begin;
    def end;

    def commit;

    def abort;

    def dispose;

    def ensure_home;
}

obj:pub Binding[T] {
    has get: Callable[[], T],
        put: Callable[[T], None];
}

obj:pub Subscription[T] {
    has query: Query[T],
        on_change: Callable[[T], None],
        active: bool = True;

    def dispose;
}

obj:pub Query[T] {
    has compute: Callable[[], T],
        same: Callable[[T, T], bool] | None = None,
        schedule: Callable[[Callable[[], None]], None] | None = None,
        source: Source = Source(),
        observation: Observation | None = None,
        kept: list[T] = [],
        delivered: list[T] = [],
        delivery: Observation | None = None,
        checked: int = -1,
        subscribers: list[Subscription[T]] = [],
        stale: bool = True,
        scheduled: bool = False,
        evaluating: bool = False,
        refreshing: bool = False,
        disposed: bool = False;

    def value -> T;
    def:priv cached(context: ExecutionContext) -> T;

    def subscribe(on_change: Callable[[T], None]) -> Subscription[T];

    def unsubscribe(subscription: Subscription[T]);

    def dispose;

    def:priv ensure_home;
    def:priv invalidated;
    def:priv dispatch;
    def:priv run;
    def:priv refresh;
    def:priv pull;
    def:priv equals(left: T, right: T) -> bool;
    def:priv evaluate;
    def:priv publish;
}

def:pub batch(fn: Callable[[], None]);

def:pub update(fn: Callable[[], None]);

def:pub read_collection[T](items: T) -> T;

def:pub observe[T](
    compute: Callable[[], T],
    same: Callable[[T, T], bool] | None = None,
    schedule: Callable[[Callable[[], None]], None] | None = None,
) -> Query[T];

glob _current: ContextVar[ExecutionContext | None] = ContextVar[ExecutionContext
         | None]("stdjac.reactive"),
     FOREIGN: str = "reactive: observed by another execution context";

def current_context -> ExecutionContext;
def writable_context -> ExecutionContext;
def enqueue(
    observation: Observation, on_error: Callable[[Exception], None] | None = None
);
def flush;
def publish_change(source: Source);
def tell_owner(source: Source);
def untracked(fn: Callable[[], None]);
def stop_collecting(observation: Observation);
def record_read(source: Source, context: ExecutionContext);
def release_idle(source: Source);
def discard_draft(observation: Observation);
def snapshot(v: any) -> any;

def:pub begin_update;
def:pub end_update;
