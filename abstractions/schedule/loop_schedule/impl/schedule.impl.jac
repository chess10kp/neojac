impl LoopSchedule.open(host: dyn Host) {}

impl LoopSchedule.timers(work: list[Scheduled]) -> list[Scheduled] {
    if self.tick <= 0.0 {
        raise ValueError("schedule.tick must be positive");
    }
    due = [time.monotonic() for _ in work];
    def run_due {
        now = time.monotonic();
        for (i, job) in enumerate(work) {
            if due[i] <= now {
                due[i] = now + job.every;
                try {
                    job.run();
                } except Exception as e {
                    print(job.name + " failed: " + str(e));
                }
            }
        }
    }
    return [Scheduled(name="schedule", every=self.tick, run=run_due)];
}
