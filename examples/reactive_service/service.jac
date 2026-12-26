"""A service that owns a task graph and shares one observed query of it.

Writing `Task.done`, through the service or any reference to the task, notifies
what read it, and the service notifies of the tasks it adds and drops. Either is
refused before anything changes where the write is not allowed, as inside a
query. Every client of the service subscribes to the same query, so a change is
computed once however many hear it. The service owns the query: `close` releases
every subscription and dependency."""

import from stdjac { Query, Source, Subscription, observe }

node Project {
    has holding: Source = Source();
}

node Task {
    has title: str,
        completion: Source = Source();

    has:priv finished: bool = False;

    has done: bool {
        getter;
        setter(value: bool);
    }
}

edge Holds: Project --> Task {}

obj TaskService {
    has project: Project,
        remaining: Query[int] | None = None;

    def tasks -> list[Task];

    def add(title: str) -> Task;

    def complete(task: Task);

    def drop(task: Task);

    def unfinished -> int;

    def subscribe(on_change: Callable[[int], None]) -> Subscription[int];

    def close;
}

def open_service -> TaskService;
