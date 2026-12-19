
// Construct a concrete Runtime without lending its state or view callbacks to Jac.
pub fn direct_runtime() -> rune::Runtime<i64> {
    fn view(count: &i64, _: &mut Cx<i64>) -> El {
        el()
            .key("box")
            .w_full()
            .h_full()
            .label("Increment")
            .child(text(count.to_string()).key("counter"))
            .on_press::<i64>(|value| *value += 1)
    }
    Runtime::new(0, view, (360., 180.), Env::new(true, 1.5))
}

pub fn runtime_presses(engine: &rune::Runtime<i64>) -> i64 {
    engine.state
}

pub fn runtime_key() -> rune::KeyEvent {
    rune::KeyEvent {
        key: rune::Key::Text("x".into()),
        mods: rune::Mods::default(),
    }
}

pub fn runtime_middle() -> rune::PointerButton {
    rune::PointerButton::Middle
}

pub fn runtime_window_settings() -> rune::WindowManagerState {
    rune::WindowManagerState::default().with_decoration_mode(rune::DecorationMode::Client)
}

pub fn runtime_insets() -> rune::ChromeInsets {
    let mut insets = rune::ChromeInsets::default();
    insets.leading = 5.;
    insets.trailing = 8.;
    insets.height = 24.;
    insets
}

pub fn runtime_insets_match(insets: rune::ChromeInsets) -> bool {
    insets == runtime_insets()
}

pub fn runtime_smoothing() -> rune::FontSmoothing { rune::FontSmoothing::Off }

pub fn runtime_smoothing_matches(mode: rune::FontSmoothing) -> bool {
    mode == runtime_smoothing()
}

pub fn runtime_viewport() -> (f32, f32) { (300., 200.) }
pub fn runtime_viewport_matches(size: (f32, f32)) -> bool { size == runtime_viewport() }
pub fn runtime_accent() -> rune::SystemAccent {
    rune::SystemAccent::new(rune::tok::accent(1, true), rune::tok::accent(2, true))
}
pub fn runtime_empty_requests(requests: Vec<String>) -> bool { requests.is_empty() }

pub fn runtime_gesture_target() -> rune::Runtime<i64> {
    fn view(count: &i64, cx: &mut Cx<i64>) -> El {
        let configured = cx.chrome_insets() == runtime_insets()
            && cx.decoration_mode() == rune::DecorationMode::Client
            && cx.accent() == runtime_accent().accent(true)
            && cx.system_contrast() == runtime_contrast();
        el()
            .key(if configured { "configured" } else { "gesture" })
            .w_full().h_full()
            .cursor(rune::Cursor::Pointer)
            .child(text(count.to_string()))
            .on_wheel::<i64>(|count, event, _| {
                *count += i64::from(event.dy == 3.);
                true
            })
            .on_magnify::<i64>(|count, event, _| {
                *count += if event.delta == 0.125 { 10 } else { 0 };
                true
            })
            .on_rotate::<i64>(|count, event, _| {
                *count += if event.degrees == 15. { 100 } else { 0 };
                true
            })
            .on_paste_content::<i64>(|count, content, _| {
                if content.text() == "plain input" && !content.is_rich() {
                    *count += 10000;
                }
                if content.text() == "rich input" && content.html() == Some("<b>rich input</b>") {
                    *count += 20000;
                }
            })
            .on_drop_files::<i64>(|count, paths, _| {
                if paths == [std::path::PathBuf::from("fixture.txt")] {
                    *count += 1000;
                }
            })
    }
    Runtime::new(0, view, (360., 180.), Env::new(true, 1.5))
}

pub fn runtime_wheel_event() -> rune::WheelEvent {
    rune::WheelEvent::new(0., 3.).at(80., 60.)
}

pub fn runtime_magnify_event() -> rune::MagnifyEvent {
    rune::MagnifyEvent::new(0.125).at(80., 60.)
}

pub fn runtime_rotate_event() -> rune::RotateEvent {
    rune::RotateEvent::new(15.).at(80., 60.)
}

pub fn runtime_files() -> Vec<std::path::PathBuf> {
    vec![std::path::PathBuf::from("fixture.txt")]
}

pub fn runtime_point() -> Option<(f32, f32)> { Some((80., 60.)) }
pub fn runtime_cursor_matches(cursor: rune::Cursor) -> bool { cursor == rune::Cursor::Pointer }

pub fn runtime_contrast() -> Option<rune::SystemContrast> {
    let light = rune::Color::WHITE;
    let dark = rune::Color::BLACK;
    Some(rune::SystemContrast {
        window: dark, text: light, highlight: light, highlight_text: dark,
        disabled: light, button: dark, button_text: light, link: light,
    })
}

