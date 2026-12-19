# Linux readiness worker

[reactor.rs](reactor.rs) implements one worker per UI owner. It needs Rust's
standard library and Linux's `poll` and `fcntl` system interfaces. Run
`python3 verify_reactor.py` from this directory for the standalone tests.
The [recorded run](reactor-evidence.json) checks idle operation, TCP and Unix
socket readiness, hangup, ownership, failed replacement, cancellation races
and joined shutdown. The standalone tests do not embed a Jac selector in Rune.

## Owner protocol

1. Create a `reactor::ReadinessReactor` with a nonblocking, thread-safe wake
   function. It must only request a UI turn. Invoking Jac, waiting for the UI
   thread, or taking a lock held by the owner here can deadlock replacement.
2. On the UI thread, supply a complete slice of `reactor::Interest` entries
   to `replace(generation, interests)`. Combine read and write flags per fd
   and keep the original descriptors open through this call. Use a new,
   strictly increasing nonzero `u64` generation each time. The reactor
   duplicates each fd with close-on-exec. Failed validation or duplication
   leaves the previous snapshot armed.
3. On a UI wake, use `take_ready()` to claim the current generation once.
   Ignore stale queued wakes. The worker disarms the entire snapshot on
   readiness, including errors and hangups. Only the UI selector should
   perform its zero-timeout readiness pass and advance tasks. Reinstall
   the current interests after the turn, even if the descriptors are unchanged.
   Timers and other UI work require separate scheduling.
4. To retire registrations, replace the snapshot before reusing the logical
   registrations. An empty slice retires every descriptor. Replacement waits
   for the worker to release its old copies and finish any old wake callback.
   Handle errors by stopping the driver and reporting the failure.
5. Call `shutdown()` before releasing the UI wake handle. It wakes the idle
   worker, joins it, releases control sockets and clears pending readiness.
   Dropping the reactor also joins the worker. Use explicit shutdown to
   observe worker errors.

The worker never reads or writes the application descriptors. Its only
control traffic is a byte per replacement on a private Unix socket pair.
It blocks in `poll` with an infinite timeout until control traffic or
readiness arrives.

## Jac on X11

The [window fixture](async_window.jac) arms a deadline and a TCP read
explicitly. Rune wakes the owner, which checks the generation and runs a
single asyncio turn using `call_soon(loop.stop)` and `run_forever()`.
The worker retains a duplicate of the descriptor. Only the UI reader
consumes the byte. The [release record](async-window-evidence.json) captures
two runs, each with one visible window and the installed values 0, 1 and 2.
The verifier withholds the byte for 250 ms to check for idle spinning.

```sh
./bounded_build.sh xvfb-run -a python3 verify_async_window.py --rune-source "$RUNE_SOURCE"
```

The current Jac bridge programs one descriptor at a time. Arbitrary
tasks still need a public way to expose their next deadline and selector
interests to the host.
