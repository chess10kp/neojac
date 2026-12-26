impl Cell.read -> T {
    return self.access.fetch();
}

impl Cell.write(value: T) {
    self.access.store_value(value);
}

impl native_root -> NativeRoot {
    s = Schedule();
    return NativeRoot(
        schedule=s,
        observation=Observation(notify=lambda { observed_change(s); }),
        live={},
        staged={},
        ordinals={},
    );
}

impl on_wake(ui: NativeRoot, wake: Callable[[], None]) {
    ui.schedule.wake = wake;
}

impl invalidate_root(ui: NativeRoot) {
    observed_change(ui.schedule);
}

impl request_view(s: Schedule) {
    if s.closed or s.signalled {
        return;
    }
    s.dirty = True;
    s.signalled = True;
    wake = s.wake;
    if wake is not None {
        wake();
    }
}

impl observed_change(s: Schedule) {
    s.effect_wrote = s.effect_wrote or s.running_effects;
    request_view(s);
}

impl ensure_ui(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

impl begin_view(ui: NativeRoot) -> int {
    s = ui.schedule;
    ensure_ui(not s.closed and not s.busy and ui.pending == 0, "root unavailable");
    feedback = s.feedback + 1 if s.effect_wrote else 0;
    ensure_ui(feedback < 50, "effect update limit");
    s.feedback = feedback;
    s.effect_wrote = False;
    s.rendering = True;
    s.busy = True;
    s.dirty = False;
    s.signalled = False;
    ui.serial += 1;
    ui.pending = ui.serial;
    ui.observation.begin();
    return ui.pending;
}

impl segment(value: str) -> str {
    return str(len(value)) + ":" + value;
}

impl component(ui: NativeRoot, kind: str, key: str = "", parent: str = "") -> Frame {
    ensure_ui(ui.schedule.rendering, "outside view");
    ensure_ui(parent == "" or parent in ui.staged, "unknown parent");
    name = parent + "T" + segment(kind);
    if key == "" {
        order = ui.ordinals.get(name, 0);
        ui.ordinals[name] = order + 1;
        name += "S" + str(order) + ":";
    } else {
        name += "K" + segment(key);
    }
    ensure_ui(name not in ui.staged, "duplicate sibling");
    owner = ui.live[name].owner if name in ui.live else Lifetime(schedule=ui.schedule);
    frame = Frame(
        identity=name, token=ui.pending, owner=owner, cells={}, effects={}, slots=set()
    );
    ui.staged[name] = frame;
    return frame;
}

impl check_frame(ui: NativeRoot, frame: Frame) {
    ensure_ui(
        ui.schedule.rendering
            and frame.token == ui.pending
            and frame.owner.schedule is ui.schedule,
        "inactive frame",
    );
}

impl claim_slot(ui: NativeRoot, frame: Frame, name: str) {
    check_frame(ui, frame);
    ensure_ui(name not in frame.slots, "duplicate hook");
    frame.slots.add(name);
}

impl kept_cell(ui: NativeRoot, frame: Frame, name: str) -> any {
    claim_slot(ui, frame, name);
    if frame.identity not in ui.live {
        return None;
    }
    old = ui.live[frame.identity];
    ensure_ui(name not in old.effects, "changed hook");
    return old.cells.get(name);
}

impl new_cell[T](frame: Frame, name: str, value: T, reactive: bool) -> Cell[T] {
    cell = Cell[T](access=make_access(frame.owner, value, reactive), reactive=reactive);
    frame.cells[name] = cell;
    return cell;
}

impl hook_cell[T](
    ui: NativeRoot, frame: Frame, name: str, initial: T, reactive: bool
) -> Cell[T] {
    kept = kept_cell(ui, frame, name);
    if kept is None {
        return new_cell(frame, name, initial, reactive);
    }
    ensure_ui(
        kept.reactive == reactive and type(kept.read()) == type(initial),
        "changed cell type",
    );
    prior: Cell[T] = kept;
    frame.cells[name] = prior;
    return prior;
}

impl Hooks.state[T](name: str, initial: T) -> Cell[T] {
    ensure_ui(
        isinstance(initial, (int, float, str, bool)), "state requires immutable scalar"
    );
    return hook_cell(self.ui, self.frame, name, initial, True);
}

impl Hooks.lazy[T](name: str, make: Callable[[], T]) -> Cell[T] {
    kept = kept_cell(self.ui, self.frame, name);
    if kept is None {
        return new_cell(self.frame, name, make(), False);
    }
    prior: Cell[T] = kept;
    ensure_ui(not prior.reactive, "changed cell type");
    self.frame.cells[name] = prior;
    return prior;
}

impl Hooks.effect(
    name: str, deps: list[any], enter: Callable[[], Callable[[], None] | None]
) {
    place_effect(self.ui, self.frame, name, deps, enter, False);
}

impl Hooks.layout_effect(
    name: str, deps: list[any], enter: Callable[[], Callable[[], None] | None]
) {
    place_effect(self.ui, self.frame, name, deps, enter, True);
}

impl place_effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[any],
    enter: Callable[[], Callable[[], None] | None],
    layout: bool,
) {
    claim_slot(ui, frame, name);
    if frame.identity in ui.live {
        old = ui.live[frame.identity];
        ensure_ui(name not in old.cells, "changed hook");
        prior = old.effects.get(name);
        if prior is not None {
            ensure_ui(prior.layout == layout, "changed hook");
            if prior.active and prior.deps == deps {
                frame.effects[name] = prior;
                return;
            }
        }
    }
    frame.effects[name] = Effect(deps=[d for d in deps], enter=enter, layout=layout);
}

