impl Cell.read -> T {
    return self.access.fetch();
}

impl native_root -> NativeRoot {
    return NativeRoot(schedule=Schedule(), live={}, staged={}, addresses=set());
}

impl ensure_ui(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

impl begin_view(ui: NativeRoot) -> int {
    s = ui.schedule;
    ensure_ui(not s.closed and not s.busy and ui.pending == 0, "root unavailable");
    ensure_ui(s.feedback < 50, "effect update limit");
    s.rendering = True;
    s.busy = True;
    s.dirty = False;
    ui.serial += 1;
    ui.pending = ui.serial;
    return ui.pending;
}

impl segment(value: str) -> str {
    return str(len(value)) + ":" + value;
}

impl component(
    ui: NativeRoot, kind: str, key: str, parent: str = "", position: int = -1
) -> Frame {
    ensure_ui(ui.schedule.rendering, "outside view");
    ensure_ui(parent == "" or parent in ui.staged, "unknown parent");
    ensure_ui(position >= -1 and (position == -1 or key == ""), "ambiguous key");
    address = parent
        + ("K" + segment(key) if position == -1 else "S" + str(position) + ":");
    ensure_ui(address not in ui.addresses, "duplicate sibling");
    ui.addresses.add(address);
    name = address + "T" + segment(kind);
    owner = ui.live[name].owner if name in ui.live else Lifetime(schedule=ui.schedule);
    frame = Frame(
        identity=name,
        token=ui.pending,
        owner=owner,
        cells={},
        effects={},
        slots=set(),
        raw_keys=set(),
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

impl subtree_key(ui: NativeRoot, frame: Frame, key: str) -> str {
    check_frame(ui, frame);
    ensure_ui(key not in frame.raw_keys, "duplicate subtree key");
    frame.raw_keys.add(key);
    return frame.identity + "R" + segment(key);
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
    ensure_ui(name in old.cells, "changed hook");
    return old.cells[name];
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
    prior: Cell[T] = kept;
    ensure_ui(
        prior.reactive == reactive and type(prior.read()) == type(initial),
        "changed cell type",
    );
    frame.cells[name] = prior;
    return prior;
}

impl state_cell[T](ui: NativeRoot, frame: Frame, name: str, initial: T) -> Cell[T] {
    ensure_ui(
        isinstance(initial, (int, float, str, bool)), "state requires immutable scalar"
    );
    return hook_cell(ui, frame, name, initial, True);
}

impl ref_cell[T](ui: NativeRoot, frame: Frame, name: str, initial: T) -> Cell[T] {
    return hook_cell(ui, frame, name, initial, False);
}

impl lazy_cell[T](
    ui: NativeRoot, frame: Frame, name: str, make: Callable[[], T]
) -> Cell[T] {
    kept = kept_cell(ui, frame, name);
    if kept is None {
        return new_cell(frame, name, make(), False);
    }
    prior: Cell[T] = kept;
    ensure_ui(not prior.reactive, "changed cell type");
    frame.cells[name] = prior;
    return prior;
}

impl write_cell[T](cell: Cell[T], value: T) {
    cell.access.store_value(value);
}

impl noop_cleanup {}

impl effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    enter: Callable[[], Callable[[], None]],
) {
    place_effect(ui, frame, name, deps, enter, False);
}

impl layout_effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    enter: Callable[[], Callable[[], None]],
) {
    place_effect(ui, frame, name, deps, enter, True);
}

impl place_effect(
    ui: NativeRoot,
    frame: Frame,
    name: str,
    deps: list[str],
    enter: Callable[[], Callable[[], None]],
    layout: bool,
) {
    claim_slot(ui, frame, name);
    if frame.identity in ui.live {
        old = ui.live[frame.identity];
        ensure_ui(name in old.effects, "changed hook");
        prior = old.effects[name];
        ensure_ui(prior.layout == layout, "changed hook");
        if prior.active and prior.deps == deps {
            frame.effects[name] = prior;
            return;
        }
    }
    frame.effects[name] = Effect(
        deps=[d for d in deps], enter=enter, cleanup=noop_cleanup, layout=layout
    );
}

impl submit_view(ui: NativeRoot, token: int) {
    ensure_ui(ui.schedule.rendering and token == ui.pending, "invalid submission");
    for name in ui.staged {
        frame = ui.staged[name];
        ensure_ui(
            len(frame.slots) == len(frame.cells) + len(frame.effects), "incomplete hook"
        );
        if name in ui.live {
            ensure_ui(ui.staged[name].slots == ui.live[name].slots, "missing hook");
        }
    }
    ui.schedule.rendering = False;
    ui.schedule.busy = False;
}

impl abort_view(ui: NativeRoot, token: int) {
    ensure_ui(not ui.schedule.busy or ui.schedule.rendering, "root busy");
    ensure_ui(token > 0 and token == ui.pending, "invalid discard");
    ui.staged = {};
    ui.addresses = set();
    ui.pending = 0;
    ui.schedule.rendering = False;
    ui.schedule.busy = False;
    ui.schedule.dirty = True;
}

impl install_frames(ui: NativeRoot, token: int) {
    previous = ui.live;
    ui.live = ui.staged;
    ui.staged = {};
    ui.addresses = set();
    ui.pending = 0;
    ui.installed = token;
    failed = False;
    for name in previous {
        if name not in ui.live {
            previous[name].owner.mounted = False;
            previous[name].owner.retired = True;
        }
    }
    for name in ui.live {
        ui.live[name].owner.mounted = True;
    }
    for name in previous {
        old = previous[name];
        for slot in old.effects {
            item = old.effects[slot];
            if item.active
                and (name not in ui.live or ui.live[name].effects[slot] is not item)
            {
                item.active = False;
                try {
                    item.cleanup();
                } except Exception {
                    failed = True;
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
            try {
                item.cleanup = item.enter();
                item.active = True;
            } except Exception {
                failed = True;
            }
        }
    }
    ensure_ui(not failed, "component effect failed");
}

impl commit_view(ui: NativeRoot, token: int) {
    s = ui.schedule;
    ensure_ui(not s.busy and token > 0 and token == ui.pending, "invalid commit");
    s.busy = True;
    incoming = s.dirty;
    s.dirty = False;
    try {
        install_frames(ui, token);
    } finally {
        s.busy = False;
        s.feedback = s.feedback + 1 if s.dirty else 0;
        s.dirty = s.dirty or incoming;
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
    failed = False;
    try {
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
            try {
                item.cleanup = item.enter();
                item.active = True;
            } except Exception {
                failed = True;
            }
        }
        ui.waiting = keep;
    } finally {
        s.busy = False;
    }
    ensure_ui(not failed, "component effect failed");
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
        return handler();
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
    ui.staged = {};
    install_frames(ui, 0);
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
            s.dirty = True;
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
