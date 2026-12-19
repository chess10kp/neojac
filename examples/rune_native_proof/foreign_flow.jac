"""A Jac `flow` worker is the foreign caller of click, replace and close.

The handle belongs to the main (owning) thread. The worker calls the native
functions with `wait flow`, which releases the program's lock for the wait, so
the owner can take the queued request, enter Jac and run the handler on the
owner. The worker's result is the marshalled answer. The owner drains from a
polling loop (`retained_drain_requests`) and never runs the handler for the
worker itself.
"""

import from desktop {
    retained_open,
    retained_click,
    retained_close,
    retained_drain_requests,
    retained_replace,
    retained_pending_requests,
    retained_foreign_run,
    retained_foreign_submitted,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
}
import from time { sleep }

glob released: int = 0;
glob calls: int = 0;
glob draining: int = 0;
glob stage: int = 0;
glob target: int = 0;
glob replacement: int = 0;
glob fresh: int = 0;
glob click_result: int = -99;
glob replace_result: int = -99;
glob close_result: int = -99;
glob stale_result: int = -99;
glob worker_done: int = 0;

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

# The foreign caller: a Jac worker thread, never the owner.
def caller {
    click_result = wait flow retained_click(target);
    stage = 1;
    while stage < 2 {
        sleep(0.005);
    }
    replace_result = wait flow retained_replace(
        target, hold(Handler(call=other)), dispatch, drop_context
    );
    stage = 3;
    while stage < 4 {
        sleep(0.005);
    }
    close_result = wait flow retained_close(replace_result);
    stale_result = wait flow retained_click(target);
    worker_done = 1;
}

def drain -> int {
    draining = 1;
    ran = retained_drain_requests();
    draining = 0;
    return ran;
}

# The owner answers the worker's queued request, polling with the lock free.
def serve_until(wanted: int) {
    for attempt in range(1000) {
        if stage >= wanted {
            return;
        }
        drain();
        sleep(0.005);
    }
    raise RuntimeError("the worker's request was not answered in time");
}

with entry {
    target = retained_open(hold(Handler(call=answer)), dispatch, drop_context);
    worker = flow caller();
    # The click: queued by the worker, run by this thread when it drains.
    serve_until(1);
    if click_result != 7 or calls != 1 {
        raise RuntimeError("the worker's click was not answered by the owner's handler");
    }
    # The replace: the owner swaps and releases the old context.
    stage = 2;
    serve_until(3);
    if replace_result <= 0 or replace_result == target or released != 1 {
        raise RuntimeError(
            "the worker's replace did not return a new handle and release the old context"
        );
    }
    draining = 1;
    reached = retained_click(replace_result);
    draining = 0;
    if reached != 8 or calls != 2 {
        raise RuntimeError("the replacement handle did not reach the new handler");
    }
    # The close: the owner closes and releases the replacement context.
    stage = 4;
    for attempt in range(1000) {
        if worker_done == 1 {
            break;
        }
        drain();
        sleep(0.005);
    }
    wait worker;
    if close_result != 0 or released != 2 or stale_result != -2 {
        raise RuntimeError("the worker's close or the stale click gave the wrong answer");
    }
    if retained_pending_requests() != 0
        or retained_live_roots() != 0
        or retained_live_registrations() != 0
        or retained_callbacks_in_flight() != 0
    {
        raise RuntimeError("the worker's requests left state behind");
    }
    print(
        "foreign_flow_passed click=7 replace=new close=0 stale=-2 on_owner_only=1 submitted="
            + str(retained_foreign_submitted())
            + " run="
            + str(retained_foreign_run())
            + " released="
            + str(released),
    );
}
