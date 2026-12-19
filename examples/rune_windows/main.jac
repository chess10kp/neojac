"""Build two owned trees, attach one as a secondary window and check its configuration."""

import from rune_api { Text }
import from rune_api.native {
    NativeWindow,
    WindowOptions,
    Titlebar,
    WindowBackdrop,
    ColorScheme,
    MacColorSpace,
    CpuFirst,
    ResizeSync,
    GpuLossPolicy,
    Taskbar,
    TaskbarProgress,
    default_window_options,
    default_mac_options,
    default_windows_options,
    window_chrome,
    window_effects,
    virtual_display,
}

def check(ok: bool, label: str);

with entry {
    bar = Titlebar.new(36.0).traffic_lights(12.0, 10.0).controls(False);
    check(bar.height() == 36.0, "titlebar height");
    check(not bar.has_controls(), "custom controls");
    check(Titlebar.new(28.0).has_controls(), "default controls");
    check(window_chrome(True, False).titlebar_inset() == 67.0, "full content inset");
    check(window_chrome(False, True).titlebar_inset() == 0.0, "standard inset");
    check(window_effects(True).contains(window_effects(False)), "empty subset");
    check(window_effects(True).without(window_effects(True)).is_empty(), "pipeline subtraction");
    check(not window_effects(True).is_empty(), "prewarm all");
    check(WindowBackdrop.Blur.is_active(), "active material request");
    print("window chrome passed");

    panel = NativeWindow.new("launcher", 440.0, 240.0, Text("Launch"));
    check(panel.is_visible(), "visible default");
    check(panel.is_resizable(), "resizable default");
    hidden = panel.configured_options(WindowOptions.launcher_panel());
    check(not hidden.is_visible(), "hidden launcher");
    check(not hidden.is_resizable(), "fixed launcher");
    check(hidden.is_borderless(), "launcher frame");
    check(hidden.is_transparent(), "launcher transparency");
    check(hidden.has_min_size(0.0, 0.0), "launcher minimum");
    display = virtual_display(-1920, 120, 1920, 1080, 2.0);
    overlay = hidden.options(WindowOptions.overlay(display));
    check(overlay.is_visible(), "visible overlay");
    check(overlay.is_always_on_top(), "overlay level");
    check(overlay.is_click_through(), "overlay input");
    check(overlay.has_position(-1920, 120), "physical origin");
    check(overlay.has_physical_size(1920, 1080), "physical extent");
    resized = overlay.position(0, -40).physical_size(640, 480).min_size(120.0, 80.0).max_size(
        900.0, 600.0
    );
    check(resized.has_position(0, -40), "updated position");
    check(resized.has_physical_size(640, 480), "updated size");
    check(resized.has_min_size(120.0, 80.0), "minimum");
    check(resized.has_max_size(900.0, 600.0), "maximum");
    normal = resized.visible(False).resizable(True).transparent(False).borderless(
        False
    ).always_on_top(False).click_through(False);
    check(not normal.is_always_on_top(), "lowered");
    check(not normal.is_click_through(), "interactive");
    check(not normal.is_visible(), "hidden");
    check(normal.is_resizable(), "resize enabled");
    check(not normal.is_transparent(), "opaque");
    check(not normal.is_borderless(), "decorated");
    print("window options passed");

    mac = default_mac_options().nonactivating_panel(False).shadow(True).level(
        1
    ).collection_behavior(0).exclude_from_capture(False).corner_radius(
        8.0
    ).corner_curve_circular().accepts_first_mouse(True).title_from_file(False).document_edited(
        False
    ).show_title(True).color_space(MacColorSpace.Srgb);
    win = default_windows_options().no_activate(False).tool_window(True).undecorated_shadow(
        True
    ).exclude_from_capture(False);
    custom = normal.configured_options(default_window_options().macos(mac)).windows_window(win);
    check(custom.is_visible(), "configuration replaces options");
    check(not custom.has_physical_size(640, 480), "old extent cleared");
    child = custom.fit_content_height().float_on_open().inactive().maximized(False).full_screen(
        False
    ).visible(False);
    primary = NativeWindow.new("notes-日", 800.0, 600.0, Text("Notes"));
    native = primary.configured_options(
        default_window_options().windows(default_windows_options())
    ).macos_window(default_mac_options());
    frame = native.chrome(window_chrome(True, True)).titlebar(bar).srgb_blend(
        True
    ).max_native_materials(4).reveal_fps(30.0).ambient_fps(60.0).frame_latency(1);
    themed = frame.color_scheme(ColorScheme.Dark).window_backdrop(
        WindowBackdrop.Mica
    ).exclude_from_capture(False);
    input_window = themed.modifier_keys().media_keys().tab_visits_controls(True);
    main_window = input_window.release_gpu_when_closed().gpu_loss_policy(
        GpuLossPolicy.Recover
    ).cpu_first(CpuFirst.Only).resize_sync(ResizeSync.Auto).prewarm_effects(window_effects(False));
    check(main_window.key() == "notes-日", "window identity");
    handle = main_window.add_child(child);
    check(handle.key() == "launcher", "child identity");
    check(not handle.is_ready(), "premature native creation");
    badge = Taskbar.new().progress(TaskbarProgress.Busy).badge(12, "12 updates");
    check(badge.count() == 12, "badge count");
    handle.set_taskbar(badge);
    handle.flash(False);
    handle.set_always_on_top(False);
    handle.set_exclude_from_capture(False);
    handle.set_color_scheme(ColorScheme.Light);
    handle.set_window_backdrop(WindowBackdrop.Blur);
    handle.center();
    handle.set_visible(False);
    handle.show();
    handle.hide();
    handle.hide_now();
    handle.open();
    handle.focus();
    handle.close();
    check(not handle.is_ready(), "requests must wait for startup");
    check("totals 0 presents" in str(handle.surface_stats().summary()), "no native frames yet");
    erased = main_window.boxed();
    check(erased.key() == "notes-日", "erased identity");
    check(handle.key() == "launcher", "retained identity");
    print("window handles passed");
}
