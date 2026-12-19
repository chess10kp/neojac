
// Capture an owned context with no references back into the scratch runtime.
pub fn tx_view() -> Cx<i64> {
    type Capture = std::cell::RefCell<Option<Cx<i64>>>;
    fn view(slot: &Capture, cx: &mut Cx<Capture>) -> El {
        slot.replace(Some(cx.retype()));
        text("snapshot")
    }
    let mut engine = Runtime::new(Capture::default(), view, (320., 120.), Env::new(true, 1.));
    engine.set_system_increased_contrast(true);
    engine.set_system_reduced_motion(true);
    engine.set_system_scroll_bars(ScrollBars::Always);
    engine.set_renderer_kind(RendererKind::Cpu);
    engine.frame(0.);
    engine.state.take().expect("view captured")
}

// Dropping this transaction discards every request, including clipboard writes.
pub fn tx_empty() -> Tx { Tx::default() }
pub fn tx_delay() -> std::time::Duration { std::time::Duration::from_millis(32) }
pub fn tx_font() -> rune::TextStyle { rune::TextStyle::new(13., 450.) }
pub fn tx_limit() -> Option<f32> { Some(260.) }
pub fn tx_side() -> rune::Side { rune::Side::Top }
pub fn tx_cursor() -> rune::Cursor { rune::Cursor::Pointer }
pub fn tx_spring() -> rune::Spring { rune::Spring::new(0.25, 0.) }
pub fn tx_pulse() -> rune::Haptic { rune::Haptic::Selection }
pub fn tx_range() -> std::ops::Range<usize> { 1..3 }
pub fn tx_key() -> rune::KeyEvent {
    rune::KeyEvent {
        key: rune::Key::Text("q".into()),
        mods: rune::Mods::default(),
    }
}
pub fn tx_no_file() -> Option<std::path::PathBuf> { None }
pub fn tx_font_mode() -> rune::text::FontSmoothing { Default::default() }
