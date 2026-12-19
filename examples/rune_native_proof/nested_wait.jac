"""Nested foreign waits and failure paths keep the wait depth balanced.

A worker progresses while Rune is in a foreign wait (`wait flow`) and is blocked
when the call is plain (the negative control, before and after the nested
waits). A retained callback Rune dispatches from inside that wait runs in Jac
again and waits a second time; that callback's callback waits a third time. The
worker must progress before the first callback runs and during every wait. A
callback that raises inside a wait is contained, and a panic while a handle is
checked out closes it with balanced counters. Every wait entered is left.
"""

import from desktop {
    retained_open,
    retained_replace,
    retained_close,
    retained_drain_releases,
    retained_pending_releases,
    retained_click_panicking,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
    retained_token_clones,
    retained_token_final_drops,
    pump,
    pump_until,
    pump_click,
    wait_depth,
    wait_max_depth,
    wait_enters,
    wait_leaves,
    tick,
    ticks,
}
import from time { sleep }

glob released: int = 0;
glob id_b: int = 0;
glob outer_before: int = 0;
glob pre_callback: int = 0;
glob middle_progress: int = 0;
glob inner_progress: int = 0;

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

def ticker {
    for i in range(100) {
        tick();
        sleep(0.02);
    }
}

def await_worker_ready {
    ready_before = ticks();
    ready = 0;
    for attempt in range(50) {
        if ticks() > ready_before {
            ready = 1;
        }
        if ready == 0 {
            sleep(0.01);
        }
    }
    if ready == 0 {
        raise RuntimeError("worker did not reach the pre-wait readiness barrier");
    }
}

def plain_pump_blocks_worker(label: str) -> int {
    # A plain call keeps the program lock: the worker must not run meanwhile.
    before = ticks();
    pump(u64(300));
    blocked = ticks() - before;
    if blocked > 2 {
        raise RuntimeError("worker ran during a plain call (" + label + "): " + str(blocked));
    }
    return blocked;
}

# Depth three: the innermost callback.
def deepest -> int {
    if wait_depth() != 2 {
        raise RuntimeError("innermost callback did not see depth two");
    }
    before = ticks();
    wait flow pump(u64(150));
    inner_progress = ticks() - before;
    if wait_depth() != 2 or inner_progress <= 0 {
        raise RuntimeError("worker did not progress during the third wait");
    }
    return 300;
}

# Depth two: runs inside the outer wait, with the lock retaken for this callback.
def wait_again -> int {
    pre_callback = ticks() - outer_before;
    if pre_callback <= 0 {
        raise RuntimeError("worker did not progress in the outer wait before the callback ran");
    }
    if wait_depth() != 1 {
        raise RuntimeError("callback inside a wait did not see depth one");
    }
    before = ticks();
    result = wait flow pump_click(id_b, u64(400));
    middle_progress = ticks() - before;
    if result != 300 or wait_depth() != 1 or middle_progress <= inner_progress {
        raise RuntimeError("nested wait result or depth wrong: " + str(result));
    }
    return 200;
}

def explode -> int {
    raise RuntimeError("boom inside a wait");
}

