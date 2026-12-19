"""The listening loop checks all scheduled functions on one recurring timer."""

import time;
import from common.contract { Host }
import from schedule.contract { Scheduled, Scheduler }

obj LoopSchedule(Scheduler) {
    has tick: float = 0.25;
    def open(host: dyn Host);
    def timers(work: list[Scheduled]) -> list[Scheduled];
}
