"""`pump_until` returns -1 when its bounded timeout passes first.

No worker runs, so the counter never reaches the target; the wait must give up
after about the timeout (not hang) and report -1. A reachable target afterwards
shows the same function still returns a frame count.
"""

import from desktop { pump_until, tick, ticks }
import from time { time }

def main {
    start = ticks();
    t0 = time();
    frames = wait flow pump_until(start + 1000000, u64(300));
    elapsed = time() - t0;
    if frames != -1 {
        raise RuntimeError("pump_until did not return -1 on timeout: " + str(frames));
    }
    if elapsed < 0.25 or elapsed > 5.0 {
        raise RuntimeError("timeout took " + str(elapsed) + " seconds");
    }
    if ticks() != start {
        raise RuntimeError("counter advanced with no worker");
    }
    tick();
    reached = wait flow pump_until(ticks(), u64(300));
    if reached < 1 {
        raise RuntimeError("reachable target did not return a frame count: " + str(reached));
    }
    print("pump_timeout_passed result=-1 bounded=1 reachable_frames>0");
}

with entry {
    main();
}
