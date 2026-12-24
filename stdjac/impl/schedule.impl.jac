impl schedule(f: Callable, interval: float) {
    comptime assert len(params(f)) == 0, "a scheduled function takes no parameters";
    comptime assert interval
        > 0.0, "@schedule's interval is a number of seconds, more than none";
    note(f, "schedule", interval);
}

impl run_scheduled(f: Callable[[], any]) {
    kept_call(
        "",
        lambda -> any {
            settle(f());
            return None;
        },
    );
}

impl scheduled -> list[Scheduled] {
    out: list[Scheduled] = [];
    off = os.environ.get("JAC_TICKS_OFF", "").split(",");
    comptime for n in noted("schedule") {
        if "all" not in off
            and n.module + "." + n.name not in off
            and n.name not in off
        {
            out.append(
                Scheduled(
                    name=n.module + "." + n.name,
                    every=n.value,
                    run=lambda {
                        run_scheduled(
                            lambda -> any {
                                a = restore(args_type(n.decl));
                                return apply(n.decl, a);
                            },
                        )
                    },
                ),
            );
        }
    }
    return out;
}

impl schedule_timers(work: list[Scheduled]) -> list[Scheduled] {
    if len(work) == 0 {
        return [];
    }
    s: dyn Scheduler = bound("schedule");
    s.open(host());
    return s.timers(work);
}
