"""A second panic while one is already propagating.

Two cases, both observed on neojac 0.6.1 (not assumed):

1. A Rust panic unwinds out of a click while its registration is checked out;
   dropping the registration runs the Jac `release` callback, and that raises
   (a Jac exception during unwinding).
2. A handler closes its own handle and then raises; when the dispatch returns,
   the retired registration's `release` would run and raise too (two Jac
   exceptions in one Rust call). Observed: only the handler's exception
   surfaces, and the release body does not run.

Neither aborts: neojac contains a callback exception at the boundary (it
returns 0 to Rust) and raises it again in the Jac caller, so Rust never sees a
second panic while unwinding (case 1: the release body runs and its exception
surfaces). The Rust-side panic is contained by the extern
function's `catch_unwind`. The marker records which exception reaches Jac, so a
change in that behaviour in a later compiler fails the gate.
"""

import from desktop {
    retained_open,
    retained_click,
    retained_close,
    retained_click_panicking,
    retained_live_roots,
    retained_live_registrations,
    retained_callbacks_in_flight,
}

glob released: int = 0;
glob mine: int = 0;

obj Handler {
    has call: Callable[[], int];
}

def dispatch(context: ptr) -> int {
    return held[Handler](context).call();
}

def release_raising(context: ptr) {
    release(context);
    released += 1;
    raise RuntimeError("release raised");
}

def answer -> int {
    return 7;
}

def close_then_raise -> int {
    retained_close(mine);
    raise RuntimeError("handler raised");
}

def settled -> int {
    return retained_live_roots() + retained_live_registrations() + retained_callbacks_in_flight();
}

with entry {
    # 1. A Jac exception from `release` while a Rust panic unwinds.
    id = retained_open(hold(Handler(call=answer)), dispatch, release_raising);
    first = "none";
    first_result = -99;
    try {
        first_result = retained_click_panicking(id);
        retained_live_roots();
    } except Exception as e {
        first = str(e);
    }
    if first != "release raised" or released != 1 or settled() != 0 or retained_click(id) != -2 {
        raise RuntimeError(
            "panic + raising release: unexpected outcome " + first + " released=" + str(released)
        );
    }

    # 2. A raising handler that closed itself, then a raising release.
    released = 0;
    mine = retained_open(hold(Handler(call=close_then_raise)), dispatch, release_raising);
    second = "none";
    try {
        retained_click(mine);
        retained_live_roots();
    } except Exception as e {
        second = str(e);
    }
    # Observed: the handler's exception is the one that surfaces, and the release
    # body does not run (released stays 0) while it is pending; the registration
    # is nevertheless closed and Rust's counters are zero.
    if second != "handler raised" or released != 0 or settled() != 0 or retained_click(mine) != -2 {
        raise RuntimeError("two Jac exceptions: surfaced=" + second + " released=" + str(released));
    }
    print(
        "second_panic_observed no_abort=1 panic_release_raised='"
            + first
            + "' panic_call_result="
            + str(first_result)
            + " two_exceptions_surfaced='"
            + second
            + "' second_release_body_ran=0 roots=0 registrations=0 in_flight=0",
    );
}
