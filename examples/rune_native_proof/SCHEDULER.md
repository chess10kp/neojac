# Asyncio scheduling in a Rune window

The [Linux event loop](../../stdjac/native_asyncio.jac) discovers ordinary
asyncio timers and socket waits. The [explicit scheduler](../../stdjac/native_scheduler.jac)
also supports component-owned jobs with guarded state updates. Both run
coroutines on the UI thread. Use one of these drivers per window. The
readiness worker wakes Rune and leaves all reads, writes and application
callbacks to the UI thread.

## Automatic event loop on Linux

The [window adapter](desktop_asyncio.jac) supplies the descriptor and timer
callbacks for `desktop_asyncio()`. Create this loop on the UI thread, then
use `spawn_async(host, start)` for a zero-argument coroutine factory.
Inside the job use ordinary asyncio APIs such as `await asyncio.sleep(0.08)`
and `await asyncio.get_running_loop().sock_recv(client, 1)`. The client must
be nonblocking. Retain the returned task for `cancel_async(host, task)`.

Call `asyncio_turn(host)` on each Rune poll before rendering dirty state.
The return value indicates whether jobs started by `spawn_async` remain.
It excludes detached tasks and callbacks, so continue polling on host wakes
until the window closes. A job that spawns children should normally await
them. Exceptions from managed tasks surface in the poll. If several fail
in a single turn the driver retrieves all errors and raises the first.
Catch failures at the native callback boundary.

The adapter passes a subclass of `selectors.EpollSelector` to
`asyncio.SelectorEventLoop`. Each poll runs one nonblocking selector pass.
On the next selector call, the subclass records the requested timeout
and raises a private exception to return from `run_forever` before another
batch runs. This relies on neojac's native selector loop handing the next
wait to `select` and restoring loop context on exceptions. It uses public
APIs and does not inspect asyncio internals. A zero timeout requests an
immediate turn, a positive timeout sets a Rune deadline, and an absent
timeout leaves the window idle.

The reactor watches the epoll descriptor returned by `fileno()`. Linux
marks it readable when the selector has events. This includes changes
made by asyncio during the turn and the self-pipe used by
`loop.call_soon_threadsafe`. The UI thread rearms that single descriptor
after each generation fires. The worker never drains it.

Call `close_async(host)` before releasing UI state. After
`run_async_window` has returned and joined the reactor use
`close_async(host, True)`. Close requests cancellation for outstanding
loop tasks, joins them, then shuts down asynchronous generators and the
default executor. Jobs and worker functions must cooperate with shutdown.
Blocking code, ignored cancellation or tasks created during final cleanup
can prevent a clean shutdown.

## Component jobs

For ordinary asyncio, use [`run_async_component`](desktop_driver.jac).
The view receives the root, revision number and `UiLoop`. Register
[`async_effect`](../../stdjac/native_async_effects.jac) on a frame with
one of that frame's local state cells. A timer coroutine might look like this.

```jac
async def advance(handle: AsyncCell[int]) {
    await asyncio.sleep(0.1);
    handle.publish(1);
}
```

In the view, call
`async_effect(ui, frame, "timer", [], host, count, advance)`.
The job starts on commit. Keep the loop and cell stable across renders for
the same effect name and dependencies. Include inputs that should restart
the job in the dependency list. A changed dependency or unmount revokes
the handle before requesting cancellation. The handle also rejects writes
from other threads and writes after the job finishes. Closing the host
immediately disables publication, even if a coroutine clears its own cancellation count
in cleanup. Propagate `asyncio.CancelledError` after cleaning up.
See the [live example](../rune_live/impl/main.impl.jac) for a complete view.

Use [`run_scheduled_component`](desktop_driver.jac) to let the desktop driver
own the scheduler, poll it before rendering and shut it down when the window
closes. The view receives the root, revision number and scheduler. Register
[`scheduled_effect`](../../stdjac/native_jobs.jac) on a frame with one of
that frame's reactive cells. For example, inside a view with a local
`count` cell and a coroutine `load(scheduler, handle)`, use

```jac
scheduled_effect(
    ui, frame, "load", [item_id], scheduler, count,
    lambda (handle: ScheduledCell[int]) -> Coroutine[any, any, None] {
        return load(scheduler, handle);
    }
);
```

The coroutine starts after commit. Use `handle.publish(value)` to write the
result. It returns false for a stale job. Keep the same scheduler and target
cell while the effect name and dependencies are unchanged. Include all
inputs that require a restart in the string dependency list. A changed
dependency or unmount revokes the handle before requesting cancellation.
Completion, including an exception, also revokes the handle. Avoid capturing
the raw cell for asynchronous writes because they bypass the job guard.

## Explicit deadlines and descriptor waits

1. Create one `desktop_scheduler()` for a window using `run_async_window`.
   Use the same UI thread for every call. Give this scheduler exclusive use
   of the window's readiness registrations.
2. Start each job with `start_job(scheduler, start)`. The zero-argument
   factory returns a coroutine. Retain the returned task to cancel it later.
3. Inside a job, use `await delay_job(scheduler, seconds)` for a monotonic
   deadline. Zero seconds yields to the next turn. Use
   `await wait_descriptor(scheduler, fd)` before reading, or pass `True` as
   the third argument before writing. Use nonblocking descriptors. Keep the
   original descriptor open until the wait finishes or cancellation is
   processed. Handle short reads, EOF and readiness races in the application.
4. Call `desktop_turn(scheduler)` on each Rune poll before rendering dirty
   component state. Each call runs one bounded selector turn, reaps finished
   jobs and returns whether jobs remain. Task errors propagate from this
   call. Catch them at the native callback boundary. A set of task writes
   can be followed by one `poll_view` call.
