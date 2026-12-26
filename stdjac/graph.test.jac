import from common.contract { Secret }
import from .reactive { Observation }

node Note {
    has text: str = "";
}

obj MemoryStore(Store) {
    has kept: dict[str, Row] = {},
        users: dict[str, str] = {},
        at: int = 0,
        changed: list[Row] = [],
        refuses: bool = False;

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