impl submit_view(ui: NativeRoot, token: int) {
    ensure_ui(ui.schedule.rendering and token == ui.pending, "invalid submission");
    for name in ui.staged {
        frame = ui.staged[name];
        ensure_ui(
            len(frame.slots) == len(frame.cells) + len(frame.effects), "incomplete hook"
        );
    }
    ui.observation.end();
    ui.schedule.rendering = False;
    ui.schedule.busy = False;
}

impl abort_view(ui: NativeRoot, token: int) {
    ensure_ui(not ui.schedule.busy or ui.schedule.rendering, "root busy");
    ensure_ui(token > 0 and token == ui.pending, "invalid discard");
    ui.schedule.signalled = False;
    ui.observation.abort();
    ui.staged = {};
    ui.ordinals = {};
    ui.pending = 0;
    ui.schedule.rendering = False;
    ui.schedule.busy = False;
    ui.schedule.dirty = True;
}

impl start_effect(item: Effect, errors: list[Exception]) {
    try {
        item.cleanup = item.enter();
        item.active = True;
    } except Exception as error {
        errors.append(error);
    }
}

impl install_frames(ui: NativeRoot, token: int) {
    previous = ui.live;
    ui.live = ui.staged;
    ui.staged = {};
    ui.ordinals = {};
    ui.pending = 0;
    ui.installed = token;
    for name in previous {
        if name not in ui.live {
            previous[name].owner.mounted = False;
            previous[name].owner.retired = True;
        }
    }
    for name in ui.live {
        ui.live[name].owner.mounted = True;
    }
    errors: list[Exception] = [];
    for name in previous {
        old = previous[name];
        for slot in old.effects {
            item = old.effects[slot];
            if item.active
                and (name not in ui.live or ui.live[name].effects.get(slot) is not item)
            {
                item.active = False;
                cleanup = item.cleanup;
                if cleanup is not None {
                    try {
                        cleanup();
                    } except Exception as error {
                        errors.append(error);
                    }
                }
            }
        }
    }
    ui.waiting = [];
    for name in ui.live {
        frame = ui.live[name];
        for slot in frame.effects {
            item = frame.effects[slot];
            if item.active {
                continue;
            }
            if item.layout {
                ui.waiting.append(
                    Waiting(frame=name, slot=slot, item=item, token=token)
                );
                continue;
            }
            start_effect(item, errors);
        }
    }
    if len(errors) > 0 {
        raise errors[0];
    }
}

