"""Test task ownership under the native Jac asyncio scheduler."""

import asyncio;
import from native_ui {
    NativeRoot,
    native_root,
    begin_view,
    component,
    state_cell,
    submit_view,
    commit_view,
    abort_view,
    close_root,
    Cell,
}
import from native_tasks { TaskLease, publish_task, task_effect }

glob events: list[str] = [];

async def observe(lease: TaskLease, value: Cell[int], sibling: Cell[int], label: str) -> None {
    events.append("start " + label);
    try {
        await asyncio.sleep(0);
        if publish_task(lease, sibling, 888) or sibling.read() != 0 {
            raise RuntimeError("foreign cell accepted");
        }
        if not publish_task(lease, value, value.read() + 1) {
            raise RuntimeError("lost task");
        }
        events.append("update " + label);
        await asyncio.sleep(60);
    } finally {
        if publish_task(lease, value, 777) {
            raise RuntimeError("stale task");
        }
        events.append("stop " + label);
    }
}

def render(ui: NativeRoot, group: asyncio.TaskGroup, label: str, discard: bool) -> None {
    token = begin_view(ui);
    if label != "" {
        peer = component(ui, "Observer", "peer");
        sibling = state_cell(ui, peer, "count", 0);
        frame = component(ui, "Observer", "key");
        value = state_cell(ui, frame, "count", 0);
        task_effect(
            ui,
            frame,
            "watch",
            [label],
            group,
            lambda (lease: TaskLease) -> Coroutine[any, any, None] {
                return observe(lease, value, sibling, label);
            },
        );
    }
    submit_view(ui, token);
    if discard {
        abort_view(ui, token);
    } else {
        commit_view(ui, token);
    }
}

async def exercise -> None {
    ui = native_root();
    async with asyncio.TaskGroup() as group {
        try {
            render(ui, group, "discarded", True);
            render(ui, group, "never", False);
            render(ui, group, "A", False);
            await asyncio.sleep(0);
            await asyncio.sleep(0);
            if not ui.schedule.dirty {
                raise RuntimeError("no update");
            }
            render(ui, group, "A", False);
            await asyncio.sleep(0);
            render(ui, group, "B", False);
            await asyncio.sleep(0);
            render(ui, group, "", False);
            await asyncio.sleep(0);
            render(ui, group, "C", False);
            await asyncio.sleep(0);
        } finally {
            close_root(ui);
        }
    }
    print(events);
    if events != ["start A", "update A", "stop A", "start B", "stop B", "start C", "stop C"] {
        raise RuntimeError("task lifecycle mismatch");
    }
}

async def failing(lease: TaskLease) -> None {
    raise RuntimeError("child failure");
}

async def check_failure -> None {
    ui = native_root();
    failed = False;
    try {
        async with asyncio.TaskGroup() as group {
            try {
                token = begin_view(ui);
                frame = component(ui, "Error", "child");
                task_effect(ui, frame, "fail", [], group, failing);
                submit_view(ui, token);
                commit_view(ui, token);
                await asyncio.sleep(0);
            } finally {
                close_root(ui);
            }
        }
    } except ExceptionGroup as errors {
        failed = len(errors.exceptions) == 1 and str(errors.exceptions[0]) == "child failure";
    }
    if not failed or not ui.schedule.closed {
        raise RuntimeError("missing task error");
    }
}

async def finish(lease: TaskLease, saved: list[TaskLease]) {
    saved.append(lease);
}

async def check_completion {
    saved: list[TaskLease] = [];
    ui = native_root();
    async with asyncio.TaskGroup() as group {
        token = begin_view(ui);
        frame = component(ui, "Observer", "key");
        value = state_cell(ui, frame, "count", 0);
        task_effect(
            ui,
            frame,
            "short",
            [],
            group,
            lambda (lease: TaskLease) -> Coroutine[any, any, None] { return finish(lease, saved); },
        );
        submit_view(ui, token);
        commit_view(ui, token);
        await asyncio.sleep(0);
        if len(saved) != 1 or publish_task(saved[0], value, 9) or value.read() != 0 {
            raise RuntimeError("completed lease accepted");
        }
        close_root(ui);
    }
}

with entry {
    asyncio.run(check_completion());
    asyncio.run(check_failure());
    asyncio.run(exercise());
}
