
// The scalar App::init specialization is interpreted as a Jac constructor.
// Use the same concrete owned state throughout the fixture's related builders.
#[derive(Default)]
pub struct SettingsState {
    count: i64,
}

fn settings_view(state: &SettingsState, _: &mut Cx<SettingsState>) -> El {
    text(state.count.to_string()).key("app-setting")
}

pub fn settings_spec() -> AppSpec<SettingsState> {
    AppSpec::new("Jac settings", (420., 320.), SettingsState::default, settings_view)
}

pub fn settings_state(count: i64) -> SettingsState {
    SettingsState { count }
}

pub fn settings_app() -> rune::App<SettingsState> {
    rune::App::new(settings_spec())
}

pub fn settings_window() -> rune::WindowSpec<SettingsState> {
    rune::WindowSpec::new("panel", settings_spec())
}

pub fn settings_overlay() -> rune::ConfiguredOverlay<SettingsState> {
    rune::OverlaySpec::new("Popover", (320., 60.), settings_view)
        .options(OverlayOptions::default())
}

pub fn settings_attach(
    app: &mut rune::App<SettingsState>,
    overlay: rune::ConfiguredOverlay<SettingsState>,
) -> rune::OverlayHandle<SettingsState> {
    app.overlay(overlay, SettingsState::default())
}

pub fn settings_handle(app: &rune::App<SettingsState>) -> rune::AppHandle<SettingsState> {
    app.handle()
}

pub fn settings_retire(app: rune::App<SettingsState>) {
    drop(app);
}

pub fn settings_key(window: AnyWindowSpec) -> String {
    window.key().to_owned()
}

pub fn settings_chrome() -> Chrome {
    Chrome { full_size_content: true, drag_regions: false, traffic_lights: None }
}

pub fn settings_pc() -> WindowsWindowOptions { WindowsWindowOptions::default() }
pub fn settings_mac() -> MacWindowOptions { MacWindowOptions::default() }
pub fn settings_options() -> WindowOptions { WindowOptions::default() }
pub fn settings_duration() -> std::time::Duration { std::time::Duration::from_millis(100) }
pub fn settings_placement() -> Option<OverlayPlacement> { Some(OverlayPlacement::FullScreen) }
pub fn settings_display() -> DisplayTarget { DisplayTarget::Primary }
pub fn settings_align() -> rune::Align { rune::Align::Center }

pub use rune::{FontSmoothing, GpuBackend};

pub fn settings_playground() -> rune::Playground<SettingsState> {
    rune::Playground::new().enabled(false)
}

pub fn settings_menu_item() -> rune::MenuItem<SettingsState> {
    rune::MenuItem::separator()
}

pub fn settings_runtime_configured(mut runtime: Runtime<SettingsState>) -> bool {
    runtime.frame(0.);
    runtime.font_smoothing() == FontSmoothing::Off
        && runtime.max_native_materials() == 4
        && runtime.emoji_family() == Some("Jac Emoji")
        && runtime.find("app-setting").is_some()
}

pub fn settings_handle_dormant(handle: rune::AppHandle<SettingsState>) -> bool {
    !handle.is_visible() && handle.window_error().is_none()
}

pub fn settings_full_screen() -> OverlayPlacement {
    OverlayPlacement::FullScreen
}

pub fn settings_shortcut() -> rune::Shortcut {
    "ctrl+shift+f8".parse().expect("fixed fixture shortcut")
}

pub fn settings_no_menu_errors(errors: Vec<rune::MenuError>) -> bool {
    errors.is_empty()
}

pub fn settings_no_shortcut_errors(errors: Vec<rune::ShortcutError>) -> bool {
    errors.is_empty()
}

pub fn settings_invalid_scheme(answer: rune::RegisterUrlScheme) -> bool {
    let mut answer = std::pin::pin!(answer);
    let mut context = std::task::Context::from_waker(std::task::Waker::noop());
    matches!(
        std::future::Future::poll(answer.as_mut(), &mut context),
        std::task::Poll::Ready(Err(rune::UrlSchemeError::Invalid))
    )
}

pub fn settings_memory_policy() -> rune::GpuMemoryPolicy {
    rune::GpuMemoryPolicy::MemoryUsage
}

pub struct SettingsArgs(Vec<String>);

impl IntoIterator for SettingsArgs {
    type Item = String;
    type IntoIter = std::vec::IntoIter<String>;

    fn into_iter(self) -> Self::IntoIter {
        self.0.into_iter()
    }
}

pub fn settings_args() -> SettingsArgs {
    SettingsArgs(Vec::new())
}

pub fn settings_prewarm() -> rune::PrewarmEffects {
    rune::PrewarmEffects::BACKDROP_BLUR
}

pub struct SettingsMenu(Vec<rune::MenuItem<SettingsState>>);

impl IntoIterator for SettingsMenu {
    type Item = rune::MenuItem<SettingsState>;
    type IntoIter = std::vec::IntoIter<Self::Item>;

    fn into_iter(self) -> Self::IntoIter {
        self.0.into_iter()
    }
}

pub fn settings_menu(item: rune::MenuItem<SettingsState>) -> SettingsMenu {
    SettingsMenu(vec![item])
}

pub fn settings_menu_unsupported(result: Result<(), rune::MenuError>) -> bool {
    result == Err(rune::MenuError::Unsupported)
}