pub fn runtime_clipboard_content() -> rune::ClipboardContent {
    rune::ClipboardContent::new("rich input").with_html("<b>rich input</b>")
}

const INSPECTION_PATH: &str = "/tmp/rune-runtime-inspection.txt";
const SECOND_PATH: &str = "/tmp/rune-runtime-second.txt";

pub fn runtime_inspection_target() -> rune::Runtime<i64> {
    fn view(_state: &i64, cx: &mut Cx<i64>) -> El {
        let locales = if cx.system_languages() == ["ja-JP", "en-US"] {
            text("Configured languages").key("preferred-languages")
        } else {
            text("Default languages")
        };
        el()
            .key("inspection")
            .label("Inspection action")
            .w_full().h_full()
            .system_material(rune::SystemMaterial::Popover)
            .child(locales)
            .on_press_tx::<i64>(|count, tx| {
                if *count == 0 {
                    *count = 1;
                    tx.haptic(rune::Haptic::Selection);
                    tx.reveal_path(INSPECTION_PATH).expect("fixed fixture path");
                    tx.open_file::<i64>(rune::FileDialogOptions::default(), |count, result, _| {
                        if result.ok().flatten().as_deref() == Some(std::path::Path::new(INSPECTION_PATH)) {
                            *count = 10;
                        }
                    });
                } else if *count == 10 {
                    tx.open_files::<i64>(rune::FileDialogOptions::default(), |count, result, _| {
                        if result.ok().flatten() == runtime_answer_files() {
                            *count = 100;
                        }
                    });
                }
            })
    }
    let mut runtime = Runtime::new(0, view, (360., 180.), Env::new(true, 1.));
    runtime.set_languages(["ja-JP", "en-US"]);
    runtime
}

pub fn runtime_optional_string(value: &str) -> Option<&str> {
    (!value.is_empty()).then_some(value)
}

pub fn runtime_emoji_matches(value: Option<&str>) -> bool { value == Some("Jac Emoji") }
pub fn runtime_click_action() -> rune::accesskit::Action { rune::accesskit::Action::Click }
pub fn runtime_no_a11y_data() -> Option<rune::accesskit::ActionData> { None }

pub fn runtime_tree_has_label(tree: rune::accesskit::TreeUpdate) -> bool {
    tree.nodes.iter().any(|(_, node)| node.label() == Some("Inspection action"))
}

pub fn runtime_display_json(value: impl std::fmt::Display) -> String { value.to_string() }

pub fn runtime_elements_show_target(elements: Vec<rune::ElementInfo>) -> bool {
    elements.iter().any(|el| {
        el.key.as_deref() == Some("inspection") && el.label.as_deref() == Some("Inspection action")
            && el.rect[2] == 360. && el.rect[3] == 180.
    })
}

pub fn runtime_motion_buffer() -> Vec<rune::MotionElement> { Vec::new() }

pub fn runtime_motion_matches(elements: &Vec<rune::MotionElement>) -> bool {
    elements.first().is_some_and(|el| el.id.0 != 0 && el.rect == [0., 0., 360., 180.])
}

pub fn runtime_material_matches(engine: &rune::Runtime<i64>) -> bool {
    let draws = engine.system_materials();
    draws.len() == 1 && draws[0].material == rune::SystemMaterial::Popover
        && draws[0].rect == [0., 0., 360., 180.]
}

pub fn runtime_selection_haptic(events: Vec<rune::Haptic>) -> bool { events == [rune::Haptic::Selection] }
pub fn runtime_empty_haptics(events: Vec<rune::Haptic>) -> bool { events.is_empty() }

pub fn runtime_revealed_path(requests: Vec<rune::PathRequest>) -> bool {
    requests.len() == 1 && requests[0].path == std::path::Path::new(INSPECTION_PATH)
        && requests[0].action == rune::PathAction::Reveal
}
pub fn runtime_empty_path_requests(requests: Vec<rune::PathRequest>) -> bool { requests.is_empty() }

pub fn runtime_answer_file() -> Option<std::path::PathBuf> { Some(INSPECTION_PATH.into()) }
pub fn runtime_answer_files() -> Option<Vec<std::path::PathBuf>> {
    Some(vec![INSPECTION_PATH.into(), SECOND_PATH.into()])
}
pub fn runtime_dialog_ok(result: Result<(), rune::FileDialogError>) -> bool { result.is_ok() }
pub fn runtime_no_popup(result: Result<(), rune::PopupMenuError>) -> bool {
    result == Err(rune::PopupMenuError::NotOpen)
}