impl commit_view(ui: NativeRoot, token: int) {
    s = ui.schedule;
    ensure_ui(not s.busy and token > 0 and token == ui.pending, "invalid commit");
    s.busy = True;
    try {
        ui.observation.commit();
        s.running_effects = True;
        batch(lambda { install_frames(ui, token); });
    } finally {
        s.busy = False;
        s.running_effects = False;
    }
}

impl mark_shown(ui: NativeRoot, token: int) {
    s = ui.schedule;
    ensure_ui(token > 0 and token <= ui.installed, "unknown revision");
    if s.closed or token <= ui.shown {
        return;
    }
    ensure_ui(not s.busy, "root busy");
    ui.shown = token;
    s.busy = True;
    s.running_effects = True;
    errors: list[Exception] = [];
    try {
        batch(lambda { start_waiting(ui, token, errors); });
    } finally {
        s.busy = False;
        s.running_effects = False;
    }
    if len(errors) > 0 {
        raise errors[0];
    }
}

impl start_waiting(ui: NativeRoot, token: int, errors: list[Exception]) {
    keep: list[Waiting] = [];
    for w in ui.waiting {
        if w.token > token {
            keep.append(w);
            continue;
        }
        if w.frame not in ui.live {
            continue;
        }
        frame = ui.live[w.frame];
        if w.slot not in frame.effects {
            continue;
        }
        item = frame.effects[w.slot];
        if item is not w.item or item.active {
            continue;
        }
        start_effect(item, errors);
    }
    ui.waiting = keep;
}

impl dispatch(ui: NativeRoot, token: int, handler: Callable[[], int]) -> int {
    s = ui.schedule;
    ensure_ui(
        not s.closed
            and not s.busy
            and token > 0
            and (token == ui.installed or token == ui.shown),
        "inactive handler",
    );
    s.busy = True;
    s.feedback = 0;
    try {
        answer: list[int] = [];
        batch(lambda { answer.append(handler()); });
        request_view(s);
        return answer[0];
    } finally {
        s.busy = False;
    }
}

impl close_root(ui: NativeRoot) {
    s = ui.schedule;
    if s.closed {
        return;
    }
    ensure_ui(not s.busy, "root busy");
    s.closed = True;
    s.dirty = False;
    s.wake = None;
    ui.observation.dispose();
    ui.staged = {};
    batch(lambda { install_frames(ui, 0); });
    ui.waiting = [];
}

impl make_access(owner: Lifetime, initial: any, reactive: bool) -> Access {
    storage = [initial];
    read = lambda -> any { return storage[0]; };
    write = lambda (value: any) {
        s = owner.schedule;
        ensure_ui(not s.closed and not s.rendering, "inactive write");
        if owner.retired {
            return;
        }
        ensure_ui(owner.mounted, "inactive write");
        ensure_ui(type(storage[0]) == type(value), "changed cell type");
        storage[0] = value;
        if reactive {
            observed_change(s);
        }
    };
    return Access(fetch=read, store_value=write);
}

impl poll_view(ui: NativeRoot, publish: Callable[[int], None]) -> int {
    s = ui.schedule;
    if s.closed or s.busy or ui.pending != 0 or not s.dirty {
        return 0;
    }
    token = begin_view(ui);
    accepted = False;
    try {
        publish(token);
        ensure_ui(
            not s.rendering and (ui.pending == token or ui.installed == token),
            "missing submission",
        );
        accepted = True;
    } finally {
        if not accepted and ui.pending == token {
            abort_view(ui, token);
        }
    }
    return token;
}
