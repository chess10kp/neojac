"""Drive ordinary asyncio.sleep and sock_recv without explicit wait registration."""

import asyncio;
import socket;
import sys;
import threading;
import time;
import from desktop { El, text, stage_component_window, update_window_revision, run_async_window }
import from desktop_asyncio { desktop_asyncio, asyncio_turn }
import from native_asyncio { spawn_async, close_async }
import from native_ui {
    Cell,
    native_root,
    component,
    state_cell,
    write_cell,
    poll_view,
    submit_view,
    commit_view,
    abort_view,
    close_root,
}

glob ui = native_root(),
     host = desktop_asyncio(),
     clients = [socket.socket(fileno=int(sys.argv[1])), socket.socket(fileno=int(sys.argv[2]))],
     observed: list[int] = [],
     values: list[int] = [],
     announced = False,
     idle_polls = 0,
     failures: list[str] = [];

def require(ok: bool, why: str) {
    if not ok {
        raise RuntimeError(why);
    }
}

def worker -> int {
    time.sleep(0.08);
    return threading.get_ident();
}

async def signal {
    owner = threading.get_ident();
    await asyncio.sleep(0.08);
    completed_by = await asyncio.to_thread(worker);
    require(completed_by != owner and threading.get_ident() == owner, "worker handoff");
    announced = True;
    await asyncio.get_running_loop().sock_sendall(clients[0], b"W");
}

async def read_one(index: int, count: Cell[int]) {
    received = await asyncio.get_running_loop().sock_recv(clients[index], 1);
    expected = b"A" if index == 0 else b"B";
    require(announced and received == expected, "wrong socket");
    observed.append(index);
    write_cell(count, count.read() + index + 1);
    if len(observed) == 1 {
        await asyncio.get_running_loop().sock_sendall(clients[0], b"W");
    }
}

def installed(revision: int) -> int {
    try {
        commit_view(ui, revision);
        return revision;
    } except Exception as error {
        failures.append(str(error));
        return -1;
    }
}

def tree(token: int) -> El {
    frame = component(ui, "Concurrent", "main");
    value = state_cell(ui, frame, "count", 0);
    values.append(value.read());
    if token == 1 {
        spawn_async(host, signal);
        spawn_async(host, lambda -> Coroutine[any, any, None] { return read_one(0, value); });
        spawn_async(host, lambda -> Coroutine[any, any, None] { return read_one(1, value); });
    }
    submit_view(ui, token);
    return text(str(value.read()));
}

def publish(token: int) {
    update_window_revision(tree(token), token, installed);
}

def turn -> int {
    try {
        if ui.installed == 3 {
            return -1;
        }
        before = len(observed);
        waiting = announced;
        pending = asyncio_turn(host);
        if waiting and len(observed) == before {
            idle_polls += 1;
        }
        require(pending == (len(observed) < 2), "unexpected task lifecycle");
        return poll_view(ui, publish);
    } except Exception as error {
        failures.append(str(error));
        return -1;
    }
}

with entry {
    try {
        for client in clients {
            client.setblocking(False);
        }
        require(
            poll_view(
                ui,
                lambda (token: int) {
                    require(
                        stage_component_window(tree(token), token, installed, turn), "stage failed"
                    );
                },
            )
                == 1,
            "initial view",
        );
        wait flow run_async_window();
        if len(failures) > 0 {
            raise RuntimeError(failures[0]);
        }
        require(ui.installed == 3 and ui.pending == 0, "missing final acknowledgement");
    } finally {
        try {
            close_async(host, True);
        } finally {
            for client in clients {
                client.close();
            }
            if ui.pending > 0 {
                abort_view(ui, ui.pending);
            }
            close_root(ui);
        }
    }
    require(ui.schedule.closed and len(observed) == 2, "incomplete shutdown");
    print(observed);
    print(values);
    print(idle_polls);
}
