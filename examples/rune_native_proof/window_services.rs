// Append after generated_exports/exports.rs and window_config.rs. Keep the
// generic state type and all Send closures on the Rust side.
pub struct NativeAppHandle(rune::AppHandle<App>);
pub struct NativeOverlay(rune::ConfiguredOverlay<App>);
pub struct NativeOverlayHandle(rune::OverlayHandle<App>);

impl NativeWindow {
    pub fn app_handle(&self) -> NativeAppHandle {
        NativeAppHandle(self.0.app.handle())
    }

    pub fn add_overlay(&mut self, config: NativeOverlay, tree: El) -> NativeOverlayHandle {
        let state = App {
            tree: Some(tree),
            ..App::default()
        };
        NativeOverlayHandle(self.0.app.overlay(config.0, state))
    }
}

impl NativeAppHandle {
    pub fn wake(&self) {
        self.0.wake();
    }
    pub fn open(&self) {
        self.0.open();
    }
    pub fn show(&self) {
        self.0.show();
    }
    pub fn hide(&self) {
        self.0.hide();
    }
    pub fn focus(&self) {
        self.0.focus();
    }
    pub fn set_position(&self, x: i32, y: i32) {
        self.0.set_position((x, y));
    }
    pub fn place(&self, display: DisplayTarget, placement: OverlayPlacement) {
        self.0.place(display, placement);
    }
    pub fn activate(&self, token: &str) {
        self.0.activate(token);
    }
    pub fn close(&self) {
        self.0.close();
    }
    pub fn minimize(&self) {
        self.0.minimize();
    }
    pub fn quit(&self) {
        self.0.quit();
    }
    pub fn set_dock_icon(&self, enabled: bool) {
        self.0.set_dock_icon(enabled);
    }
    pub fn set_color_scheme(&self, scheme: ColorScheme) {
        self.0.set_color_scheme(scheme);
    }
    pub fn is_visible(&self) -> bool {
        self.0.is_visible()
    }
    pub fn window_error(&self) -> Option<String> {
        self.0.window_error()
    }

    /// Enqueue an owned string. Construct the new tree on Rune's UI thread.
    pub fn replace_text(&self, value: &str) {
        let value = value.to_owned();
        self.0
            .update(move |state, _| state.tree = Some(text(value)));
    }
}

pub fn overlay_display(under_pointer: bool) -> DisplayTarget {
    if under_pointer {
        DisplayTarget::UnderPointer
    } else {
        DisplayTarget::Primary
    }
}

pub fn overlay_rect(x: f32, y: f32, width: f32, height: f32) -> OverlayPlacement {
    OverlayPlacement::Rect {
        x,
        y,
        width,
        height,
    }
}

pub fn overlay_fullscreen() -> OverlayPlacement {
    OverlayPlacement::FullScreen
}

impl NativeOverlay {
    pub fn new(width: f32, height: f32) -> Self {
        Self(
            rune::OverlaySpec::new("Jac/Rune overlay", (width, height), view_app)
                .options(OverlayOptions::default()),
        )
    }
    pub fn display(mut self, display: DisplayTarget) -> Self {
        self.0.options.display = display;
        self
    }
    pub fn placement(mut self, placement: OverlayPlacement) -> Self {
        self.0.options.placement = Some(placement);
        self
    }
    pub fn input(mut self, mode: OverlayInput) -> Self {
        self.0.options.input = mode;
        self
    }
    pub fn keys(mut self, policy: KeyPolicy) -> Self {
        self.0.options.keys = policy;
        self
    }
    pub fn level(mut self, level: OverlayLevel) -> Self {
        self.0.options.level = level;
        self
    }
    pub fn follow_pointer(mut self, enabled: bool) -> Self {
        self.0.options.follow_pointer = enabled;
        self
    }
    pub fn prewarm(mut self, enabled: bool) -> Self {
        self.0.options.prewarm = enabled;
        self
    }
    pub fn has_size(&self, width: f32, height: f32) -> bool {
        self.0.spec.size == (width, height)
    }
    pub fn has_placement(&self, placement: OverlayPlacement) -> bool {
        self.0.options.placement == Some(placement)
    }
    pub fn follows_pointer(&self) -> bool {
        self.0.options.follow_pointer
    }
    pub fn under_pointer(&self) -> bool {
        matches!(self.0.options.display, DisplayTarget::UnderPointer)
    }
    pub fn key_policy(&self) -> KeyPolicy {
        self.0.options.keys
    }
    pub fn input_mode(&self) -> OverlayInput {
        self.0.options.input
    }
    pub fn overlay_level(&self) -> OverlayLevel {
        self.0.options.level
    }
    pub fn srgb_blend(self, enabled: bool) -> Self {
        Self(self.0.srgb_blend(enabled))
    }
    pub fn reveal_fps(self, fps: f32) -> Self {
        Self(self.0.reveal_fps(fps))
    }
    pub fn modifier_keys(self) -> Self {
        Self(self.0.modifier_keys())
    }
    pub fn media_keys(self) -> Self {
        Self(self.0.media_keys())
    }
    pub fn animate_reveal(self) -> Self {
        Self(self.0.animate_reveal())
    }
    pub fn fit_content_height(self) -> Self {
        Self(self.0.fit_content_height())
    }
    pub fn min_size(self, width: f32, height: f32) -> Self {
        Self(self.0.min_size((width, height)))
    }
    pub fn max_size(self, width: f32, height: f32) -> Self {
        Self(self.0.max_size((width, height)))
    }
    pub fn release_gpu_when_hidden(self) -> Self {
        Self(self.0.release_gpu_when_hidden())
    }
    pub fn frame_latency(self, frames: u32) -> Self {
        Self(self.0.frame_latency(frames))
    }
    pub fn window_backdrop(self, backdrop: WindowBackdrop) -> Self {
        Self(self.0.window_backdrop(backdrop))
    }
}

