"""A timer and a Rune pointer event drive one persistent headless component."""

import asyncio;
import from desktop { ComponentHost, el, text, on_press }
import from native_ui { Cell, component, state_cell, submit_view, write_cell }
import from native_tasks { TaskLease, task_effect }
import from native_driver {
    ViewDriver,
    bind_input,
    dispatch_input,
    drive_views,
    publish_update,
    resolve_view,
    stop_views,
    view_driver,
}

def require(ok: bool, message: str) {
    if not ok {
        raise RuntimeError(message);
    }
}

async def load_count(driver: ViewDriver, lease: TaskLease, count: Cell[int], retired: list[int]) {
    try {
        await asyncio.sleep(0.025);
        require(driver.turns == 1, "unexpected idle render");
        require(publish_update(driver, lease, count, 10), "first timer write");
        require(publish_update(driver, lease, count, 20), "second timer write");
        await asyncio.Event().wait();
    } finally {
        require(not publish_update(driver, lease, count, 99), "late update accepted");
        retired.append(1);
    }
}

async def run_counter {
    driver = view_driver();
    ui = driver.ui;
    host = ComponentHost.new(320.0, 240.0);
    values: list[int] = [];
    retired: list[int] = [];
    try {
        installed = lambda (revision: int) -> int {
            resolve_view(driver, revision, True);
            return revision;
        };
        publish = lambda (token: int, group: asyncio.TaskGroup) -> None {
            frame = component(ui, "Counter", "main");
            count = state_cell(ui, frame, "count", 0);
            values.append(count.read());
            task_effect(
                ui,
                frame,
                "load",
                [],
                group,
                lambda (lease: TaskLease) -> Coroutine[any, any, None] {
                    return load_count(driver, lease, count, retired);
                },
            );
            increment = bind_input(
                driver,
                lambda -> int {
                    write_cell(count, count.read() + 1);
                    return count.read();
                },
            );
            button = el().size(140.0, 48.0).center().key("increment").child(
                text(str(count.read()))
            );
            tree = on_press(button, lambda -> int { return dispatch_input(driver, increment); });
            submit_view(ui, token);
            require(host.install(tree, token, installed), "Rune rejected view");
            require(ui.installed == token, "missing Rune acknowledgement");
            if token == 2 {
                require(host.click("increment") == 21, "pointer dispatch");
            } elif token == 3 {
                stop_views(driver);
            }
        };
        await drive_views(driver, publish);
    } finally {
        require(host.close(), "host shutdown");
    }
    require(ui.schedule.closed and driver.turns == 3, "driver shutdown");
    require(values == [0, 20, 21] and len(retired) == 1, "timer and input trace");
    print(values);
    print("Rune async shutdown passed");
}

with entry {
    asyncio.run(run_counter());
}
