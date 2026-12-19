"""Configure an overlay and queue app requests against an owned window."""

import from rune_api { Text }
import from rune_api.native {
    NativeWindow,
    NativeOverlay,
    Availability,
    ColorScheme,
    KeyPolicy,
    OverlayInput,
    OverlaySupport,
    OverlayLevel,
    ScreenEdge,
    WindowBackdrop,
    overlay_display,
    overlay_rect,
    overlay_fullscreen,
    retire_window,
}

def check(ok: bool, label: str);

with entry {
    window = NativeWindow.new("editor", 800.0, 600.0, Text("Editor"));
    app = window.app_handle();
    check(not app.is_visible(), "headless startup");
    check(app.window_error().is_none(), "no startup failure");
    app.wake();
    app.open();
    app.set_position(-75, 120);
    app.place(overlay_display(False), overlay_rect(10.0, 20.0, 400.0, 200.0));
    app.show();
    app.focus();
    app.activate("");
    app.set_color_scheme(ColorScheme.Dark);
    app.set_dock_icon(True);
    app.replace_text("Saved");
    app.minimize();
    app.hide();
    app.close();
    check(not app.is_visible(), "unlaunched window");
    print("app requests passed");

    panel = NativeOverlay.new(300.0, 80.0);
    check(panel.has_size(300.0, 80.0), "initial extent");
    check(not panel.follows_pointer(), "fixed position");
    check(not panel.under_pointer(), "primary display");
    check(not panel.key_policy().takes_keys(), "disabled keys");
    check(panel.input_mode() == OverlayInput.Legacy, "default input");
    check(panel.overlay_level() == OverlayLevel.Status, "default level");
    check(not panel.has_placement(overlay_fullscreen()), "no full screen request");
    expanded = panel.display(overlay_display(True)).placement(overlay_fullscreen());
    check(expanded.has_placement(overlay_fullscreen()), "full display");
    box = expanded.placement(overlay_rect(10.0, 20.0, 300.0, 80.0));
    check(not box.has_placement(overlay_fullscreen()), "replace placement");
    styled = box.input(OverlayInput.Regions).keys(KeyPolicy.OnDemand).level(
        OverlayLevel.AboveStatus
    ).follow_pointer(True).prewarm(True);
    config = styled.srgb_blend(True).reveal_fps(
        30.0
    ).modifier_keys().media_keys().animate_reveal().fit_content_height().min_size(
        120.0, 40.0
    ).max_size(400.0, 200.0).release_gpu_when_hidden().frame_latency(1).window_backdrop(
        WindowBackdrop.Blur
    );
    check(config.under_pointer(), "hit display retained");
    check(config.follows_pointer(), "follow enabled");
    check(config.key_policy().takes_keys(), "explicit keyboard policy");
    check(config.input_mode() == OverlayInput.Regions, "regional input");
    check(config.overlay_level() == OverlayLevel.AboveStatus, "above status");
    check(config.has_placement(overlay_rect(10.0, 20.0, 300.0, 80.0)), "rect retained");
    print("overlay settings passed");

    overlay = window.add_overlay(config, Text("Saving"));
    check(overlay.availability() == Availability.Unknown, "deferred availability");
    check(overlay.capture_exclusion() == OverlaySupport.Unknown, "no native capture setting");
    check(overlay.window_number().is_none(), "no window number");
    check(overlay.surface_description().is_none(), "no native surface");
    check(overlay.failure().is_none(), "no early failure");
    overlay.set_input(OverlayInput.All);
    overlay.set_follow_pointer(False);
    overlay.refollow_pointer();
    overlay.set_display(overlay_display(False));
    overlay.set_placement(overlay_fullscreen());
    overlay.clear_placement();
    overlay.set_edge(ScreenEdge.Top);
    overlay.place(ScreenEdge.Bottom, 5.0);
    overlay.resize(350.0, 100.0);
    overlay.show();
    overlay.request_keys();
    overlay.release_keys();
    overlay.set_window_backdrop(WindowBackdrop.Mica);
    overlay.set_exclude_from_capture(True);
    overlay.set_xwayland_input(False);
    overlay.fade_in(100);
    overlay.replace_text("Ready");
    overlay.fade_out(150);
    overlay.hide();
    check(overlay.availability() == Availability.Unknown, "requests queued");
    check("totals 0 presents" in str(overlay.surface_stats().summary()), "no native presents");
    erased = window.boxed();
    check(erased.key() == "editor", "owner retained");
    check(app.window_error().is_none(), "requests have not run");
    app.quit();
    retire_window(erased);
    check(overlay.availability() == Availability.Unavailable, "owner released");
    print("overlay requests passed");
}
