"""Ordered shutdown and work that arrives after it.

retained_shutdown refuses while a dispatch is running (BUSY, nothing changes),
and otherwise rejects new work, drops every retained runtime with its handler
and tree, and runs the releases an ended thread queued. Work after shutdown is
answered with a named status (-3) and never queued; a late open or replace
releases the context it was given. A second shutdown does nothing.

Releases of contexts that never got a registration (a replace on a closed
handle, anything after shutdown) are queued and run by retained_drain_releases,
never on the thread that called, which may be a Jac worker. The gates below call
from `flow` workers and record whether a release ran inside the drain.
Shutdown is refused (-6) while another thread owns a registration, and a
request that lost the race with shutdown is released by the next drain.
"""

import from desktop {
    retained_open,
    retained_click,
    retained_replace,
    retained_close,
    retained_shutdown,
    retained_drain_releases,
    retained_late_submit_replace,
    retained_open_and_exit_thread,
    retained_pending_releases,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
}
import from time { sleep }

glob released: int = 0;
glob busy_status: int = 0;
glob checked_released: int = 0;
glob checked_off_drain: int = 0;
glob draining_releases: int = 0;
glob worker_stage: int = 0;
glob worker_handle: int = 0;
glob worker_result: int = -99;
glob stale_result: int = -99;
glob late_replace: int = -99;
glob late_open: int = -99;

obj Handler {
    has call: Callable[[], int];
}

def dispatch(context: ptr) -> int {
    try {
        return held[Handler](context).call();
    } except Exception {
        return -10;
    }
}

def drop_context(context: ptr) {
    release(context);
    released += 1;
}

# A release that records whether it ran inside retained_drain_releases.
def drop_checked(context: ptr) {
    release(context);
    checked_released += 1;
    if draining_releases == 0 {
        checked_off_drain += 1;
    }
}

def answer -> int {
    return 7;
}

# A worker thread that owns a registration until told to close it.
def owner_worker {
    worker_handle = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    worker_stage = 1;
    while worker_stage < 2 {
        sleep(0.005);
    }
    worker_result = retained_close(worker_handle);
}

# A worker replacing on the closed handle: its context must not release here.
def stale_worker {
    stale_result = retained_replace(
        worker_handle, hold(Handler(call=answer)), dispatch, drop_checked
    );
}

# A worker replacing and opening after shutdown.
def late_worker {
    late_replace = retained_replace(
        worker_handle, hold(Handler(call=answer)), dispatch, drop_checked
    );
    late_open = retained_open(hold(Handler(call=answer)), dispatch, drop_checked);
}

def wait_stage(wanted: int) {
    for attempt in range(1000) {
        if worker_stage >= wanted {
            return;
        }
        sleep(0.005);
    }
    raise RuntimeError("the worker did not reach its stage");
}

def drain_checked -> int {
    draining_releases = 1;
    ran = retained_drain_releases();
    draining_releases = 0;
    return ran;
}

def try_shutdown -> int {
    busy_status = retained_shutdown();
    return 11;
}

