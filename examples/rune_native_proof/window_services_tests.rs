#[cfg(test)]
mod service_tests {
    use super::*;
    use std::rc::Rc;

    fn owner() -> NativeWindow {
        NativeWindow::new("editor", 800., 600., text("Editor"))
    }

    #[test]
    fn overlay_options_keep_placement_and_input() {
        let config = NativeOverlay::new(300., 80.);
        assert!(config.has_size(300., 80.));
        assert!(!config.follows_pointer());
        assert!(!config.under_pointer());
        assert!(!config.key_policy().takes_keys());
        assert_eq!(config.input_mode(), OverlayInput::Legacy);
        assert_eq!(config.overlay_level(), OverlayLevel::Status);
        let full = config.placement(overlay_fullscreen());
        assert!(full.has_placement(overlay_fullscreen()));
        let specific = full
            .placement(overlay_rect(-40., 20., 300., 80.))
            .display(overlay_display(true))
            .follow_pointer(true)
            .keys(KeyPolicy::OnDemand)
            .input(OverlayInput::Regions)
            .level(OverlayLevel::AboveStatus)
            .prewarm(true)
            .fit_content_height()
            .min_size(120., 40.)
            .max_size(400., 200.)
            .release_gpu_when_hidden();
        assert_eq!(
            specific.0.options.placement,
            Some(OverlayPlacement::Rect {
                x: -40.,
                y: 20.,
                width: 300.,
                height: 80.,
            })
        );
        assert!(specific.0.options.prewarm);
        assert!(specific.key_policy().takes_keys());
        assert!(specific.under_pointer() && specific.follows_pointer());
        assert_eq!(specific.input_mode(), OverlayInput::Regions);
        assert_eq!(specific.overlay_level(), OverlayLevel::AboveStatus);
    }

    #[test]
    fn handles_do_not_retain_overlay_callbacks() {
        let mut main = owner();
        let marker = Rc::new(());
        let observer = Rc::downgrade(&marker);
        let tree = on_press(el().key("action"), move || Rc::strong_count(&marker) as i64);
        let overlay = main.add_overlay(NativeOverlay::new(180., 40.), tree);
        let app = main.app_handle();
        assert!(!app.is_visible() && app.window_error().is_none());
        assert_eq!(overlay.availability(), Availability::Unknown);
        assert_eq!(overlay.capture_exclusion(), OverlaySupport::Unknown);
        assert_eq!(overlay.capabilities(), OverlayCapabilities::default());
        assert!(overlay.surface_description().is_none());
        assert!(overlay.window_number().is_none());
        assert!(overlay.failure().is_none());
        overlay.show();
        overlay.request_keys();
        overlay.release_keys();
        overlay.resize(320., 60.);
        overlay.replace_text("Ready");
        overlay.hide();
        app.open();
        app.replace_text("Saved");
        app.close();
        assert!(observer.upgrade().is_some());
        let erased = main.boxed();
        assert!(observer.upgrade().is_some());
        retire_window(erased);
        assert!(observer.upgrade().is_none());
        assert_eq!(overlay.availability(), Availability::Unavailable);
        assert!(!app.is_visible());
        assert!(
            overlay
                .surface_stats()
                .summary()
                .contains("totals 0 presents")
        );
    }

    #[test]
    fn service_requests_may_be_sent_without_the_ui_tree() {
        let mut main = owner();
        let app = main.app_handle();
        let overlay = main.add_overlay(NativeOverlay::new(100., 40.), text("Start"));
        std::thread::spawn(move || {
            app.wake();
            app.show();
            app.set_position(-180, 90);
            app.place(overlay_display(false), overlay_fullscreen());
            app.replace_text("Worker update");
            overlay.set_display(overlay_display(false));
            overlay.set_placement(overlay_rect(10., 20., 100., 40.));
            overlay.replace_text("Background");
            assert!(overlay.failure().is_none());
        })
        .join()
        .unwrap();
        assert_eq!(main.key(), "editor");
        assert!(!main.app_handle().is_visible());
    }
}
