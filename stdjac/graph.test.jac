import from common.contract { Secret }
import from .reactive { ExecutionContext, Observation, batch, observe }

node Note {
    has text: str = "";
}

obj MemoryStore(Store) {
    has kept: dict[str, Row] = {},
        users: dict[str, str] = {},
        at: int = 0,
        changed: list[Row] = [],
        refuses: bool = False,
        down: bool = False;

    def open(host: dyn Host) {}

    def kept_as -> str {
        return "memory";
    }

    def types -> dict[str, int] {
        return {};
    }

    def shapes -> dict[str, str] {
        return {};
    }

    def of_type(type_name: str) -> list[Row] {
        return [r for r in self.kept.values() if r.type_name == type_name];
    }

    def rows(ids: list[str]) -> list[Row] {
        return [self.kept[i] for i in ids if i in self.kept];
    }

    def edges(id: str) -> list[Row] {
        return [
            r
            for r in self.kept.values()
            if r.kind == "e" and (r.src == id or r.dst == id)
        ];
    }

    def mark -> int {
        if self.down {
            raise RuntimeError("the store is down");
        }
        return self.at;
    }

    def since(mark: int) -> Changed | None {
        return Changed(rows=list(self.changed));
    }

    def write(w: Writing) -> int {
        if self.refuses {
            self.refuses = False;
            raise StoreConflict(ids=[r.id for r in w.rows]);
        }
        for r in w.rows {
            self.kept[r.id] = Row(
                id=r.id,
                kind=r.kind,
                type_name=r.type_name,
                data=r.data,
                src=r.src,
                dst=r.dst,
                version=r.version + 1,
            );
        }
        for r in w.gone {
            self.kept.pop(r.id, None);
        }
        self.users.update(w.roots);
        self.at += 1;
        return self.at;
    }

    def every -> Iterator[Row] {
        return iter(list(self.kept.values()));
    }

    def root_of(user: str) -> str {
        return self.users.get(user, "");
    }

    def roots -> list[str] {
        return list(self.users.values());
    }

    def shared_root -> str {
        return "";
    }
}

obj NoHost(Host) {
    def data_dir -> str {
        return "";
    }

    def upgraded(what: str) {}

    def secret(s: Secret) -> str {
        return "";
    }
}

test "queries cannot detach nodes, create roots or persist pending writes" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("ann");
    note = Note(text="first");
    mine ++> note;
    commit();
    before = store.at;
    note.text = "pending";
    for operation in range(3) {
        query = observe(
            lambda -> int {
                if operation == 0 {
                    remove(note);
                } elif operation == 1 {
                    root_for("new");
                } else {
                    commit();
                }
                return 0;
            },
        );
        refused = False;
        try {
            query.value();
        } except RuntimeError as e {
            refused = "a query may not change" in str(e);
        }
        query.dispose();
        assert refused;
        assert store.at == before and "new" not in store.users;
        assert note in [mine -->];
    }
    commit();
    assert store.at == before + 1;
}

test "an observer of the graph is told of writes, refreshes and rollbacks only" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("ann");
    note = Note(text="first");
    mine ++> note;
    commit();

    told: list[bool] = [];
    seen = Observation(notify=lambda { told.append(True) });
    seen.begin();
    observe_graph();
    seen.end();
    seen.commit();

    commit();
    refresh_graph();
    root_for("ann");
    assert len(told) == 0, "nothing changed";

    note.text = "second";
    commit();
    assert len(told) == 1, "a write tells once";

    row = store.kept[jid(note)];
    theirs = Row(
        id=row.id,
        kind=row.kind,
        type_name=row.type_name,
        data=row.data.replace("second", "theirs"),
        version=row.version + 1,
    );
    store.kept[row.id] = theirs;
    store.changed = [theirs];
    store.at += 1;
    refresh_graph();
    assert note.text == "theirs";
    assert len(told) == 2, "a refresh that changed a node tells once";

    note.text = "refused";
    store.refuses = True;
    lost = False;
    try {
        commit();
    } except StoreConflict {
        lost = True;
    }
    assert lost;
    assert note.text == "theirs";
    assert len(told) == 3, "a rollback tells once";
    seen.dispose();
}

def failing_observer -> Observation {
    seen = Observation(notify=lambda { raise RuntimeError("the observer failed"); });
    seen.begin();
    observe_graph();
    seen.end();
    seen.commit();
    return seen;
}

test "a failing observer of the graph changes neither a commit nor its errors" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("bea");
    note = Note(text="first");
    mine ++> note;
    commit();
    seen = failing_observer();

    note.text = "second";
    batch(lambda { commit(); });
    assert "second" in store.kept[jid(note)].data;

    note.text = "refused";
    store.refuses = True;
    lost = False;
    try {
        commit();
    } except StoreConflict {
        lost = True;
    }
    assert lost;
    assert note.text == "second";

    def fails -> any {
        note.text = "unkept";
        raise ValueError("the work failed");
    }

    said = "";
    try {
        kept_call("bea", fails);
    } except ValueError as e {
        said = str(e);
    }
    assert said == "the work failed";
    assert note.text == "second";
    assert len(_gate.running) == 0;
    seen.dispose();
}