impl NativeOverlayHandle {
    pub fn set_input(&self, mode: OverlayInput) {
        self.0.set_input(mode);
    }
    pub fn set_follow_pointer(&self, enabled: bool) {
        self.0.set_follow_pointer(enabled);
    }
    pub fn refollow_pointer(&self) {
        self.0.refollow_pointer();
    }
    pub fn set_display(&self, display: DisplayTarget) {
        self.0.set_display(display);
    }
    pub fn set_placement(&self, placement: OverlayPlacement) {
        self.0.set_placement(Some(placement));
    }
    pub fn clear_placement(&self) {
        self.0.set_placement(None);
    }
    pub fn request_keys(&self) {
        self.0.request_keys();
    }
    pub fn release_keys(&self) {
        self.0.release_keys();
    }
    pub fn set_edge(&self, edge: ScreenEdge) {
        self.0.set_edge(edge);
    }
    pub fn place(&self, edge: ScreenEdge, margin: f32) {
        self.0.place(edge, margin);
    }
    pub fn resize(&self, width: f32, height: f32) {
        self.0.resize((width, height));
    }
    pub fn show(&self) {
        self.0.show();
    }
    pub fn hide(&self) {
        self.0.hide();
    }
    pub fn fade_in(&self, millis: u32) {
        self.0
            .fade_in(std::time::Duration::from_millis(millis.into()));
    }
    pub fn fade_out(&self, millis: u32) {
        self.0
            .fade_out(std::time::Duration::from_millis(millis.into()));
    }
    pub fn set_window_backdrop(&self, value: WindowBackdrop) {
        self.0.set_window_backdrop(value);
    }
    pub fn set_exclude_from_capture(&self, enabled: bool) {
        self.0.set_exclude_from_capture(enabled);
    }
    pub fn set_xwayland_input(&self, enabled: bool) {
        self.0.set_xwayland_input(enabled);
    }
    pub fn window_number(&self) -> Option<u32> {
        self.0.window_number()
    }
    pub fn availability(&self) -> Availability {
        self.0.availability()
    }
    pub fn capture_exclusion(&self) -> OverlaySupport {
        self.0.capture_exclusion()
    }
    pub fn capabilities(&self) -> OverlayCapabilities {
        self.0.capabilities()
    }
    pub fn failure(&self) -> Option<String> {
        self.0.failure()
    }
    pub fn surface_description(&self) -> Option<String> {
        self.0.surface_description()
    }
    pub fn surface_stats(&self) -> SurfaceStats {
        self.0.surface_stats()
    }
    pub fn replace_text(&self, value: &str) {
        let value = value.to_owned();
        self.0
            .update(move |state, _| state.tree = Some(text(value)));
    }
}

/// Synchronously relinquish an unlaunched window, including its overlay trees.
pub fn retire_window(spec: AnyWindowSpec) {
    drop(spec);
}