with entry {
    # Shutdown from inside a running handler is refused and changes nothing.
    inside = retained_open(hold(Handler(call=try_shutdown)), dispatch, drop_context);
    if retained_click(inside) != 11 or busy_status != -4 {
        raise RuntimeError("shutdown inside a dispatch was not refused as busy");
    }
    if released != 0 or retained_live_registrations() != 1 or retained_live_roots() != 1 {
        raise RuntimeError("a refused shutdown changed state");
    }
    if retained_click(inside) != 11 {
        raise RuntimeError("a refused shutdown rejected later work");
    }
    if retained_close(inside) != 0 or released != 1 {
        raise RuntimeError("close after a refused shutdown failed");
    }

    # Another thread's registration blocks shutdown: -6 and nothing changes.
    mine = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    owner = flow owner_worker();
    wait_stage(1);
    if retained_shutdown() != -6 {
        raise RuntimeError("shutdown with another thread's registration was not refused");
    }
    if retained_live_registrations() != 2 or retained_click(mine) != 7 {
        raise RuntimeError("a refused shutdown changed state");
    }
    worker_stage = 2;
    wait owner;
    if worker_result != 0 or retained_live_registrations() != 1 or retained_close(mine) != 0 {
        raise RuntimeError("the worker's registration was not closed after the refusal");
    }

    # A worker replacing on that now-closed handle: -2, and the context's release
    # is queued, running only in the drain.
    checked_released = 0;
    stale = flow stale_worker();
    wait stale;
    if stale_result != -2
        or checked_released != 0
        or retained_pending_releases() != 1
        or retained_live_roots() != 1
    {
        raise RuntimeError("a worker's replace on a closed handle released inline");
    }
    if drain_checked() != 1
        or checked_released != 1
        or checked_off_drain != 0
        or retained_live_roots() != 0
    {
        raise RuntimeError("the stale-handle release did not run exactly once in the drain");
    }

    # A request submitted to the owner queue for a closed handle, before shutdown:
    # -2, and its context is queued for release, not released inline.
    before = released;
    if retained_late_submit_replace(mine, hold(Handler(call=answer)), dispatch, drop_context) != -2
        or released != before
        or retained_pending_releases() != 1
        or retained_live_roots() != 1
    {
        raise RuntimeError("a submit for a closed handle was not refused and queued");
    }
    if retained_drain_releases() != 1 or released != before + 1 or retained_live_roots() != 0 {
        raise RuntimeError("the closed-handle submit context was not released once by the drain");
    }

    # Live state: a registration, a replaced one, and an ended thread's queued release.
    released = 0;
    live = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    other = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    other = retained_replace(
        other, hold(Handler(call=lambda -> int { return 8; })), dispatch, drop_context
    );
    stray = retained_open_and_exit_thread(hold(Handler(call=answer)), dispatch, drop_context);
    if live <= 0 or other <= 0 or stray <= 0 or released != 1 {
        raise RuntimeError("the live state was not set up");
    }
    if retained_click(live) != 7 or retained_click(other) != 8 {
        raise RuntimeError("live handles did not dispatch");
    }
    if retained_live_registrations() != 2
        or retained_pending_releases() != 1
        or retained_live_roots() != 3
    {
        raise RuntimeError("the live state counters differ");
    }

    # Ordered shutdown: two registrations and one queued release run, once each.
    ran = retained_shutdown();
    if ran != 3 or released != 4 {
        raise RuntimeError("shutdown did not release every hold exactly once");
    }
    if retained_live_roots() != 0
        or retained_live_registrations() != 0
        or retained_pending_releases() != 0
        or retained_callbacks_in_flight() != 0
    {
        raise RuntimeError("shutdown left state behind");
    }

    # Late work is rejected with the named status; late contexts are released.
    before = released;
    if retained_click(live) != -3 or retained_click(other) != -3 {
        raise RuntimeError("a late click was not rejected");
    }
    if retained_replace(other, hold(Handler(call=answer)), dispatch, drop_context) != -3
        or released != before
    {
        raise RuntimeError("a late replace was not rejected or released inline");
    }
    if retained_open(hold(Handler(call=answer)), dispatch, drop_context) != -3
        or released != before
    {
        raise RuntimeError("a late open was not rejected or released inline");
    }
    if retained_pending_releases() != 2 or retained_live_roots() != 2 {
        raise RuntimeError("late contexts were not queued for release");
    }
    if retained_drain_releases() != 2 or released != before + 2 {
        raise RuntimeError("late contexts were not released exactly once by the drain");
    }
    if retained_close(live) != -3 {
        raise RuntimeError("a late close was not rejected");
    }

    # The same from a worker thread: rejected, queued, released only in the drain.
    checked_released = 0;
    late = flow late_worker();
    wait late;
    if late_replace != -3
        or late_open != -3
        or checked_released != 0
        or retained_pending_releases() != 2
        or retained_live_roots() != 2
    {
        raise RuntimeError("a worker's late replace or open released inline");
    }
    if drain_checked() != 2 or checked_released != 2 or checked_off_drain != 0 {
        raise RuntimeError("worker late contexts did not release exactly once in the drain");
    }

    # A request that reached the queue after shutdown's drain is not lost: the
    # next drain (here a repeat shutdown) releases it.
    before = released;
    if retained_late_submit_replace(live, hold(Handler(call=answer)), dispatch, drop_context) != -3
        or released != before
        or retained_pending_releases() != 1
        or retained_live_roots() != 1
    {
        raise RuntimeError("a request that lost the race with shutdown was not queued");
    }
    if retained_shutdown() != 1 or released != before + 1 or retained_live_roots() != 0 {
        raise RuntimeError("the late request's context was not released by the next drain");
    }
    if retained_live_roots() != 0
        or retained_live_registrations() != 0
        or retained_pending_releases() != 0
    {
        raise RuntimeError("late work was queued or retained");
    }

    # Idempotent: a second shutdown runs nothing.
    after = released;
    if retained_shutdown() != 0 or released != after or retained_live_roots() != 0 {
        raise RuntimeError("a second shutdown was not a no-op");
    }
    print(
        "shutdown_passed refused_busy=1 released=3 late_click=-3 late_replace=-3 late_open=-3 "
        "late_close=-3 repeat=0 owned_elsewhere=-6 worker_stale_deferred=1 worker_late_deferred=1 "
        "late_submit_drained=1 closed_submit_queued=1 roots=0 registrations=0 pending=0 "
        "in_flight=0",
    );
}
