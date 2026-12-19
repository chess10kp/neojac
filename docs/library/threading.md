---
description: The native threading, queue, concurrent.futures, contextvars, sched and _thread modules - threads of the program's own, the locks and queues they share, thread pools and futures, context variables and a scheduler - how threads share objects and run code in parallel.
keywords: threading, threading.Shared, threading.Transfer, threading.ConcurrentList, threading.ConcurrentDict, threading.Thread, threading.Lock, threading.RLock, threading.Condition, threading.Semaphore, threading.Event, threading.Barrier, threading.Timer, threading.local, threads, multithreading, queue, queue.Queue, queue.SimpleQueue, queue.LifoQueue, queue.PriorityQueue, queue.Empty, queue.Full, queue.ShutDown, concurrent, concurrent.futures, ThreadPoolExecutor, concurrent.futures.Future, as_completed, contextvars, contextvars.ContextVar, contextvars.Context, copy_context, sched, sched.scheduler, _thread
---
# threading, queue and concurrent.futures

These six native modules follow the interfaces of CPython 3.15, with
ownership checks and synchronization for native Jac workers. See
[The library](index.md) or run `neojac docs library`.

| Module | What it has |
|---|---|
| `threading` | `Shared`, `Transfer`, `ConcurrentList`, `ConcurrentDict`, `Thread`, `Timer`, `Lock`, `RLock`, `Condition`, `Semaphore`, `BoundedSemaphore`, `Event`, `Barrier`, `local`, and the functions that name the threads running |
| `queue` | `Queue`, `LifoQueue`, `PriorityQueue` and `SimpleQueue`, which hand items from thread to thread |
| `concurrent.futures` | `ThreadPoolExecutor`, `Future`, `wait`, `as_completed` |
| `contextvars` | `ContextVar`, `Context`, `Token`, `copy_context` |
| `sched` | `scheduler`, a queue of events run in the order of their times |
| `_thread` | What `threading` is written over: `start_new_thread`, `allocate_lock`, `get_ident` |

A native program can use these modules without CPython. The runtime starts
operating system threads that can run Jac code on separate cores.

```jac
import threading;
import queue;
import from concurrent.futures { ThreadPoolExecutor }

glob results: threading.ConcurrentList[int] = threading.ConcurrentList[int]();

def work(n: int) -> None {
    results.append(n * n);
}

def consume(jobs: queue.Queue[int | None], totals: threading.ConcurrentList[int]) -> None {
    total = 0;
    while True {
        job = jobs.get();
        if job is None {
            break;
        }
        total += job;
        jobs.task_done();
    }
    totals.append(total);
}

def cube(n: int) -> int {
    return n * n * n;
}

with entry {
    threads = [threading.Thread(target=work, args=(i,), name=f"square-{i}") for i in range(4)];
    for t in threads {
        t.start();
    }
    for t in threads {
        t.join();
    }
    print(sorted(results.snapshot()), threads[0].name, threads[0].is_alive());
    jobs: queue.Queue[int | None] = queue.Queue(maxsize=2);
    totals = threading.ConcurrentList[int]();
    consumer = threading.Thread(target=consume, args=(jobs, totals));
    consumer.start();
    for n in range(10) {
        jobs.put(n);
    }
    jobs.join();
    jobs.put(None);
    consumer.join();
    print(totals.snapshot(), jobs.qsize());
    with ThreadPoolExecutor(max_workers=3) as pool {
        future = pool.submit(cube, 5);
        print(list(pool.map(cube, [1, 2, 3])), future.result());
    }
    done = threading.Event();
    timer = threading.Timer(0.01, done.set);
    timer.start();
    print(done.wait(5.0), threading.current_thread().name, threading.main_thread().name);
    timer.join();
    print(threading.active_count());
}
```

```output
[0, 1, 4, 9] square-0 False
[45] 0
[1, 8, 27] 125
True MainThread MainThread
1
```

## How threads share data

Native threads run independently on a shared heap. Two workers can execute Jac code on
different cores, including calls through function values. Neither a function call nor a
sequence of assignments excludes another thread.

Choose how each value reaches a worker.

- Pass a scalar, a string or another immutable value to share it safely.
- For a list or object shared by readers, freeze its owner with `imm` and
  declare the target parameter `imm`. The sender and workers can then read
  the same object. Passing a fresh list or its unique owner to an `imm`
  parameter freezes it at the call.