test "a call that fails to enter or enter again holds no place at the gate" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("cam");
    ran: list[bool] = [];

    def adds -> any {
        ran.append(True);
        mine ++> Note(text="lost");
        store.refuses = True;
        store.down = True;
        return None;
    }

    store.down = True;
    failed = False;
    try {
        kept_call("cam", adds);
    } except RuntimeError {
        failed = True;
    }
    assert failed;
    assert len(ran) == 0;
    assert len(_gate.running) == 0;

    store.down = False;
    failed = False;
    try {
        kept_call("cam", adds);
    } except RuntimeError {
        failed = True;
    }
    assert failed;
    assert len(ran) == 1;
    assert len(_gate.running) == 0;
}

obj Threaded(Turns) {
    def take(work: Callable[[], None]) {
        work();
    }

    def rest {}

    def wake {}

    def waits -> bool {
        return True;
    }
}

test "handing the graph to threads detaches observers and refuses new ones" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("dee");
    note = Note(text="first");
    mine ++> note;
    commit();

    told: list[bool] = [];
    seen = Observation(notify=lambda { told.append(True) });
    seen.begin();
    observe_graph();
    seen.end();
    seen.commit();

    store_in_turn(Threaded());
    refused = False;
    try {
        note.text = "second";
        commit();
        observe_graph();
    } except RuntimeError {
        refused = True;
    } finally {
        store_in_turn(Alone());
    }
    assert refused;
    assert "second" in store.kept[jid(note)].data;
    assert len(told) == 0;
    seen.dispose();
}

test "a threaded graph feed coalesces writes until its owner delivers them" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("observer");
    note = Note(text="first");
    mine ++> note;
    commit();
    store_in_turn(Threaded());
    try {
        feed = graph_feed();
        told: list[str] = [];
        seen = Observation(notify=lambda { told.append(note.text); });
        seen.begin();
        feed.read();
        seen.end();
        seen.commit();
        assert not feed.deliver();
        note.text = "second";
        commit();
        note.text = "third";
        commit();
        assert told == [];
        assert feed.deliver();
        assert told == ["third"];
        assert not feed.deliver();
        signal = feed.signal;
        worker = threading.Thread(target=lambda { signal.set(); });
        worker.start();
        worker.join();
        assert told == ["third"];
        assert feed.deliver();
        assert told == ["third", "third"];
        seen.dispose();
        feed.close();
        feed.close();
        assert len(_gate.signals) == 0;
    } finally {
        store_in_turn(Alone());
    }
}

def window(
    context: ExecutionContext, read: Callable[[], None], notify: Callable[[], None]
) -> Observation {
    seen = Observation(notify=notify);
    context.run(
        lambda {
            seen.begin();
            read();
            seen.end();
            seen.commit();
        },
    );
    return seen;
}

test "two windows on one thread each observe the graph until disposed" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("eve");
    note = Note(text="first");
    mine ++> note;
    commit();

    (left, right) = (ExecutionContext(), ExecutionContext());
    told: list[str] = [];
    one = window(left, lambda { observe_graph(); }, lambda { told.append("left"); });
    two = window(right, lambda { observe_graph(); }, lambda { told.append("right"); });
    note.text = "second";
    commit();
    assert sorted(told) == ["left", "right"];

    left.run(lambda { one.dispose(); });
    told.clear();
    note.text = "third";
    commit();
    assert told == ["right"];
    right.run(lambda { two.dispose(); });
}

test "a feed delivers to every window of its thread, past one that fails" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    mine = root_for("fay");
    note = Note(text="first");
    mine ++> note;
    commit();
    feed = graph_feed();
    store_in_turn(Threaded());
    try {
        (left, right) = (ExecutionContext(), ExecutionContext());
        told: list[str] = [];

        def fails {
            told.append("left");
            raise RuntimeError("the window failed");
        }

        one = window(left, lambda { feed.read(); }, fails);
        two = window(right, lambda { feed.read(); }, lambda { told.append("right"); });
        note.text = "second";
        commit();
        assert told == [];
        assert feed.deliver();
        assert sorted(told) == ["left", "right"];

        left.run(lambda { one.dispose(); });
        told.clear();
        note.text = "third";
        commit();
        assert feed.deliver();
        assert told == ["right"];
        right.run(lambda { two.dispose(); });
        feed.close();
    } finally {
        store_in_turn(Alone());
    }
}

test "a refused write that changed nothing live tells no feed" {
    keep_node[Note]("Note");
    store = MemoryStore();
    graph_open(store, StoreCodec(), NoHost());
    feed = graph_feed();
    store.refuses = True;
    lost = False;
    try {
        root_for("gus");
    } except StoreConflict {
        lost = True;
    }
    assert lost;
    assert not feed.deliver();
    root_for("gus");
    assert feed.deliver();
    feed.close();
}
