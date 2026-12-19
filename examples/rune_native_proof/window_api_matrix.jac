"""Verify additional direct Rune calls on concrete typed WindowSpecs."""
import from desktop {
    Taskbar,
    TaskbarProgress,
    window_api_spec,
    window_api_app,
    window_api_window,
    window_api_playground,
    window_api_smoothing,
    window_api_prewarm,
    window_api_shortcut,
    window_api_key,
    window_api_handle,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

def unreachable_close -> None {
    raise RuntimeError("an unlaunched window closed its native display");
}

with entry {
    preview = window_api_playground().new().bar(False).enabled(False).shortcut(
        window_api_shortcut()
    );
    print("Rune playground configured");
    first = window_api_window().new("new-window", window_api_spec()).font_smoothing(
        window_api_smoothing()
    ).prewarm_effects(window_api_prewarm()).playground(preview).on_display_close(unreachable_close);
    check(str(window_api_key(first.boxed())) == "new-window", "constructed window key");
    print("Rune window configured");
    second = window_api_window().from_app("converted-日", window_api_app());
    check(str(window_api_key(second.boxed())) == "converted-日", "converted window key");
    print("Rune window converted");
    unbound = window_api_handle();
    check(unbound.scale().is_none(), "unbound device scale");
    check(unbound.window_number().is_none(), "unbound platform window number");
    check(unbound.placement().is_none(), "unbound placement");
    print("Rune unbound handles checked");
    taskbar = Taskbar.new().progress(TaskbarProgress.Busy);
    check(taskbar.shown_progress() == TaskbarProgress.Busy, "configured progress");
    print("Rune window API builders passed");
}