- Give a worker an `own` argument when it should become the only owner. Keep no other
  reference to the mutable data. After the transfer the sender cannot use its old name.
- A `lin` parameter requires the call to run. A native `flow` can take it.
  A thread that might never start or a queued executor call that might be
  cancelled cannot promise to consume it.
- Use a [scoped task loan](../language/async.md#tasks-flow-and-wait) to let a task
  borrow data until the caller joins it.
- Use [Shared](#shared-values) to access several fields together or a
  [concurrent collection](#concurrent-collections) for individual operations.
  Every participant must use the same handle.

The same rules cover closures, bound methods and globals used by a callback. A
`Lock` can coordinate a protocol, but taking a lock near a call does not change the
type of an ordinary mutable list. Access it through a guarded owner or use
`ConcurrentList`. A thread keeps its target and argument storage private. The first
invocation of its default `run` claims the target.

In a program that embeds Python, access to CPython objects follows
[Python's GIL rules](../interop/python-values.md#classes-threads-and-async).

As the program ends, the threads that are not daemons are waited for, then the functions
`atexit` registered run. A thread's uncaught exception is reported on stderr by
`threading.excepthook`, with its traceback, and ends that thread only.

## Shared values

Native Jac's `threading.Shared[T]` takes ownership of an object. Pass the
handle to each worker. A `with` block locks the handle and lends the object
to one worker for the duration of the block.

```jac
import from threading { Shared }

obj Counter {
    has n: int = 0;
}

def bump(counter: Shared[Counter]) {
    with counter as value {
        value.n += 1;
    }
}

with entry {
    counter = Shared[Counter](Counter());
    first = flow bump(counter);
    second = flow bump(counter);
    wait first;
    wait second;
    with counter as value {
        print(value.n);
    }
}
```

The two calls update the same object and the program prints `2`. Construction
requires a unique value. If you pass an existing variable to `Shared`, you
give it up. Scalars such as `int` are copied on access, so put a scalar in a
field as in the example.

The block releases the lock even when an exception leaves it. The borrow
must end inside the block. Copy out the fields you need before you leave,
and keep `wait`, `await`, `yield` and parallel loops outside. A task that
borrows an owner can force the caller to wait when that owner is written
or dropped. Launch the task and wait for it before entering the block.
The compiler also checks helpers called in the block. An indirect call whose target
cannot be verified may suspend, so move it outside the block.

To update two counters together, request both handles in one block.

```jac
def transfer(source: Shared[Counter], destination: Shared[Counter]) {
    with source as src, destination as dst {
        src.n -= 1;
        dst.n += 1;
    }
}
```

Jac evaluates adjacent, independent `Shared` handles from left to right. It
acquires each distinct guard once in a consistent order, even if another
worker lists the same handles in reverse. The aliases still bind in source
order. If both names refer to the same counter, the transfer leaves its
value unchanged. The guards release in reverse acquisition order.

A separate context manager or a handle expression that uses an earlier
alias starts a nested scope. A nested guard raises `RuntimeError` if the
thread already holds that handle or if acquiring it would block. The
outer guard stays held until its own block ends.

## Handing a mutable value to one worker

A `Transfer[T]` moves ownership into a handle that can travel through a
queue. Constructing the handle consumes the original mutable value. Jac
rejects an existing alias or a later use of that value by the sender.
The first call to `take()` claims the value without copying it. Any other
claim raises `RuntimeError`, even if two workers try at the same time.

```jac
import from queue { SimpleQueue }
import from threading { Thread, Transfer }

def receive_batch(inbox: SimpleQueue[Transfer[list[int]]]) {
    batch = inbox.get().take();
    batch.append(3);
    print(batch);
}

with entry {
    inbox = SimpleQueue[Transfer[list[int]]]();
    worker = Thread(target=receive_batch, args=(inbox,));
    worker.start();
    data = [1, 2];
    inbox.put(Transfer[list[int]](data));
    worker.join();
}
```

```output
[1, 2, 3]
```

## Concurrent collections

Each operation on a `ConcurrentList[T]` or `ConcurrentDict[K, V]` holds
the collection's lock. Use `snapshot()` to get an ordinary list or dict
that you can iterate after the lock is released.

```jac
import from threading { ConcurrentList }

with entry {
    values = ConcurrentList[int]();
    a = flow values.append(1);
    b = flow values.append(2);
    wait a;
    wait b;
    print(sorted(values.snapshot()));
}
```

Both collections support `len`, indexing, assignment, `pop` and `snapshot`.
A list also supports `append`. A dictionary's `setdefault(key, value)`
checks the key and inserts the value if absent in one operation. Two
workers racing to insert a value at the same key both receive the value
that won.

The snapshot copies the collection and retains the same entries. The type
arguments must therefore be safe to share. For a mutable object, store
a `Shared[T]` handle and borrow the object through `with` after retrieving
it. A read followed by a write, such as `counts[key] += 1`, takes two
operations. Use a guarded object when the group must be indivisible.

## threading

| Name | What it is |
|---|---|
| `Thread(group=None, target=None, name=None, args=(), kwargs=None, *, daemon=None, context=None)` | A thread: `start`, `run`, `join(timeout=None)`, `is_alive`, `name`, `ident`, `native_id`, `daemon`. A subclass overrides `run` |
| `Timer(interval, function, args=None, kwargs=None)` | A thread that calls `function` after `interval` seconds, unless `cancel()` comes first |
| `Lock`, `RLock` | A lock one thread holds at a time, and one its holder may take again: `acquire(blocking=True, timeout=-1)`, `release`, `locked`, `with` |
| `Condition(lock=None)` | `wait(timeout=None)`, `wait_for(predicate, timeout=None)`, `notify(n=1)`, `notify_all`, with its lock held |
| `Semaphore(value=1)`, `BoundedSemaphore(value=1)` | A counter `acquire` takes from and `release(n=1)` gives to |
| `Event` | A flag: `set`, `clear`, `is_set`, `wait(timeout=None)` |
| `Barrier(parties, action=None, timeout=None)` | A point threads `wait` at until all are there; `reset`, `abort`, `BrokenBarrierError` |
| `local` | An object whose attributes each thread has its own of |
| `current_thread`, `main_thread`, `enumerate`, `active_count`, `get_ident`, `get_native_id` | The threads running |
| `excepthook`, `ExceptHookArgs`, `stack_size`, `TIMEOUT_MAX`, `ThreadError` | As CPython's |
| `serialize_iterator`, `synchronized_iterator`, `concurrent_tee` | Python 3.15's iterators shared between threads; a `serialize_iterator`'s `send`, `throw` and `close` reach the generator it wraps, one thread at a time |

The messages are CPython's: starting a thread twice raises
`RuntimeError: threads can only be started once`, releasing a lock that is not held
`RuntimeError: release unlocked lock`, and waiting on a condition whose lock is not held
`RuntimeError: cannot wait on un-acquired lock`.

For a native `Thread`, pass an owned or frozen list in `args`, as in
`Thread(target=read, args=(values,))`. The compiler matches each position to
the target's parameters. The constructor copies the `kwargs` dictionary
and checks that each value can be shared. Changing the dictionary later
leaves the thread's arguments unchanged.

A native `Timer` takes its callback and arguments at construction. The same
ownership rules apply as for `Thread`. A positional argument for an `own`
parameter moves into the timer, even if you later cancel it. The timer keeps
the invocation private. Cancellation before execution releases it, and a
callback that has already started runs to completion. The `finished` event
is set after cancellation or when the callback exits, including on error.

On native Jac, `threading.enumerate()` and `threading.active_count()` include
scheduler workers while they execute user work. Idle workers stay available
for reuse and disappear from both views before their task reports completion.
Explicit threads remain visible throughout their lifetime. Use `wait` for a
task and `join()` for a thread you started.

A thread starts in an empty `contextvars.Context` unless `context=` gives it one, as in CPython.

## queue

`Queue(maxsize=0)` delivers items in the order they arrive. `LifoQueue`
delivers the last item first and `PriorityQueue` the lowest. Use
`queue.Queue[int]` for a queue of integers. A bounded queue makes
`put(item, block=True, timeout=None)` wait for room. A consumer calling
`get(block=True, timeout=None)` waits for an item. A timeout raises `Full`
on a put and `Empty` on a get.

Use `task_done()` for each completed item. `join()` waits until all items
are accounted for. After `shutdown()`, puts raise `ShutDown` and gets can
drain the remaining items before raising `ShutDown`. With
`shutdown(immediate=True)`, the queue discards pending items.

`SimpleQueue` is unbounded. Its `put` and `put_nowait` never wait for room.
Use `get_nowait()` to take an item or raise `Empty` in one operation. The
values returned by `qsize()` and `empty()` describe the queue at that instant.
Another worker can take an item before your next call.

## concurrent.futures

`ThreadPoolExecutor(max_workers=None, thread_name_prefix="", initializer=None, initargs=())`
runs calls on a pool of threads: `submit(fn, *args, **kwargs)` gives a `Future`,
`map(fn, *iterables, timeout=None, chunksize=1, buffersize=None)` the results in order, and
`shutdown(wait=True, cancel_futures=False)`, or leaving its `with` block, ends it. A `Future`
has `result(timeout=None)`, `exception`, `done`, `running`, `cancel`, `cancelled` and
`add_done_callback`; `wait(fs, timeout=None, return_when=ALL_COMPLETED)` and
`as_completed(fs, timeout=None)` wait for several. `result()` raises what the call raised.

Native `submit` checks both positional arguments and explicit keywords
against the target's parameters. If `read` declares `values: imm list[int]`,
`pool.submit(read, values=data)` and `pool.submit(read, data)` obey the same
ownership rules. A dynamic `**options` dictionary cannot establish which
parameter receives each value.

Native executors use the same work-stealing scheduler as `flow` tasks. Each
executor has its own workers so that `max_workers`, thread names, initializers
and shutdown apply to that executor. A worker can run a task another worker
submitted to the same pool while the submitting worker is busy. Execution order
can differ from submission order. `map` still yields results in input order.

A completion callback can run on the worker that completed the future.
It can read a shareable result such as an integer or a concurrent collection.
For an ordinary mutable result, only the thread that created the future
can call `result()` successfully. A callback running on another thread gets
`TypeError` if it tries to read that result. Use `Transfer` to let a single
recipient claim a mutable value.

When a native worker calls `result()`, `exception()`, `wait` or `as_completed`
without a timeout, it can run a queued call it is waiting for on its own
executor. This lets a single worker submit a child and use its result.
A timed wait leaves execution to other workers. Avoid cyclic dependencies
and release any lock the child needs before waiting.

With `shutdown(cancel_futures=True)`, the executor cancels queued calls and
lets running calls finish. The cancelled futures count as complete for
`wait` and `as_completed`. A completion callback can inspect the closed
executor. Submitting more work to it raises `RuntimeError`.

## contextvars and sched

A `ContextVar` holds a value for the current context: each thread has its own, and
`Context.run` makes another current for one call. `sched.scheduler(timefunc, delayfunc)` runs
events at their times, by `time.monotonic` and `time.sleep` unless given others, so a clock of
the program's own schedules too:

```jac
import contextvars;
import queue;
import sched;
import threading;

glob request: contextvars.ContextVar[str] = contextvars.ContextVar("request", default="none"),
     clock: float = 0.0;

def show(label: str) -> None {
    print(label, request.get());
}

def now -> float {
    return clock;
}

def advance(delay: float) -> None {
    clock += delay;
}

def at(what: str) -> None {
    print(what, "at", clock);
}

with entry {
    token = request.set("first");
    saved = contextvars.copy_context();
    request.set("second");
    saved.run(show, "in the copy:");
    show("here:");
    request.reset(token);
    t = threading.Thread(target=show, args=("in a new thread:",));
    t.start();
    t.join();
    print(request.get(), saved[request], len(saved));
    s = sched.scheduler(now, advance);
    s.enter(5.0, 1, at, ("backup",));
    late = s.enter(9.0, 1, at, ("never",));
    s.enter(2.0, 2, at, ("report",));
    s.enter(2.0, 1, at, ("rotate",));
    s.cancel(late);
    print(len(s.queue), s.run(), s.empty());
    lifo: queue.LifoQueue[str] = queue.LifoQueue();
    ranked: queue.PriorityQueue[tuple[int, str]] = queue.PriorityQueue();
    for (n, word) in [(2, "b"), (1, "a"), (3, "c")] {
        lifo.put(word);
        ranked.put((n, word));
    }
    print(lifo.get(), ranked.get(), ranked.qsize());
    try {
        lifo.get(timeout=0.01);
        lifo.get(timeout=0.01);
        lifo.get(block=False);
    } except queue.Empty {
        print("Empty");
    }
}
```

```output
in the copy: first
here: second
in a new thread: none
none first 1
rotate at 2.0
report at 2.0
backup at 5.0
3 None True
c (1, 'a') 2
Empty
```

| Name | What it is |
|---|---|
| `ContextVar(name, *, default)` | `get(default)`, `set(value)` giving a `Token`, `reset(token)`, `name`; `get` with no value and no default raises `LookupError` |
| `Token` | `var`, `old_value`, `Token.MISSING`; used once, by `reset` or as a context manager (a second time raises `RuntimeError`) |
| `Context`, `copy_context()` | A mapping of variables to values: `run(callable, *args, **kwargs)`, `copy`, `get`, indexing, `in`, `len`, iteration, `keys`, `values`, `items` |
| `sched.scheduler(timefunc=time.monotonic, delayfunc=time.sleep)` | `enter(delay, priority, action, argument=(), kwargs={})`, `enterabs(time, ...)`, `cancel(event)`, `empty`, `run(blocking=True)`, `queue`; `run(blocking=False)` runs what is due and returns the delay until the next event |
| `sched.Event` | An event: `time`, `priority`, `sequence`, `action`, `argument`, `kwargs`, ordered by time and then priority |

## Differences from CPython

- **`threading.settrace`, `setprofile` and their `_all_threads` forms are left out** (E5142):
  they hook the tracing of Python frames, which a native program does not have. `gettrace()` and
  `getprofile()` return `None`.
- **`concurrent.futures.ProcessPoolExecutor` and `InterpreterPoolExecutor` are left out**
  (E5142): they send Python functions to other processes and interpreters by pickling them. Use
  `ThreadPoolExecutor` or [`flow`](../language/async.md#tasks-flow-and-wait) for calls that
  wait, `flow for` for work on the processors, or [subprocess](subprocess.md) for another
  program.
- **A `ThreadPoolExecutor` dropped without `shutdown()` keeps its threads until the program
  ends**, when they are stopped and joined; CPython's end when the executor is collected. Use
  `with`, or call `shutdown()`.
- **A thread's target is called with the types it declares.** `args` holding a value of
  another type raises `TypeError: expected int, found str` in the thread, as a call through any
  function value does.
- Use `queue.Queue` or `queue.SimpleQueue` to hand items between threads.
  Keep an ordinary `collections.deque` with one owner or guard it with `Shared`.

```jac
# expect: E5142
import from concurrent.futures { ProcessPoolExecutor }

with entry {
    print("unreachable");
}
```

## Running in parallel

Two native threads can execute independent numeric loops at the same time. In this example,
each call has its own `x` and `i`. Several calls can run on different cores.

```jac
import from concurrent.futures { ThreadPoolExecutor }

def residue(seed: int) -> int {
    x = seed;
    for i in range(1000) {
        x = (x * 17 - i) % 65537;
    }
    return x;
}

with entry {
    with ThreadPoolExecutor(max_workers=2) as pool {
        print(list(pool.map(residue, [1, 2])));
    }
}
```

```output
[62097, 33651]
```

Each worker can also allocate objects and work on its own mutable data. A worker
waiting for a lock or I/O leaves other workers free to run. A cycle collection can
briefly pause workers to trace references. Small tasks can cost more to schedule than
they save, and contention on the same shared object limits speedup.

To split one loop across several processors, use `flow for`. The language also provides atomics
for shared integers.

| Form | What it does | Page |
|---|---|---|
| `flow for` | Splits independent iterations into up to `JAC_THREADS` chunks (default 4). The caller and native task workers run the chunks and join before the loop ends. | [Control flow](../language/control-flow.md), [Parallel loops over tensors](../accel/parallel-loops.md) |
| `atomics.Atomic[T]` | An integer that threads change in one step | [Atomics](../language/numbers-atomics.md) (`neojac docs atomics`) |

`JAC_THREADS` is described with the other environment variables in
[Environment](../reference/environment.md) (`neojac docs JAC_THREADS`).

## Python's threads

`importlib.import_module("threading")` is CPython's `threading`, in a program that embeds
CPython. Its threads may call Jac functions. They follow the same rules for sharing the
runtime and computing independently. See [Python values](../interop/python-values.md)
(`neojac docs interop/python-values`).

## Where to go next

- Sockets and servers, which threads usually wait on: [socket](socket.md).
- Tasks of one thread, which take turns at each `await`: [asyncio](asyncio.md).
- Child processes: [subprocess](subprocess.md).
- Every native module: [Standard-library modules](stdlib.md).