5. Call `cancel_job(scheduler, task)` for individual cancellation. This
   schedules the task's cleanup for the next turn and rejects a task from a
   different scheduler. On shutdown call `close_scheduler(scheduler)` before
   releasing UI state. If `run_async_window` has already returned and joined
   the worker, pass `True` as the second argument. Closing cancels and joins
   cooperative jobs. A task that blocks or ignores cancellation can still
   prevent shutdown.

This explicit API tracks its own waits. It does not discover arbitrary
asyncio timers, selector changes or task continuations. A job using
`asyncio.sleep`, directly awaiting another task or using a third-party
async client may stall without an extra wake. Use the registration APIs
above, or arrange an explicit UI-thread `notify_scheduler` when work
becomes ready. A host must arrange the initial poll. The scheduler cannot
interrupt synchronous code.

## Nonblocking streams

The [socket helpers](../../stdjac/native_sockets.jac) operate on connected
stream sockets. Set `stream.setblocking(False)` before use and retain the
socket until its operation finishes. Avoid sharing the same read or write
direction with another job.

* `await recv_socket(scheduler, stream, limit, timeout)` returns up to
  `limit` bytes, including short reads. The limit is 1 through 65,536.
  An empty result means EOF.
* `await send_socket(scheduler, stream, data, timeout)` sends the full
  payload in chunks of at most 65,536 bytes. It waits for readiness before
  each send, allowing other jobs to run between chunks.

The positive timeout in seconds covers the entire operation, including
retries after readiness races. The helper registers a scheduler deadline
to wake the UI for the asyncio timeout. A timeout raises `TimeoutError`.
Cancellation propagates to the caller. A failed or cancelled send may have
already written a prefix. The caller retains responsibility for closing
the socket.

## Readiness and retirement

[DescriptorSnapshot](multiple_interests.rs) holds the requested interests
until `install(generation)`. Each descriptor can occur once per batch.
Build a fresh batch for every replacement. An empty batch removes all
interests. A malformed entry poisons the entire batch. Installation consumes
the batch even on failure. Keep the original descriptors open and their
numbers unchanged until installation returns.

The [reactor](reactor.rs) validates and duplicates descriptor numbers before
accepting the replacement. It releases the previous duplicates before
acknowledging a new generation. One ready descriptor disarms the entire
snapshot. The UI selector checks all live descriptors, merges opposite
directions on a single descriptor and rearms the remaining interests. A
second simultaneous waiter for the same direction is rejected. An old
generation cannot dispatch a reader for a later snapshot.

## Verification

Run the following commands in this directory with the Linux linking
environment from [the proof README](README.md) and a pinned checkout in
`RUNE_SOURCE`. The three release commands require Xvfb and xdotool.

```sh
python3 verify_asyncio.py
python3 verify_async_effects.py
python3 verify_scheduler.py
python3 verify_jobs.py
python3 verify_sockets.py
python3 -m unittest test_verify_multiple_interests test_verify_async_records
./bounded_build.sh xvfb-run -a python3 verify_multiple_interests.py --rune-source "$RUNE_SOURCE"
./bounded_build.sh xvfb-run -a python3 verify_scheduler_window.py --rune-source "$RUNE_SOURCE"
./bounded_build.sh xvfb-run -a python3 verify_scheduler_window.py --automatic --rune-source "$RUNE_SOURCE"
```

The [automatic driver record](asyncio-evidence.json) covers native timers,
zero-delay yields, TCP readiness, awaiting a child task, a worker posting to
the UI thread, cancellation, simultaneous failures and reentry guards.
The [async effect record](async_effects-evidence.json) covers ownership,
worker write rejection, failed jobs, unmount during socket readiness and
both shutdown orders with cancellation counts cleared in cleanup.
The [explicit driver record](scheduler-evidence.json) covers deadline ordering,
two independent readers, one duplex TCP connection, cancellation during
readiness, duplicate registrations, reentrancy and task errors. The test
host records exactly which descriptor masks and deadlines were requested.
The [component jobs record](jobs-evidence.json) covers candidate abort,
sibling cell rejection, dependency replacement, unmount, completion and
both root-first and scheduler-first shutdown.
The [socket record](sockets-evidence.json) covers a 65,537 byte loopback
transfer, short reads, EOF, timeouts, cancellation at expiry, stale
readiness, rejection of datagrams and blocking-mode changes while waiting.

The [direct registration fixture](multiple_interests.jac) coordinates two
TCP readers from one coroutine. Its [X11 report](multiple-interests-evidence.json)
records one idle poll in each arrival order. The [scheduler fixture](scheduler_window.jac)
starts three separate jobs, an 80 ms timer and two readers.
The [automatic fixture](asyncio_window.jac) uses standard asyncio coroutines
without explicit descriptor or deadline registration. After an 80 ms timer,
it awaits a delayed `asyncio.to_thread` result and checks that continuation
runs on the original thread before allowing the first TCP input. The
[explicit scheduler](scheduler-window-evidence.json) and
[automatic asyncio](asyncio-window-evidence.json) release reports each
record three idle polls per arrival order and no application stderr.

All three X11 verifiers try each arrival order, wait 250 ms before each
input, send a
stray byte to the retired socket, check that the window remains visible and
require three committed revisions. These are sequential arrivals. The
scheduler fixture counts polls without application progress after its
first signal, including selector turns that schedule task continuations.
The cap of fourteen polls over two waits detects continuous 16 ms ticks
in this controlled setup.

Use `python3 verify_async_records.py` to audit the saved X11 reports.
This checks both arrival orders, the recorded poll counts, source hashes,
staged Jac modules and assembled Rust host. The manifest contains a local
cache path. The audit checks its hash format and compares staged lockfile
hashes between reports. Rebuilding the programs verifies the full Cargo
stages again.
