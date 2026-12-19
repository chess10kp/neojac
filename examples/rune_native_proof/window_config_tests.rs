// Compile alongside generated_exports/exports.rs and window_config.rs.
#[cfg(test)]
mod window_config_tests {
    use super::*;
    use std::rc::Rc;

    fn retained(key: &str) -> (NativeWindow, std::rc::Weak<()>) {
        let marker = Rc::new(());
        let observer = Rc::downgrade(&marker);
        let button = on_press(el().key("action"), move || Rc::strong_count(&marker) as i64);
        (NativeWindow::new(key, 320.0, 240.0, button), observer)
    }

    #[test]
    fn child_ownership_survives_erasure_and_ends_with_parent() {
        let (mut parent, primary) = retained("doc-日");
        let (child, secondary) = retained("search");
        let handle = parent.add_child(child);
        assert_eq!(handle.key(), "search");
        assert!(!handle.is_ready());
        handle.hide();
        handle.open();
        handle.close();
        assert!(handle.scale().is_none());
        assert!(handle.placement().is_none());
        assert_eq!(
            handle.set_click_through(true).unwrap_err(),
            "window is closed"
        );
        assert!(
            handle
                .surface_stats()
                .summary()
                .contains("totals 0 presents")
        );
        let erased = parent.boxed();
        assert_eq!(erased.key(), "doc-日");
        assert!(primary.upgrade().is_some() && secondary.upgrade().is_some());
        drop(erased);
        assert!(primary.upgrade().is_none() && secondary.upgrade().is_none());
        assert_eq!(handle.key(), "search");
    }

    #[test]
    fn launcher_overlay_and_position_follow_rune_options() {
        let panel = NativeWindow::new("launcher", 440.0, 240.0, text("Launch"))
            .configured_options(WindowOptions::launcher_panel());
        assert!(!panel.is_visible() && !panel.is_resizable());
        assert!(panel.is_transparent() && panel.is_borderless() && panel.has_min_size(0.0, 0.0));
        let display = virtual_display(-1920, 120, 1920, 1080, 2.0);
        let overlay = panel.options(WindowOptions::overlay(&display));
        assert!(overlay.has_position(-1920, 120) && overlay.has_physical_size(1920, 1080));
        assert!(overlay.is_always_on_top() && overlay.is_click_through() && overlay.is_visible());
        let adjusted = overlay
            .position(0, -40)
            .physical_size(640, 480)
            .min_size(120.0, 80.0)
            .max_size(900.0, 600.0)
            .visible(false)
            .resizable(true)
            .transparent(false)
            .borderless(false)
            .always_on_top(false)
            .click_through(false);
        assert_eq!(adjusted.0.options.position, Some((0, -40)));
        assert_eq!(adjusted.0.options.physical_size, Some((640, 480)));
        assert_eq!(adjusted.0.options.min_size, Some((120.0, 80.0)));
        assert_eq!(adjusted.0.options.max_size, Some((900.0, 600.0)));
        assert!(!adjusted.is_always_on_top() && !adjusted.is_click_through());
        assert!(!adjusted.is_visible() && adjusted.is_resizable());
        assert!(!adjusted.is_transparent() && !adjusted.is_borderless());
        let reset =
            adjusted.configured_options(default_window_options().macos(default_mac_options()));
        assert!(reset.is_visible() && reset.0.options.physical_size.is_none());
        assert_eq!(reset.key(), "launcher");
    }

    #[test]
    fn independent_window_configuration_keeps_the_owned_tree() {
        let (window, marker) = retained("primary");
        let bar = Titlebar::new(36.0)
            .traffic_lights(12.0, 10.0)
            .controls(false);
        assert_eq!(bar.traffic_lights_origin(), Some((12.0, 10.0)));
        assert!(!bar.has_controls());
        assert_eq!(window_chrome(true, false).titlebar_inset(), 67.0);
        assert_eq!(window_chrome(false, true).titlebar_inset(), 0.0);
        let configured = window
            .chrome(window_chrome(true, true))
            .titlebar(bar)
            .srgb_blend(true)
            .max_native_materials(4)
            .reveal_fps(30.0)
            .ambient_fps(60.0)
            .frame_latency(1)
            .fit_content_height()
            .float_on_open()
            .inactive()
            .maximized(false)
            .full_screen(false)
            .macos_window(default_mac_options().shadow(true).corner_radius(8.0))
            .windows_window(
                default_windows_options()
                    .no_activate(false)
                    .tool_window(true),
            )
            .exclude_from_capture(false)
            .color_scheme(ColorScheme::Dark)
            .window_backdrop(WindowBackdrop::Mica)
            .modifier_keys()
            .media_keys()
            .tab_visits_controls(true)
            .release_gpu_when_closed()
            .gpu_loss_policy(GpuLossPolicy::Recover)
            .cpu_first(CpuFirst::Only)
            .resize_sync(ResizeSync::Auto)
            .prewarm_effects(window_effects(false));
        assert_eq!(configured.key(), "primary");
        assert!(marker.upgrade().is_some());
        drop(configured);
        assert!(marker.upgrade().is_none());
    }
}
