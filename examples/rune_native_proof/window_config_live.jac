"""Build a configured Rune window from Jac and dispatch native lifecycle events."""
import from desktop {
    NativeWindow,
    CpuFirst,
    el,
    text,
    on_press,
    stage_configured_window,
    run_configured_window,
}

def check(ok: bool, label: str) {
    if not ok {
        raise RuntimeError(label);
    }
}

def created -> int {
    print("created");
    return 0;
}

def window_bound -> int {
    print("window bound");
    return 0;
}

def ready -> int {
    print("ready");
    return 0;
}

def clicked -> int {
    print("clicked");
    return 0;
}

def display_closed -> int {
    print("display closed");
    return 0;
}

with entry {
    button = on_press(el().size(180.0, 60.0).center().child(text("Window config")), clicked);
    tree = el().w_full().h_full().center().child(button);
    window = NativeWindow.new("window-config", 440.0, 300.0, tree).position(110, 75).physical_size(
        360, 240
    ).min_size(240.0, 160.0).max_size(500.0, 360.0).borderless(True).cpu_first(
        CpuFirst.Only
    ).on_created(created).on_window(window_bound).on_ready(ready).on_display_close(display_closed);
    check(stage_configured_window(window), "staged native window");
    check(wait flow run_configured_window(), "native window loop");
    check(not run_configured_window(), "stage consumed by native window loop");
    print("loop returned");
}
