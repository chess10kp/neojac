"""Observe computations and notify them when their sources change.

Observed code says `Source.read()` where it reads a piece of state and
`Source.invalidate()` where it writes it. Outside an observation a read records
nothing. The runtime's state is one per program and is not synchronized: a program
observes and invalidates on one execution context at a time."""

obj:pub Source {
    has key: int = 0,
        version: int = 0,
        watchers: dict[int, Observation] = {},
        refresh: Callable[[], None] | None = None,
        on_error: Callable[[Exception], None] | None = None;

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
        on_error: Callable[[Exception], None] | None = None;

    def begin;
    def end;

    def commit;

    def abort;

    def dispose;
}

obj:pub Binding[T] {
    has get: Callable[[], T],
        put: Callable[[T], None];
}

obj:pub Subscription {
    has query: any,
        on_change: Callable[[any], None],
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
        subscribers: list[Subscription] = [],
        stale: bool = True,
        scheduled: bool = False,
        evaluating: bool = False,
        disposed: bool = False;

    def value -> T;

    def subscribe(on_change: Callable[[T], None]) -> Subscription;

    def dispose;

    def:priv invalidated;
    def:priv dispatch;
    def:priv run;
    def:priv refresh;
    def:priv pull;
    def:priv equals(left: T, right: T) -> bool;
    def:priv evaluate;
    def:priv publish;
    def:priv unsubscribe(subscription: Subscription);
}

def:pub batch(fn: Callable[[], None]);

def:pub observe[T](
    compute: Callable[[], T],
    same: Callable[[T, T], bool] | None = None,
    schedule: Callable[[Callable[[], None]], None] | None = None,
) -> Query[T];

obj Runtime {
    has collecting: list[Observation] = [],
        queue: list[Observation] = [],
        depth: int = 0,
        flushing: bool = False,
        drains: int = 0,
        keys: int = 0,
        epoch: int = 0,
        on_error: Callable[[Exception], None] | None = None;
}

glob _runtime: Runtime = Runtime();

def next_key -> int;
def enqueue(
    observation: Observation, on_error: Callable[[Exception], None] | None = None
);
def flush;
def untracked(fn: Callable[[], None]);
def stop_collecting(observation: Observation);
def snapshot(v: any) -> any;
