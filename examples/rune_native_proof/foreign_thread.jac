"""Foreign-thread requests are marshalled to the UI thread.

A handle belongs to the thread that registered it. Another thread's click,
close or replace is queued, and this (owning) thread answers it when it calls
`retained_drain_requests`; the handler never runs on the caller. The caller's
wait is bounded: if the owner does not take the request in time, it is
withdrawn (-5), nothing ran, and a replacement context is queued for release.
A handle nobody owns answers -2 at once, and shutdown answers queued and later
requests -3. The foreign callers here are native test threads
(`retained_foreign_*_start`); they never enter Jac.
"""

import from desktop {
    retained_open,
    retained_click,
    retained_close,
    retained_shutdown,
    retained_drain_releases,
    retained_drain_requests,
    retained_foreign_click_start,
    retained_foreign_close_start,
    retained_foreign_replace_start,
    retained_foreign_join,
    retained_foreign_run,
    retained_foreign_timeouts,
    retained_pending_requests,
    retained_pending_releases,
    retained_open_and_exit_thread,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
}
import from time { sleep }

glob released: int = 0;
glob calls: int = 0;
glob draining: int = 0;
glob seen: int = 0;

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

# Runs only when the owning thread drains: it counts, and refuses to run
# anywhere else.
def answer -> int {
    if draining == 0 {
        raise RuntimeError("a handler ran outside the owner's drain");
    }
    calls += 1;
    return 7;
}

def other -> int {
    if draining == 0 {
        raise RuntimeError("a replacement handler ran outside the owner's drain");
    }
    calls += 1;
    return 8;
}

# A dispatcher with no try: an exception in the handler is not caught here.
def dispatch_raw(context: ptr) -> int {
    return held[Handler](context).call();
}

def explode -> int {
    raise RuntimeError("boom");
}

def drain -> int {
    draining = 1;
    ran = retained_drain_requests();
    draining = 0;
    return ran;
}

# Waits (bounded) until `count` requests are queued, so the owner drains them.
def await_queued(count: int) {
    for attempt in range(500) {
        if retained_pending_requests() >= count {
            return;
        }
        sleep(0.01);
    }
    raise RuntimeError("the foreign request was never queued");
}

