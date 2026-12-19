"""The schedule plugin supplies recurring timers for the listening loop."""

import from common.contract { Host }

obj Scheduled {
    has name: str,
        every: float,
        run: Callable[[], None];
}

obj Scheduler {
    def open(host: dyn Host) abst;
    def timers(work: list[Scheduled]) -> list[Scheduled] abst;
}
