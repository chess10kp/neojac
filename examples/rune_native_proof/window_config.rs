// Append after generated_exports/exports.rs in the staged native crate.
// WindowSpec's state parameter stays concrete. All trees and options are owned.
pub struct NativeWindow(rune::WindowSpec<App>);

impl NativeWindow {
    /// AppSpec requires a static title. Keys are owned and independent of it.
    pub fn new(key: impl Into<String>, width: f32, height: f32, tree: El) -> Self {
        let app = AppSpec::new("Jac/Rune", (width, height), App::default, view_app);
        let state = App {
            tree: Some(tree),
            ..App::default()
        };
        Self(rune::WindowSpec::new(key, app).state(state))
    }

    pub fn key(&self) -> &str {
        &self.0.key
    }
    pub fn options(self, options: WindowOptions) -> Self {
        Self(self.0.options(options))
    }
    pub fn configured_options(self, options: ConfiguredWindowOptions) -> Self {
        Self(self.0.configured_options(options))
    }
    pub fn chrome(self, chrome: Chrome) -> Self {
        Self(self.0.chrome(chrome))
    }
    pub fn titlebar(self, titlebar: Titlebar) -> Self {
        Self(self.0.titlebar(titlebar))
    }
    pub fn srgb_blend(self, enabled: bool) -> Self {
        Self(self.0.srgb_blend(enabled))
    }
    pub fn max_native_materials(self, max: usize) -> Self {
        Self(self.0.max_native_materials(max))
    }
    pub fn reveal_fps(self, fps: f32) -> Self {
        Self(self.0.reveal_fps(fps))
    }
    pub fn ambient_fps(self, fps: f32) -> Self {
        Self(self.0.ambient_fps(fps))
    }
    pub fn frame_latency(self, frames: u32) -> Self {
        Self(self.0.frame_latency(frames))
    }
    pub fn fit_content_height(self) -> Self {
        Self(self.0.fit_content_height())
    }
    pub fn float_on_open(self) -> Self {
        Self(self.0.float_on_open())
    }
    pub fn inactive(self) -> Self {
        Self(self.0.inactive())
    }
    pub fn maximized(self, enabled: bool) -> Self {
        Self(self.0.maximized(enabled))
    }
    pub fn full_screen(self, enabled: bool) -> Self {
        Self(self.0.full_screen(enabled))
    }
    pub fn macos_window(self, options: MacWindowOptions) -> Self {
        Self(self.0.macos_window(options))
    }
    pub fn windows_window(self, options: WindowsWindowOptions) -> Self {
        Self(self.0.windows_window(options))
    }
    pub fn exclude_from_capture(self, enabled: bool) -> Self {
        Self(self.0.exclude_from_capture(enabled))
    }
    pub fn color_scheme(self, scheme: ColorScheme) -> Self {
        Self(self.0.color_scheme(scheme))
    }
    pub fn window_backdrop(self, backdrop: WindowBackdrop) -> Self {
        Self(self.0.window_backdrop(backdrop))
    }
    pub fn modifier_keys(self) -> Self {
        Self(self.0.modifier_keys())
    }
    pub fn media_keys(self) -> Self {
        Self(self.0.media_keys())
    }
    pub fn tab_visits_controls(self, on: bool) -> Self {
        Self(self.0.tab_visits_controls(on))
    }
    pub fn release_gpu_when_closed(self) -> Self {
        Self(self.0.release_gpu_when_closed())
    }
    pub fn gpu_loss_policy(self, policy: GpuLossPolicy) -> Self {
        Self(self.0.gpu_loss_policy(policy))
    }
    pub fn cpu_first(self, mode: CpuFirst) -> Self {
        Self(self.0.cpu_first(mode))
    }
    pub fn resize_sync(self, mode: ResizeSync) -> Self {
        Self(self.0.resize_sync(mode))
    }
    pub fn prewarm_effects(self, effects: PrewarmEffects) -> Self {
        Self(self.0.prewarm_effects(effects))
    }

    // Fields are public on Rune's WindowOptions. Update in place to preserve
    // platform settings from configured_options, unlike a full options reset.
    pub fn position(mut self, x: i32, y: i32) -> Self {
        self.0.options.position = Some((x, y));
        self
    }
    pub fn physical_size(mut self, width: u32, height: u32) -> Self {
        self.0.options.physical_size = Some((width, height));
        self
    }
    pub fn min_size(mut self, width: f32, height: f32) -> Self {
        self.0.options.min_size = Some((width, height));
        self
    }
    pub fn max_size(mut self, width: f32, height: f32) -> Self {
        self.0.options.max_size = Some((width, height));
        self
    }
    pub fn visible(mut self, visible: bool) -> Self {
        self.0.options.visible = visible;
        self
    }
    pub fn resizable(mut self, enabled: bool) -> Self {
        self.0.options.resizable = enabled;
        self
    }
    pub fn transparent(mut self, enabled: bool) -> Self {
        self.0.options.transparent = enabled;
        self
    }
    pub fn borderless(mut self, enabled: bool) -> Self {
        self.0.options.borderless = enabled;
        self
    }
    pub fn always_on_top(mut self, enabled: bool) -> Self {
        self.0.options.always_on_top = enabled;
        self
    }
    pub fn click_through(mut self, enabled: bool) -> Self {
        self.0.options.click_through = enabled;
        self
    }
    pub fn is_visible(&self) -> bool {
        self.0.options.visible
    }
    pub fn is_resizable(&self) -> bool {
        self.0.options.resizable
    }
    pub fn is_transparent(&self) -> bool {
        self.0.options.transparent
    }
    pub fn is_borderless(&self) -> bool {
        self.0.options.borderless
    }
    pub fn is_always_on_top(&self) -> bool {
        self.0.options.always_on_top
    }
    pub fn is_click_through(&self) -> bool {
        self.0.options.click_through
    }
    pub fn has_position(&self, x: i32, y: i32) -> bool {
        self.0.options.position == Some((x, y))
    }
    pub fn has_physical_size(&self, w: u32, h: u32) -> bool {
        self.0.options.physical_size == Some((w, h))
    }
    pub fn has_min_size(&self, w: f32, h: f32) -> bool {
        self.0.options.min_size == Some((w, h))
    }
    pub fn has_max_size(&self, w: f32, h: f32) -> bool {
        self.0.options.max_size == Some((w, h))
    }

    /// Retain the independent child state and expose its routable window handle.
    pub fn add_child(&mut self, child: NativeWindow) -> WindowHandle {
        self.0.app.window(child.0).1
    }
    pub fn boxed(self) -> AnyWindowSpec {
        self.0.boxed()
    }
    /// Call on the UI thread of a running Rune application.
    pub fn open(self) -> WindowHandle {
        rune::open_window(self.0)
    }
}

pub fn default_window_options() -> WindowOptions {
    WindowOptions::default()
}
pub fn default_mac_options() -> MacWindowOptions {
    MacWindowOptions::default()
}
pub fn default_windows_options() -> WindowsWindowOptions {
    WindowsWindowOptions::default()
}
pub fn window_chrome(full_size: bool, drag_regions: bool) -> Chrome {
    Chrome {
        full_size_content: full_size,
        drag_regions,
        traffic_lights: None,
    }
}
pub fn window_effects(all: bool) -> PrewarmEffects {
    all.into()
}
pub fn virtual_display(x: i32, y: i32, width: u32, height: u32, scale: f64) -> Display {
    Display {
        id: None,
        name: None,
        position: (x, y),
        size: (width, height),
        scale,
        primary: true,
    }
}
