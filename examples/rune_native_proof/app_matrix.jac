"""Configure typed applications and retire prelaunch handles without opening a native window."""

import from desktop {
    FontSmoothing,
    GpuBackend,
    settings_memory_policy,
    ContentSizing,
    PointerInput,
    RuneEnv,
    Titlebar,
    WindowOptions,
    ColorScheme,
    WindowBackdrop,
    ResizeSync,
    GpuLossPolicy,
    CpuFirst,
    OverlayInput,
    OverlaySupport,
    Availability,
    ScreenEdge,
    RendererKind,
    MacColorSpace,
    settings_app,
    settings_state,
    settings_spec,
    settings_playground,
    settings_menu_item,
    settings_args,
    settings_prewarm,
    settings_menu,
    settings_menu_unsupported,
    settings_runtime_configured,
    settings_handle_dormant,
    settings_full_screen,
    settings_shortcut,
    settings_no_menu_errors,
    settings_no_shortcut_errors,
    settings_invalid_scheme,
    settings_window,
    settings_overlay,
    settings_handle,
    settings_attach,
    settings_retire,
    settings_key,
    settings_chrome,
    settings_pc,
    settings_mac,
    settings_options,
    settings_duration,
    settings_placement,
    settings_display,
    settings_align,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

def unexpected_close -> None {
    raise RuntimeError("display close ran without a displayed window");
}

with entry {
    panel = settings_window().state(settings_state(3)).options(
        settings_options()
    ).configured_options(WindowOptions.launcher_panel()).chrome(settings_chrome()).titlebar(
        Titlebar.new(36.0)
    ).srgb_blend(True).max_native_materials(4).reveal_fps(24.0).ambient_fps(30.0).frame_latency(
        1
    ).fit_content_height().float_on_open().inactive().maximized(False).full_screen(
        False
    ).macos_window(settings_mac()).windows_window(settings_pc()).exclude_from_capture(
        True
    ).color_scheme(ColorScheme.Light).window_backdrop(
        WindowBackdrop.Blur
    ).modifier_keys().media_keys().tab_visits_controls(
        True
    ).release_gpu_when_closed().gpu_loss_policy(GpuLossPolicy.Recover).cpu_first(
        CpuFirst.Only
    ).resize_sync(ResizeSync.Auto);
    check(str(settings_key(panel.boxed())) == "panel", "window key retained");
    print("Rune window builders passed");
    app = settings_app().new(settings_spec()).window_options(settings_options()).configured_options(
        WindowOptions.launcher_panel()
    ).chrome(settings_chrome()).titlebar(Titlebar.new(28.0)).srgb_blend(True).max_native_materials(
        4
    ).reveal_fps(24.0).ambient_fps(30.0).frame_latency(
        1
    ).fit_content_height().float_on_open().open_inactive().maximized(False).full_screen(
        False
    ).macos_window(settings_mac()).windows_window(settings_pc()).exclude_from_capture(
        True
    ).color_scheme(ColorScheme.Dark).window_backdrop(
        WindowBackdrop.Mica
    ).modifier_keys().media_keys().tab_visits_controls(
        True
    ).windowless().keep_running().release_gpu_when_closed().gpu_loss_policy(
        GpuLossPolicy.Recover
    ).cpu_first(CpuFirst.Only).resize_sync(
        ResizeSync.Auto
    ).accessory().standard_menus().full_viewport().web_document().gpu_backend(
        GpuBackend.Wgpu
    ).gpu_memory_policy(settings_memory_policy()).trim_heap_at_rest(True).menu_item(
        settings_menu_item()
    ).args(settings_args()).canvas_id("settings").prewarm_effects(
        settings_prewarm()
    ).allow_unmodified_shortcuts().on_display_close(unexpected_close).playground(
        settings_playground()
    );
    check(settings_handle_dormant(app.handle()), "fresh app handle dormant");
    check(
        settings_runtime_configured(
            settings_app().emoji_family("  Jac Emoji  ").font_smoothing(
                FontSmoothing.Off
            ).max_native_materials(4).headless_runtime((240.0, 160.0), RuneEnv.new(False, 1.0)),
        ),
        "headless runtime carries app settings",
    );
    handle = settings_handle(app);
    check(not handle.is_visible(), "headless startup");
    check(handle.window_error().is_none(), "no window errors");
    check(settings_no_menu_errors(handle.take_menu_errors()), "no queued menu errors");
    check(settings_no_shortcut_errors(handle.take_shortcut_errors()), "no shortcut errors");
    check(handle.shortcut_owner(settings_shortcut()).is_none(), "unregistered shortcut");
    check(settings_invalid_scheme(handle.register_url_scheme("bad://")), "invalid scheme rejected");
    handle.set_position((16, 24));
    handle.place(settings_display(), settings_full_screen());
    check(
        settings_menu_unsupported(
            handle.set_menu(
                settings_menu(
                    settings_menu_item().id("divider").menu("Tools").after("about").key_equivalent(
                        settings_shortcut()
                    ).keys_first().enabled(False).checked(False).alternate().dock(),
                ),
            ),
        ),
        "native menu reports unsupported on this Linux profile",
    );
    handle.wake();
    handle.activate("");
    handle.open();
    handle.show();
    handle.focus();
    handle.set_color_scheme(ColorScheme.Light);
    handle.set_dock_icon(True);
    handle.minimize();
    handle.hide();
    handle.close();
    check(not handle.is_visible(), "no platform launch");
    print("Rune app builders passed");
    spec = settings_overlay().srgb_blend(True).max_native_materials(2).reveal_fps(
        30.0
    ).modifier_keys().media_keys().animate_reveal().fit_content_height().release_gpu_when_hidden().release_gpu_after(
        settings_duration()
    ).macos_level(1).macos_color_space(MacColorSpace.Srgb).window_backdrop(
        WindowBackdrop.Blur
    ).frame_latency(2).renderer(RendererKind.Cpu).font_smoothing(FontSmoothing.Off).sizing(
        ContentSizing.FitWidth
    ).min_size((120.0, 24.0)).max_size((360.0, 120.0));
    overlay = settings_attach(app, spec);
    check(overlay.availability() == Availability.Unknown, "deferred availability");
    check(overlay.capture_exclusion() == OverlaySupport.Unknown, "deferred exclusion");
    check(overlay.window_number().is_none(), "no window number");
    check(overlay.surface_description().is_none(), "no surface");
    check(overlay.failure().is_none(), "no failure");
    check(overlay.screen_to_local((100, 100)).is_none(), "no native coordinates before show");
    overlay.send_pointer(PointerInput.move_to(16.0, 8.0));
    overlay.send_pointer(PointerInput.wheel_lines(16.0, 8.0, 0.0, 1.0));
    overlay.send_pointer(PointerInput.wheel_points(16.0, 8.0, 0.0, 12.0));
    overlay.resize((260.0, 60.0));
    overlay.set_macos_level(1);
    overlay.set_input(OverlayInput.All);
    overlay.set_follow_pointer(False);
    overlay.refollow_pointer();
    overlay.set_display(settings_display());
    overlay.set_placement(settings_placement());
    overlay.set_edge(ScreenEdge.Top);
    overlay.place(ScreenEdge.Bottom, 5.0);
    overlay.set_align(settings_align(), 2.0);
    overlay.show();
    overlay.request_keys();
    overlay.release_keys();
    overlay.set_window_backdrop(WindowBackdrop.Mica);
    overlay.set_exclude_from_capture(True);
    overlay.set_xwayland_input(False);
    overlay.fade_in(settings_duration());
    overlay.fade_out(settings_duration());
    overlay.hide();
    overlay.capabilities();
    overlay.surface_stats();
    check(overlay.availability() == Availability.Unknown, "queued requests");
    handle.relaunch();
    handle.quit();
    settings_retire(app);
    check(overlay.availability() == Availability.Unavailable, "owner retired");
    print("Rune overlay handles passed");
}
