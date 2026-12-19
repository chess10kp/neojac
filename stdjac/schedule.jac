"""The schedule plugin supplies loop timers for functions marked with @schedule."""

import os;
import from jaclang.comptime { apply, args_type, note, noted, params, restore }
import from schedule.contract { Scheduled, Scheduler }

comptime def schedule(f: Callable, interval: float);
def run_scheduled(f: Callable[[], any]);
def:pub scheduled -> list[Scheduled];
def:pub schedule_timers(work: list[Scheduled]) -> list[Scheduled];
