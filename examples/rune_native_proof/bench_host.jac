"""Measure equivalent native Rust and Jac Rune trees in one release executable."""
import sys;
import time;
import from desktop { ComponentHost, col, el, text, on_press, rust_counter_sample }
import from native_ui {
    native_root,
    begin_view,
    component,
    state_cell,
    write_cell,
    dispatch,
    submit_view,
    commit_view,
    close_root,
}

def jac_counter_sample(turns: int, rows: int) {
    started = time.perf_counter_ns();
    ui = native_root();
    host = ComponentHost.new(320.0, 240.0);
    samples: list[tuple[int, int, int, int]] = [];
    try {
        for step in range(turns + 1) {
            start = time.perf_counter_ns();
            token = begin_view(ui);
            count = state_cell(ui, component(ui, "Counter", "main"), "count", 0);
            value = count.read();
            increment = lambda -> int {
                write_cell(count, count.read() + 1);
                return count.read();
            };
            button = el().size(100.0, 40.0).key("add").child(text(str(value)));
            handler = lambda -> int { return dispatch(ui, token, increment); };
            panel = col().w_full().child(on_press(button, handler));
            for i in range(rows) {
                key = i if value % 2 == 0 else rows - i - 1;
                panel = panel.child(text(str(key)).key("row-" + str(key)));
            }
            submit_view(ui, token);
            built = time.perf_counter_ns();
            installed = lambda (revision: int) -> int {
                commit_view(ui, revision);
                return revision;
            };
            if not host.install(panel, token, installed) or ui.installed != token or value != step {
                raise RuntimeError("installation mismatch");
            }
            committed = time.perf_counter_ns();
            if step < turns and host.click("add") != token {
                raise RuntimeError("dispatch mismatch");
            }
            clicked = time.perf_counter_ns();
            samples.append((
                built - start,
                committed - built,
                clicked - committed,
                committed - started,
            ));
        }
    } finally {
        host.close();
        close_root(ui);
    }
    for (a, b, c, d) in samples {
        print(a, b, c, d);
    }
}

with entry {
    turns = int(sys.argv[2]);
    rows = int(sys.argv[3]);
    if sys.argv[1] not in ["rust", "jac"] or not (1 <= turns <= 5000 and 0 <= rows <= 1000) {
        raise ValueError("invalid mode or sample size");
    }
    if sys.argv[1] == "rust" {
        print(rust_counter_sample(turns, rows));
    } else {
        jac_counter_sample(turns, rows);
    }
}
