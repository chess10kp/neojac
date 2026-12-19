"""Verify owned close guards and lifecycle notifications on a real window."""
import sys;
import from desktop {
    NativeLifecycleWindow,
    CpuFirst,
    el,
    text,
    lifecycle_confirm_close,
    stage_lifecycle_window,
    run_lifecycle_window,
}

def check(ok: bool, label: str) {
    if not ok {
        raise RuntimeError(label);
    }
}

def ready -> int {
    print("ready");
    return 0;
}

def closed -> int {
    print("closed");
    return 0;
}

def quitting -> int {
    print("quitting");
    return 0;
}

def display_closed -> int {
    print("display closed");
    return 0;
}

def confirm -> int {
    print("confirmed");
    return 0;
}

def defer_close -> bool {
    print("close deferred");
    return False;
}

def allow_close -> bool {
    print("close allowed");
    return True;
}

with entry {
    allow = len(sys.argv) > 1 and sys.argv[1] == "--allow";
    title = "Jac/Rune guard defer";
    if allow {
        title = "Jac/Rune guard allow";
    }
    button = lifecycle_confirm_close(
        el().size(180.0, 60.0).center().child(text("Confirm close")), confirm
    );
    tree = el().w_full().h_full().center().child(button);
    window = NativeLifecycleWindow.new("close-lifecycle", title, 520.0, 440.0, tree).cpu_first(
        CpuFirst.Only
    );
    if allow {
        window = window.on_close_request(allow_close);
    } else {
        window = window.on_close_request(defer_close);
    }
    window = window.on_close(closed).on_quit(quitting).on_ready(ready).on_display_close(
        display_closed
    );
    check(stage_lifecycle_window(window), "staged native window");
    check(wait flow run_lifecycle_window(), "native window loop");
    check(not run_lifecycle_window(), "staged window consumed");
    print("loop returned");
}
