"""A Jac worker progresses while a Rust call holds Rune.

`wait flow` is the explicit release: the foreign call runs on this thread
without the program's lock, so the worker's `flow` task runs meanwhile. The
same rule takes the lock again when Rune calls a Jac function back.
"""

import from desktop { pump }
import from time { sleep }

glob ticks: int = 0;

def ticker {
    for i in range(100) {
        ticks += 1;
        sleep(0.02);
    }
}

with entry {
    worker = flow ticker();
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
    before = ticks;
    frames = wait flow pump(u64(1000));
    during = ticks - before;
    wait worker;
    if during <= 0 {
        raise RuntimeError("worker did not progress during the Rune wait");
    }
    print("foreign_wait_passed frames=" + str(frames) + " ticks_during=" + str(during));
}
