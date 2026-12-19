"""Headless keyed lifecycle proof. Run: neojac run keyed_lifecycle.jac

One sibling list, with unique keys. Stage owns only descriptions; commit
reuses live state by key, mounts additions, and retires removals. Cleanup
here is explicit Jac bookkeeping, not a Rune or GC finalizer.
"""

obj Row {
    has key: str;
    has label: str;
}

obj State {
    has presses: int = 0;
    has cleanups: int = 0;
}

obj LiveRow {
    has row: Row;
    has state: State;
}

obj Root {
    has live: list[LiveRow] = [];
    has pending: list[Row] = [];
    has staged: bool = False;

    def stage(rows: list[Row]) -> None {
        keys: list[str] = [];
        candidate: list[Row] = [];
        for row in rows {
            if row.key in keys {
                raise RuntimeError("duplicate key: " + row.key);
            }
            keys.append(row.key);
            candidate.append(Row(key=row.key, label=row.label));
        }
        self.pending = candidate;
        self.staged = True;
    }

    def discard -> None {
        self.pending = [];
        self.staged = False;
    }

    def state_for(key: str) -> State {
        for old in self.live {
            if old.row.key == key {
                return old.state;
            }
        }
        return State();
    }

    def commit -> None {
        if not self.staged {
            return;
        }
        next_live: list[LiveRow] = [];
        kept: list[str] = [];
        for row in self.pending {
            next_live.append(LiveRow(row=row, state=self.state_for(row.key)));
            kept.append(row.key);
        }
        for old in self.live {
            if old.row.key not in kept {
                old.state.cleanups += 1;
            }
        }
        self.live = next_live;
        self.discard();
    }
}

def require(ok: bool, message: str) -> None {
    if not ok {
        raise RuntimeError(message);
    }
}

with entry {
    app = Root();
    app.stage([Row(key="a", label="A"), Row(key="b", label="B")]);
    require(len(app.live) == 0, "stage mounted rows before commit");
    app.commit();
    a = app.live[0].state;
    b = app.live[1].state;
    a.presses = 7;
    b.presses = 3;

    app.stage([Row(key="b", label="discarded"), Row(key="c", label="C")]);
    require(
        app.live[0].row.key == "a" and app.live[1].row.label == "B",
        "stage changed the committed view",
    );
    app.discard();
    app.commit();
    require(
        len(app.live) == 2
            and app.live[0].row.key == "a"
            and app.live[1].row.label == "B"
            and a.cleanups == 0
            and b.cleanups == 0,
        "discard leaked changes or retired live state",
    );

    app.stage([Row(key="b", label="B updated"), Row(key="a", label="A")]);
    app.commit();
    require(
        app.live[0].row.key == "b"
            and app.live[0].row.label == "B updated"
            and app.live[1].row.key == "a",
        "commit did not publish new order and label",
    );
    require(
        app.live[0].state.presses == 3 and app.live[1].state.presses == 7,
        "state followed position instead of key",
    );
    app.live[0].state.presses += 1;
    require(
        b.presses == 4 and a.presses == 7 and a.cleanups == 0 and b.cleanups == 0,
        "reorder copied or retired live state",
    );

    app.stage([Row(key="b", label="B")]);
    require(a.cleanups == 0, "stage retired a live row");
    app.commit();
    require(
        len(app.live) == 1 and a.cleanups == 1 and b.cleanups == 0,
        "removal did not retire only the removed row",
    );
    app.stage([Row(key="a", label="A remounted"), Row(key="b", label="B")]);
    app.commit();
    fresh_a = app.live[0].state;
    require(fresh_a.presses == 0 and fresh_a.cleanups == 0, "remount reused retired state");

    app.stage([]);
    app.commit();
    app.commit();
    require(
        len(app.live) == 0 and fresh_a.cleanups == 1 and b.cleanups == 1 and a.cleanups == 1,
        "final cleanup did not retire each mount exactly once",
    );
    print("keyed_lifecycle_passed");
}
