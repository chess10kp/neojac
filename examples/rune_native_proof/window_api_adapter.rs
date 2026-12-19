// Return the exact owned types so the calls in the Jac fixture go to Rune.
#[derive(Default)]
pub struct WindowApiState {
    count: i64,
}

fn window_api_view(state: &WindowApiState, _: &mut Cx<WindowApiState>) -> El {
    text(state.count.to_string())
}

pub fn window_api_spec() -> AppSpec<WindowApiState> {
    AppSpec::new(
        "Jac window API",
        (420., 320.),
        WindowApiState::default,
        window_api_view,
    )
}

pub fn window_api_app() -> rune::App<WindowApiState> {
    rune::App::new(window_api_spec())
}

pub fn window_api_window() -> rune::WindowSpec<WindowApiState> {
    rune::WindowSpec::new("seed", window_api_spec())
}

pub fn window_api_playground() -> rune::Playground<WindowApiState> {
    rune::Playground::new()
}

pub fn window_api_smoothing() -> rune::FontSmoothing {
    rune::FontSmoothing::Windfoil
}

pub fn window_api_prewarm() -> rune::PrewarmEffects {
    true.into()
}

pub fn window_api_shortcut() -> Option<rune::Shortcut> {
    None
}

pub fn window_api_key(window: AnyWindowSpec) -> String {
    window.key().to_owned()
}

pub fn window_api_handle() -> WindowHandle {
    let mut parent = window_api_app();
    parent.window(window_api_window()).1
}
