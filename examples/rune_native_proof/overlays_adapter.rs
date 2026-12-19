
// Keep the owned layer vector visible across calls to Rune Kit's mutable
// builders. A layout snapshot leaves the vector intact for Jac assertions.
pub fn kit_layers() -> Vec<El> {
    Vec::new()
}

pub fn kit_layer_count(layers: &Vec<El>) -> i64 {
    layers.len() as i64
}

pub fn kit_scene(trigger: El, layers: &Vec<El>) -> El {
    col().w_full().h_full().child(trigger).children(layers.clone())
}

// Rust specializes the option slice and the popup's state type. All the
// configuration and calls to build the controls run in the Jac program.
pub fn kit_select(key: impl Into<String>) -> rune_kit::Select {
    rune_kit::Select::new(key, &["Review", "Run", "Stop"])
}

pub fn kit_picker(item: rune_kit::PopupItem) -> rune_kit::PopupList<i64> {
    rune_kit::PopupList::new("commands", "editor").item(item)
}

pub fn kit_first() -> Option<usize> {
    Some(0)
}

pub fn kit_start() -> rune::Align {
    rune::Align::Start
}
