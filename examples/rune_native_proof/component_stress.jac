"""Nested keyed rows under parent replacement, discard and delayed input."""

import sys;
import from native_ui {
    NativeRoot,
    Frame,
    native_root,
    begin_view,
    component,
    state_cell,
    write_cell,
    effect,
    submit_view,
    abort_view,
    commit_view,
    dispatch,
    close_root,
}

obj Ledger {
    has active: list[int],
        expected: list[int],
        entries: int = 0,
        exits: int = 0,
        presses: int = 0,
        stale: int = 0,
        rejected_writes: int = 0;
}

obj Handler {
    has index: int,
        token: int,
        fire: Callable[[], int];
}

def require(ok: bool, message: str) {
    if not ok {
        raise RuntimeError(message);
    }
}

def row(
    ui: NativeRoot, panel: Frame, group: int, key: int, book: Ledger, discard: bool
) -> Handler {
    index = group * 16 + key;
    frame = component(ui, "Row", str(key), panel.identity);
    token = frame.token;
    count = state_cell(ui, frame, "count", index * 10000);
    expected = index * 10000 if discard else book.expected[index];
    require(count.read() == expected, "keyed state migrated");
    effect(
        ui,
        frame,
        "lifetime",
        [],
        lambda -> Callable[[], None] {
            require(book.active[index] == 0, "replacement before cleanup");
            book.active[index] = token;
            book.entries += 1;
            return lambda -> None {
                require(book.active[index] == token, "duplicate or stale cleanup");
                book.active[index] = 0;
                book.exits += 1;
            };
        },
    );
    action = lambda -> int {
        write_cell(count, count.read() + 1);
        return count.read();
    };
    return Handler(index=index, token=token, fire=action);
}

def stage(ui: NativeRoot, turn: int, book: Ledger, discard: bool) -> list[Handler] {
    token = begin_view(ui);
    page = component(ui, "Page", "main");
    handlers: list[Handler] = [];
    for pos in range(4) {
        group = (turn + pos) % 4;
        generation = (turn + group * 3) // 12;
        kind = "Discard" if discard else ("Left" if generation % 2 == 0 else "Right");
        panel = component(ui, kind, str(group), page.identity);
        for slot in range(16) {
            key = (turn + slot * 7) % 16;
            handlers.append(row(ui, panel, group, key, book, discard));
        }
    }
    submit_view(ui, token);
    return handlers;
}

def press(ui: NativeRoot, item: Handler, book: Ledger) {
    actual = dispatch(ui, item.token, item.fire);
    book.expected[item.index] += 1;
    book.presses += 1;
    require(actual == book.expected[item.index], "delayed handler read stale state");
}

def reject(ui: NativeRoot, item: Handler, book: Ledger) {
    try {
        dispatch(ui, item.token, item.fire);
    } except RuntimeError as err {
        require(str(err) == "inactive handler", "wrong rejection reason");
        book.stale += 1;
        return;
    }
    raise RuntimeError("stale handler ran");
}

def reject_write(item: Handler, book: Ledger) {
    fire = item.fire;
    try {
        fire();
    } except RuntimeError as err {
        require(str(err) == "inactive write", "inactive cell guard");
        book.rejected_writes += 1;
        return;
    }
    raise RuntimeError("inactive cell accepted a write");
}

def stress(turns: int) {
    ui = native_root();
    book = Ledger(active=[0 for i in range(64)], expected=[i * 10000 for i in range(64)]);
    shown: list[Handler] = [];
    delayed: list[Handler] = [];
    retired_rows: set[int] = set();
    discards = 0;
    for turn in range(turns) {
        if turn % 5 == 0 {
            probe = stage(ui, turn, book, True);
            reject(ui, probe[0], book);
            if turn > 0 {
                press(ui, shown[0], book);
            }
            abort_view(ui, probe[0].token);
            reject(ui, probe[0], book);
            # Bypass dispatch to check the cell of a never-mounted frame.
            reject_write(probe[0], book);
            discards += 1;
        }
        if turn > 0 and turn % 3 == 0 {
            # Exactly one of the four parent types changes every third turn.
            group = (4 - (turn // 3) % 4) % 4;
            for key in range(16) {
                index = group * 16 + key;
                book.expected[index] = index * 10000;
            }
        }
        candidate = stage(ui, turn, book, False);
        reject(ui, candidate[0], book);
        commit_view(ui, candidate[0].token);
        require(len(ui.live) == 69 and ui.pending == 0, "unexpected frame count");
        require(book.exits == (turn // 3) * 16 and book.entries == book.exits + 64, "effect churn");
        if turn > 0 {
            reject(ui, shown[0], book);
        }
        shown = candidate;
        for pos in range(4) {
            item = shown[pos * 16 + (turn // 16) % 16];
            press(ui, item, book);
            press(ui, item, book);
        }
        # Keep a bounded ring of callback generations alive across many replacements.
        epoch = turn // 20;
        if turn % 20 == 0 {
            # Stride 17 moves through every parent and key in 64 samples.
            saved = shown[(epoch * 17) % 64];
            if len(delayed) < 8 {
                delayed.append(saved);
            } else {
                delayed[epoch % 8] = saved;
            }
        }
        if epoch > 0 {
            old = delayed[(epoch - 1) % 8];
            reject(ui, old, book);
            reject_write(old, book);
            retired_rows.add(old.index);
        }
    }
    pending = stage(ui, turns, book, True);
    close_root(ui);
    close_root(ui);
    require(ui.pending == 0 and len(ui.live) == 0 and len(ui.staged) == 0, "root retained frames");
    require(book.entries == book.exits and book.active == [0 for i in range(64)], "leaked effects");
    reject(ui, pending[0], book);
    reject(ui, shown[0], book);
    reject_write(shown[0], book);
    for old in delayed {
        reject(ui, old, book);
    }
    print([
        turns,
        discards,
        book.entries,
        book.exits,
        book.presses,
        book.stale,
        book.rejected_writes,
        len(retired_rows),
    ]);
}

with entry {
    stress(int(sys.argv[1]));
}