with entry {
    # Click from another thread: queued, not run until the owner drains.
    id = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    ticket = retained_foreign_click_start(id, 5000);
    await_queued(1);
    if calls != 0 or retained_foreign_run() != 0 {
        raise RuntimeError("the handler ran before the owner drained");
    }
    if drain() != 1 or retained_foreign_join(ticket) != 7 or calls != 1 {
        raise RuntimeError("the owner did not answer the foreign click");
    }
    if retained_pending_requests() != 0 or retained_drain_requests() != 0 {
        raise RuntimeError("a request ran twice or stayed queued");
    }

    # Replace from another thread: the owner swaps and releases the old context;
    # the old handle is stale, the new one reaches the new handler.
    ticket = retained_foreign_replace_start(
        id, hold(Handler(call=other)), dispatch, drop_context, 5000
    );
    await_queued(1);
    if released != 0 {
        raise RuntimeError("the swap happened before the owner drained");
    }
    if drain() != 1 {
        raise RuntimeError("the owner did not run the foreign replace");
    }
    fresh = retained_foreign_join(ticket);
    if fresh <= 0 or fresh == id or released != 1 {
        raise RuntimeError(
            "the foreign replace did not return a new handle and release the old context"
        );
    }
    if retained_click(id) != -2 {
        raise RuntimeError("the old handle reached the replacement");
    }
    draining = 1;
    reached = retained_click(fresh);
    draining = 0;
    if reached != 8 or calls != 2 {
        raise RuntimeError("the new handle did not reach the replacement handler");
    }

    # Close from another thread: the owner closes and releases the context.
    ticket = retained_foreign_close_start(fresh, 5000);
    await_queued(1);
    if released != 1 {
        raise RuntimeError("the close happened before the owner drained");
    }
    if drain() != 1 or retained_foreign_join(ticket) != 0 or released != 2 {
        raise RuntimeError("the foreign close did not release the context");
    }
    if retained_click(fresh) != -2 {
        raise RuntimeError("a handle survived a foreign close");
    }
    print("foreign_thread_marshalled_passed click=1 replace=1 close=1 on_owner_only=1");

    # Nobody drains: the wait is bounded, the request is withdrawn, nothing ran.
    id = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    before_calls = calls;
    timeouts = retained_foreign_timeouts();
    if retained_foreign_join(retained_foreign_click_start(id, 50)) != -5 {
        raise RuntimeError("a foreign click with no drain did not time out");
    }
    if retained_foreign_join(retained_foreign_close_start(id, 50)) != -5 {
        raise RuntimeError("a foreign close with no drain did not time out");
    }
    released = 0;
    if retained_foreign_join(
        retained_foreign_replace_start(id, hold(Handler(call=other)), dispatch, drop_context, 50)
    )
        != -5
    {
        raise RuntimeError("a foreign replace with no drain did not time out");
    }
    if retained_foreign_timeouts() != timeouts + 3 or retained_pending_requests() != 0 {
        raise RuntimeError("timed-out requests were not withdrawn");
    }
    if drain() != 0 or calls != before_calls {
        raise RuntimeError("a withdrawn request ran later");
    }
    # The unapplied replacement context is queued, not released on the foreign thread.
    if released != 0 or retained_pending_releases() != 1 {
        raise RuntimeError("the unapplied replacement was not queued for release");
    }
    if retained_drain_releases() != 1 or released != 1 {
        raise RuntimeError("the queued replacement context was not released once");
    }
    # The registration is untouched: it still answers its owner and closes.
    draining = 1;
    still = retained_click(id);
    draining = 0;
    if still != 7 or retained_close(id) != 0 {
        raise RuntimeError("a timed-out request disturbed the registration");
    }
    print(
        "foreign_thread_timeout_passed click=-5 close=-5 replace=-5 withdrawn=3 "
        "replacement_queued=1 registration_intact=1",
    );

    # A handler exception nothing caught does not abort the process: neojac
    # returns 0 to Rust and raises it again in the Jac caller, by the next call
    # after the one that entered Rust (the click, or the owner's drain; the
    # trailing call keeps it inside the try). The registration stays consistent.
    id = retained_open(hold(Handler(call=explode)), dispatch_raw, drop_context);
    click_raised = 0;
    try {
        seen += retained_click(id);
        seen += retained_pending_requests();
    } except Exception {
        click_raised = 1;
    }
    ticket = retained_foreign_click_start(id, 5000);
    await_queued(1);
    drain_raised = 0;
    try {
        seen += retained_drain_requests();
        seen += retained_pending_requests();
    } except Exception {
        drain_raised = 1;
    }
    if click_raised != 1 or drain_raised != 1 or retained_foreign_join(ticket) != 0 {
        raise RuntimeError("a handler exception was not contained at the callback boundary");
    }
    released = 0;
    if retained_close(id) != 0 or released != 1 or retained_live_registrations() != 0 {
        raise RuntimeError("the registration was not consistent after a handler exception");
    }
    print(
        "foreign_thread_exception_passed click_raised=1 drain_raised=1 foreign_result=0 close=0 "
        "registrations=0",
    );

    # A handle whose thread has ended has no owner: -2 at once from any thread.
    stray = retained_open_and_exit_thread(hold(Handler(call=answer)), dispatch, drop_context);
    if retained_foreign_join(retained_foreign_click_start(stray, 5000)) != -2
        or retained_foreign_join(retained_foreign_close_start(stray, 5000)) != -2
    {
        raise RuntimeError("an unowned handle was not rejected at once");
    }
    if retained_pending_requests() != 0 or retained_drain_releases() != 1 {
        raise RuntimeError("an unowned handle queued work or leaked its context");
    }

    # Requests queued when shutdown runs are answered -3 and their contexts
    # released; later foreign requests are rejected, never queued.
    live = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    released = 0;
    waiting_click = retained_foreign_click_start(live, 5000);
    waiting_replace = retained_foreign_replace_start(
        live, hold(Handler(call=other)), dispatch, drop_context, 5000
    );
    await_queued(2);
    if retained_shutdown() != 2 or released != 2 {
        raise RuntimeError("shutdown did not release the registration and the queued replacement");
    }
    if retained_foreign_join(waiting_click) != -3 or retained_foreign_join(waiting_replace) != -3 {
        raise RuntimeError("queued foreign requests were not answered -3 at shutdown");
    }
    if retained_foreign_join(retained_foreign_click_start(live, 5000)) != -3
        or retained_foreign_join(retained_foreign_close_start(live, 5000)) != -3
        or retained_pending_requests() != 0
    {
        raise RuntimeError("a foreign request after shutdown was not rejected");
    }
    if retained_live_roots() != 0
        or retained_live_registrations() != 0
        or retained_pending_releases() != 0
        or retained_callbacks_in_flight() != 0
    {
        raise RuntimeError("foreign-thread lifecycle counters did not return to zero");
    }
    print(
        "foreign_thread_shutdown_passed unowned=-2 queued=-3 late=-3 roots=0 registrations=0 "
        "pending=0 in_flight=0",
    );
}
