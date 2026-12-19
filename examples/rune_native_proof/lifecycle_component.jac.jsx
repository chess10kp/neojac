"""Adapter-neutral lifecycle view; lowered once for both native bindings."""

import from lifecycle { Binding, Mount, check_handler, control, hit }

obj PressDesc {
    has key: str;
    has caption: str;
    has changed: bool;
    has handler: Callable[[], int];
}

obj LifecycleDesc {
    has rows: list[PressDesc];
    has control: PressDesc;
}

def row_desc(key: str, caption: str, changed: bool, handler: Callable[[], int]) -> PressDesc {
    return PressDesc(key=key, caption=caption, changed=changed, handler=handler);
}

def control_desc(caption: str, changed: bool, handler: Callable[[], int]) -> PressDesc {
    return PressDesc(key="control", caption=caption, changed=changed, handler=handler);
}

def lifecycle_desc(rows: list[PressDesc], button: PressDesc) -> LifecycleDesc {
    return LifecycleDesc(rows=rows, control=button);
}

def describe_row(mount: Mount, revision: int, token: int) -> PressDesc {
    action = lambda -> int { check_handler(token); return hit(mount, revision); };
    return jsx! <LifecycleRow key={mount.identity} caption={mount.key} changed={mount.key == "B"} handler={action} />;
}

def describe_lifecycle(binding: Binding, mounts: list[Mount], revision: int, token: int) -> LifecycleDesc {
    rows: list[PressDesc] = [];
    for mount in mounts { rows.append(describe_row(mount, revision, token)); }
    action = lambda -> int { check_handler(token); return control(binding, mounts, revision); };
    return jsx! <Lifecycle rows={rows}>
        <LifecycleControl caption={"Advance " + str(revision)} changed={revision % 2 == 1} handler={action} />
    </Lifecycle>;
}