with entry {
    enters_before = wait_enters();
    leaves_before = wait_leaves();
    clones_before = retained_token_clones();
    drops_before = retained_token_final_drops();

    # Negative control: no wait flow, no worker progress.
    worker = flow ticker();
    await_worker_ready();
    blocked_before = plain_pump_blocks_worker("before");
    wait worker;

    id_a = retained_open(hold(Handler(call=wait_again)), dispatch, drop_context);
    id_b = retained_open(hold(Handler(call=deepest)), dispatch, drop_context);
    worker = flow ticker();
    await_worker_ready();
    outer_before = ticks();
    result = wait flow pump_click(id_a, u64(900));
    outer_progress = ticks() - outer_before;
    if result != 200 {
        raise RuntimeError("nested wait callback returned " + str(result));
    }
    if outer_progress <= middle_progress {
        raise RuntimeError("outer wait did not progress beyond the nested wait");
    }
    if wait_depth() != 0 or wait_max_depth() != 3 {
        raise RuntimeError("wait depth did not reach three and return to zero");
    }
    if wait_enters() - enters_before != 4 or wait_leaves() - leaves_before != 4 {
        raise RuntimeError("wait enters and leaves are unbalanced");
    }
    # The lock is held again after the nested waits unwound: blocked once more.
    blocked_after = plain_pump_blocks_worker("after");
    wait worker;
    if retained_callbacks_in_flight() != 0 or released != 0 {
        raise RuntimeError("callback state wrong after the nested waits");
    }
    if retained_close(id_a) != 0 or retained_close(id_b) != 0 or released != 2 {
        raise RuntimeError("close after the nested waits did not release once each");
    }
    print(
        "nested_wait_passed depth=3 enters=3 leaves=3 pre_callback_ticks>0 inner_ticks>0 "
        "blocked_before="
            + str(blocked_before)
            + " blocked_after="
            + str(blocked_after),
    );

    # A callback that raises inside a wait is contained; the wait returns and
    # leaves, and a later wait still lets a worker run (the lock was restored).
    id = retained_open(hold(Handler(call=explode)), dispatch, drop_context);
    worker = flow ticker();
    await_worker_ready();
    result = wait flow pump_click(id, u64(100));
    if result != -10 {
        raise RuntimeError("exception inside a wait was not contained");
    }
    before = ticks();
    frames = wait flow pump_until(before + 3, u64(5000));
    after_error_progress = ticks() - before;
    wait worker;
    if frames < 0 or after_error_progress <= 0 {
        raise RuntimeError("worker did not progress after an exception inside a wait");
    }
    if retained_close(id) != 0 or retained_close(id) != -2 {
        raise RuntimeError("close after an exception inside a wait was wrong");
    }
    # A wait on a closed handle fails visibly and still leaves.
    if wait flow pump_click(id, u64(10)) != -2 {
        raise RuntimeError("wait callback on a closed handle was accepted");
    }
    # Replacing on a closed handle is rejected and still releases the context it was given.
    released_before = released;
    if retained_replace(id, hold(Handler(call=explode)), dispatch, drop_context) != -2 {
        raise RuntimeError("replace on a closed handle was accepted");
    }
    # The release is queued (this call could be a worker without the lock) and
    # runs in the drain, here.
    if released != released_before or retained_pending_releases() != 1 {
        raise RuntimeError("replace on a closed handle ran its release inline");
    }
    if retained_drain_releases() != 1 or released != released_before + 1 {
        raise RuntimeError("replace on a closed handle leaked its context");
    }
    # A panic while the registration is checked out closes the handle and balances the counters.
    id = retained_open(hold(Handler(call=explode)), dispatch, drop_context);
    if retained_live_registrations() != 1 {
        raise RuntimeError("registration counter wrong before the injected panic");
    }
    if retained_click_panicking(id) != -1 {
        raise RuntimeError("injected panic was not contained");
    }
    if retained_live_registrations() != 0 or retained_live_roots() != 0 {
        raise RuntimeError("panic left the registration or its root counted");
    }
    if retained_close(id) != -2 or retained_click_panicking(id) != -2 {
        raise RuntimeError("handle survived a panic");
    }
    if wait_depth() != 0 or wait_enters() - enters_before != wait_leaves() - leaves_before {
        raise RuntimeError("wait depth unbalanced after the error paths");
    }
    if retained_live_roots() != 0
        or retained_live_registrations() != 0
        or retained_callbacks_in_flight() != 0
    {
        raise RuntimeError("lifecycle counters did not return to zero");
    }
    # Contexts: two nested callbacks, the exception one, the rejected replace, the panicked one.
    if released != 5 {
        raise RuntimeError("contexts were not released exactly once each: " + str(released));
    }
    if retained_token_clones() - clones_before != 3
        or retained_token_final_drops() - drops_before != 5
    {
        raise RuntimeError("token clones/final drops are not 3/5");
    }
    print(
        "nested_wait_errors_passed contained=1 later_wait_progress=1 closed_handle=-2 "
        "replace_closed_released=1 panic_closed=1 depth=0 roots=0 clones=3 final_drops=5",
    );
}
