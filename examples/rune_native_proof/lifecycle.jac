"""Keyed Jac component and mount runtime shared by the lifecycle adapters."""

obj Binding {
    has submit: Callable[[list[Mount], int, int], None];
    has releases: Callable[[], int];
}

obj Component {
    has kind: str;
    has key: str;
    # Index of an earlier parent in this render. -1 denotes the root.
    has parent_index: int = -1;
    # Nonnegative source slots identify unkeyed calls.
    has source_slot: int = -1;
}

obj Mount {
    has identity: str;
    has key: str;
    has revision: int;
    has presses: int = 0;
    has attached: bool = False;
    has effects: int = 0;
    has cleanups: int = 0;
}

glob live: list[Mount] = [],
     pending: list[Mount] = [],
     retired: list[Mount] = [],
     attempt: int = 0,
     installed_token: int = -1,
     accepted: int = -1,
     submitting: bool = False,
     published: int = -1,
     committed: int = -1,
     superseded_mounts: list[Mount] = [],
     finished: int = 0;

def require(ok: bool, why: str) -> None {
    if not ok {
        raise RuntimeError(why);
    }
}

def describe_tree(nodes: list[Component], revision: int) -> list[Mount] {
    rows: list[Mount] = [];
    seen: set[str] = set();
    previous = {mount.identity: mount for mount in live};
    for item in nodes {
        require(-1 <= item.parent_index and item.parent_index < len(rows), "invalid parent index");
        parent_path = "" if item.parent_index == -1 else rows[item.parent_index].identity;
        require(
            item.source_slot >= -1 and (item.source_slot == -1 or item.key == ""),
            "ambiguous component key",
        );
        # Length prefixes keep arbitrary key text distinct from path separators.
        slot = "K" + str(len(item.key)) + ":" + item.key
            if item.source_slot == -1
            else "S" + str(item.source_slot) + ":";
        address = parent_path + slot;
        require(address not in seen, "duplicate sibling key: " + item.key);
        seen.add(address);
        identity = address + "T" + str(len(item.kind)) + ":" + item.kind;
        if identity in previous {
            rows.append(previous[identity]);
        } else {
            rows.append(Mount(identity=identity, key=item.key, revision=revision));
        }
    }
    return rows;
}

def row_nodes(keys: list[str]) -> list[Component] {
    return [Component(kind="Row", key=key) for key in keys];
}

def marker(event: str, mount: Mount) -> None {
    print("lifecycle " + event + " " + mount.key + "@" + str(mount.revision));
}

def retire(mount: Mount) -> None {
    require(mount.attached and mount.effects == 1 and mount.cleanups == 0, "invalid retirement");
    mount.attached = False;
    marker("detach", mount);
    mount.cleanups += 1;
    retired.append(mount);
    marker("cleanup", mount);
}

def acknowledge(token: int) -> int {
    revision = published;
    require(not submitting, "inline acknowledgment");
    require(token > 0 and token == accepted, "unexpected installed attempt");
    require(revision == committed + 1, "commit skipped a revision");
    previous = live;
    live = pending;
    committed = revision;
    installed_token = token;
    print("lifecycle commit " + str(revision));
    kept = {mount.identity for mount in live};
    for old in previous {
        if old.identity not in kept {
            retire(old);
        }
    }
    for mount in live {
        if not mount.attached {
            require(mount.effects == 0 and mount.cleanups == 0, "reattached retired ref");
            mount.attached = True;
            marker("attach", mount);
            mount.effects += 1;
            marker("effect", mount);
        }
    }
    return revision;
}

def check_handler(token: int) -> None {
    require(token > 0 and token == installed_token, "inactive handler");
}

def hit(mount: Mount, revision: int) -> int {
    require(committed == revision, "hit before adapter installation");
    require(mount.attached and mount.effects == 1 and mount.cleanups == 0, "hit without live ref");
    mount.presses += 1;
    marker("hit " + str(revision) + " " + str(mount.presses), mount);
    return mount.presses;
}

def publish(binding: Binding, keys: list[str], revision: int) -> None {
    publish_tree(binding, row_nodes(keys), revision);
}

def publish_tree(binding: Binding, nodes: list[Component], revision: int) -> None {
    require(revision == committed + 1, "stale or skipped candidate revision");
    candidate = describe_tree(nodes, revision);
    require(not submitting and published == committed, "candidate already outstanding");
    attempt += 1;
    submitting = True;
    try {
        print("lifecycle submit " + str(revision));
        binding.submit(candidate, revision, attempt);
    } finally {
        submitting = False;
    }
    accepted = attempt;
    pending = candidate;
    published = revision;
}

def advance(binding: Binding, revision: int) -> int {
    require(committed == revision, "control hit before adapter installation");
    if revision == 0 {
        superseded_mounts = describe_tree(row_nodes(["B", "C"]), 99);
        print("lifecycle submit 99");
        binding.submit(superseded_mounts, 99, -99);
        require(binding.releases() == 0 and committed == 0, "candidate not queued");
        publish(binding, ["B", "A"], 1);
        require(binding.releases() == 1, "superseded handler not released on replacement");
        print("lifecycle release 99");
    } elif revision == 1 {
        publish(binding, ["B"], 2);
    } elif revision == 2 {
        publish(binding, ["A", "B"], 3);
    } elif revision == 3 {
        publish(binding, [], 4);
    } else {
        finished += 1;
        print("lifecycle empty " + str(finished));
    }
    return revision;
}

def control(binding: Binding, rows: list[Mount], revision: int) -> int {
    if revision == 99 {
        return hit(rows[1], revision);
    }
    return advance(binding, revision);
}

def start(binding: Binding) -> None {
    publish(binding, ["A", "B"], 0);
}

def finish(binding: Binding, closed: bool) -> None {
    if closed {
        require(
            committed == 3
                and published == 3
                and len(live) == 2
                and finished == 0
                and len(retired) == 1
                and live[0].key == "A"
                and live[0].revision == 3
                and live[1].key == "B"
                and live[1].revision == 0,
            "closed without both rows mounted",
        );
        print("lifecycle shutdown 3");
        for mount in live {
            retire(mount);
        }
        live = [];
    } else {
        require(committed == 4 and len(live) == 0 and finished == 2, "incomplete interaction");
    }
    require(
        len(retired) == 3
            and retired[0].presses == 2
            and retired[1].presses == 1
            and retired[2].presses == 5,
        "wrong mount history",
    );
    for mount in retired {
        require(
            not mount.attached and mount.effects == 1 and mount.cleanups == 1,
            "retired mount did not clean up exactly once",
        );
    }
    require(binding.releases() == 1, "superseded handler not released exactly once");
    unused = superseded_mounts[1];
    require(
        not unused.attached
            and unused.effects == 0
            and unused.cleanups == 0
            and unused.presses == 0,
        "superseded mount became live",
    );
    print("lifecycle passed");
}
