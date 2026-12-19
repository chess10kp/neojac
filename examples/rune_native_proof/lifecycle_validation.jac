"""Rejected candidates leave the installed and pending lifecycle intact."""

import from lifecycle_component_generated { describe_row }
import from lifecycle {
    Binding,
    Component,
    Mount,
    publish_tree,
    acknowledge,
    hit,
    publish,
    require,
}

glob current: int = 0,
     failed: int = 0,
     submissions: int = 0,
     staged: list[Mount] = [];

def submit(rows: list[Mount], revision: int, token: int) -> None {
    current = token;
    submissions += 1;
    staged = rows;
}

def releases -> int {
    return 0;
}

def fail_submit(rows: list[Mount], revision: int, token: int) -> None {
    failed = token;
    raise RuntimeError("adapter failed");
}

def inline_submit(rows: list[Mount], revision: int, token: int) -> None {
    acknowledge(token);
}

def reject(adapter: Binding, keys: list[str], reason: str) -> None {
    try {
        publish(adapter, keys, 0);
    } except RuntimeError as err {
        require(str(err) == reason, "unexpected rejection: " + str(err));
        return;
    }
    raise RuntimeError("accepted invalid submission");
}

with entry {
    adapter = Binding(submit=submit, releases=releases);
    reject(adapter, ["A", "A"], "duplicate sibling key: A");
    reject(Binding(submit=fail_submit, releases=releases), ["C"], "adapter failed");
    reject(Binding(submit=inline_submit, releases=releases), ["C"], "inline acknowledgment");
    try {
        acknowledge(failed);
        raise ValueError("failed submission committed");
    } except RuntimeError as err {
        require(str(err) == "unexpected installed attempt", "unexpected acknowledgment error");
    }
    publish(adapter, ["A", "B"], 0);
    reject(adapter, ["C"], "candidate already outstanding");
    try {
        acknowledge(failed);
        raise ValueError("late installation committed retry");
    } except RuntimeError as err {
        require(str(err) == "unexpected installed attempt", "stale attempt changed retry");
    }
    a = staged[0];
    b = staged[1];
    rejected = False;
    try {
        publish(adapter, ["A", "A"], 0);
    } except RuntimeError {
        rejected = True;
    }
    require(rejected and submissions == 1, "duplicate candidate reached adapter");
    require(acknowledge(current) == 0, "duplicate candidate damaged pending frame");
    require(hit(a, 0) == 1 and hit(b, 0) == 1, "pending identities changed");

    stale = describe_row(a, 0, failed);
    try {
        stale.handler();
        raise ValueError("failed attempt handler ran");
    } except RuntimeError as err {
        require(str(err) == "inactive handler" and a.presses == 1, "stale handler mutated state");
    }
    for revision in [0, 2, -1] {
        rejected = False;
        try {
            publish(adapter, ["C"], revision);
        } except RuntimeError {
            rejected = True;
        }
        require(rejected and submissions == 1, "invalid revision reached adapter");
    }
    require(
        a.attached and b.attached and a.cleanups == 0 and b.cleanups == 0,
        "rejection retired committed state",
    );
    publish(adapter, ["B"], 1);
    require(submissions == 2 and acknowledge(current) == 1, "valid update failed after rejection");
    require(
        hit(b, 1) == 2 and a.cleanups == 1 and not a.attached,
        "recovery lost keyed state or removal cleanup",
    );
    left = Component(kind="Group", key="left");
    right = Component(kind="Group", key="right");
    first = Component(kind="Row", key="S5:", parent_index=0);
    second = Component(kind="Row", key="S5:", parent_index=2);
    position = Component(kind="Row", key="", parent_index=0, source_slot=5);
    publish_tree(adapter, [left, first, right, second, position], 2);
    acknowledge(current);
    lrow = staged[1];
    rrow = staged[3];
    local = staged[4];
    require(hit(lrow, 2) == 1 and hit(rrow, 2) == 1 and hit(local, 2) == 1, "key collision");
    publish_tree(
        adapter,
        [right, first, left, second, Component(kind="Row", key="", parent_index=2, source_slot=5)],
        3,
    );
    acknowledge(current);
    require(
        hit(staged[1], 3) == 2 and rrow.presses == 2 and lrow.presses == 1, "wrong reordered parent"
    );
    require(hit(staged[4], 3) == 2 and local.presses == 2, "lost positional state");
    publish_tree(
        adapter,
        [
            Component(kind="Panel", key="right"),
            first,
            left,
            Component(kind="Button", key="S5:", parent_index=2),
        ],
        4,
    );
    require(lrow.attached and rrow.attached, "staging retired children");
    acknowledge(current);
    require(
        lrow.cleanups == 1 and rrow.cleanups == 1 and local.cleanups == 1, "replacement cleanup"
    );
    require(hit(staged[1], 4) == 1 and hit(staged[3], 4) == 1, "replacement inherited state");
    publish(adapter, [], 5);
    acknowledge(current);
    print("identity_passed parent_reorder=1 source_slot=1 parent_replacement=1 type_replacement=1");
    print("lifecycle_validation_passed duplicate=1 invalid_revisions=3 recovery=1");
}
