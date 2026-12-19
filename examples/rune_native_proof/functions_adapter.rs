
// Re-export upstream functions under distinct names so Jac can call them
// directly alongside the proof host's compatibility functions.
pub use rune::auto_grow as native_auto_grow;
pub use rune::canvas as native_canvas;
pub use rune::col as native_col;
pub use rune::commit_generation as native_commit_generation;
pub use rune::el::el as native_el;
pub use rune::hairline as native_hairline;
pub use rune::is_headless as native_is_headless;
pub use rune::popup_menu_supported as native_popup_menu_supported;
pub use rune::quitting as native_quitting;
pub use rune::row as native_row;
pub use rune::rule as native_rule;
pub use rune::spacer as native_spacer;
pub use rune::el::text as native_text;
pub use rune::text_input as native_text_input;
pub use rune::thread_cpu_ns as native_thread_cpu_ns;
pub use rune_kit::body_text as native_body_text;
pub use rune_kit::natural_cmp as native_natural_cmp;
pub use rune_kit::overlay_text as native_overlay_text;

pub fn function_kit() -> Kit {
    Kit::neutral(true)
}

pub fn function_shape() -> rune::Shape {
    rune::Shape::new()
}

pub fn function_ordering_is_less(ordering: std::cmp::Ordering) -> bool {
    ordering == std::cmp::Ordering::Less
}

pub fn function_edit() -> rune::TextEdit {
    rune::TextEdit::new("first\nsecond")
}

pub fn function_text_style() -> rune::TextStyle {
    rune::TextStyle::new(14., 450.)
}
