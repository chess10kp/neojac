
// Concrete inputs for APIs whose generic, borrowed or optional values cannot
// be directly constructed by this Jac fixture. Keep borrowed rows inside Rust.
pub fn model_tree() -> rune_kit::TreeModel<i64> {
    let mut tree = rune_kit::TreeModel::new();
    assert!(tree.insert_branch(None, "src", 0));
    assert!(tree.insert(Some("src"), "a", 1));
    assert!(tree.insert(Some("src"), "b", 2));
    assert!(tree.insert(None, "readme", 3));
    tree
}

pub fn model_filter(tree: &mut rune_kit::TreeModel<i64>) {
    tree.filter(|&value| value == 2);
}

pub fn model_row(tree: &rune_kit::TreeModel<i64>, item: TreeItem, style: TreeStyle) -> El {
    let (_, row) = tree.row(1).expect("second visible row");
    assert_eq!(row.id, "b");
    item.build(&Kit::neutral(true), &row, &style)
}

pub fn model_combo() -> ComboboxState {
    let mut state = ComboboxState::default();
    let _ = state.step(rune_kit::ComboboxEvent::Toggle { current: Some("two") });
    state
}

pub fn model_recorder() -> ShortcutRecorderState {
    ShortcutRecorderState::new(None)
}
