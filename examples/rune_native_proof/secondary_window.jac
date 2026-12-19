"""Open a second Rune window from a Jac handler in the running event loop."""
import from desktop {
    NativeWindow,
    CpuFirst,
    el,
    text,
    on_press,
    stage_configured_window,
    run_configured_window,
}

obj Count {
    has value: int = 0;
}

def check(ok: bool, label: str) {
    if not ok {
        raise RuntimeError(label);
    }
}

def primary_ready -> int {
    print("primary ready");
    return 0;
}

def secondary_ready -> int {
    print("secondary ready");
    return 0;
}

def display_closed -> int {
    print("display closed");
    return 0;
}

def click_secondary(count: Count) -> int {
    count.value += 1;
    print("secondary " + str(count.value));
    return 1;
}

def open_secondary {
    count = Count();
    action = lambda -> int { return click_secondary(count); };
    button = on_press(el().size(180.0, 60.0).center().child(text("Secondary window")), action);
    tree = el().w_full().h_full().center().child(button);
    handle = NativeWindow.new("secondary", 260.0, 160.0, tree).position(460, 110).physical_size(
        260, 160
    ).borderless(True).cpu_first(CpuFirst.Only).on_ready(secondary_ready).open();
    check(handle.key() == "secondary" and not handle.is_ready(), "secondary queued");
    print("secondary pending");
}

def click_primary(count: Count) -> int {
    count.value += 1;
    print("primary " + str(count.value));
    if count.value != 2 {
        open_secondary();
    }
    return 1;
}

with entry {
    count = Count();
    action = lambda -> int { return click_primary(count); };
    button = on_press(el().size(180.0, 60.0).center().child(text("Primary window")), action);
    tree = el().w_full().h_full().center().child(button);
    window = NativeWindow.new("primary", 320.0, 220.0, tree).position(90, 90).physical_size(
        320, 220
    ).borderless(True).cpu_first(CpuFirst.Only).on_ready(primary_ready).on_display_close(
        display_closed
    );
    check(stage_configured_window(window), "staged primary window");
    check(wait flow run_configured_window(), "native window loop");
    print("loop returned");
}
