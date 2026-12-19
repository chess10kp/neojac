"""Direct state calls on concrete Rune Kit models, using the staged model adapter."""

import from desktop {
    El,
    Kit,
    TreeItem,
    TreeStyle,
    FileTree,
    TableColumn,
    TableState,
    TableStyle,
    RuneKitCell,
    SortDir,
    FileDiff,
    RuneKitSide,
    DiffOptions,
    layout_finite,
    text,
    tok_accent,
    model_tree,
    model_filter,
    model_row,
    model_combo,
    model_recorder,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

def finite(tree: El) -> bool {
    return layout_finite(tree.key("switch"));
}

with entry {
    tree = model_tree().multi_select(True);
    tree.set_right_to_left(True);
    check(tree.len() == 4, "four nodes");
    check(tree.contains("b"), "second child");
    check(tree.has_children("src"), "children");
    check(tree.parent("src").is_none(), "root parent");
    check(tree.depth("b").is_some(), "child depth");
    check(tree.visible_len() == 2, "closed tree");
    check(tree.visible_row("b").is_none(), "hidden child");
    tree.set_branch("readme", True);
    check(tree.is_branch("readme"), "empty branch");
    tree.toggle("src");
    check(tree.is_expanded("src"), "toggle open");
    tree.set_expanded("src", False);
    check(not tree.is_expanded("src"), "close");
    tree.expand_all();
    check(tree.visible_len() == 4, "open all");
    tree.collapse_all();
    check(tree.visible_id(2).is_none(), "closed rows");
    tree.expand_to("b");
    check(tree.visible_row("b").is_some(), "reveal child");
    tree.select("src");
    check(tree.cursor().is_some(), "selected cursor");
    tree.select_range("b");
    check(tree.is_selected("a"), "range middle");
    tree.set_selected("a", False);
    check(not tree.is_selected("a"), "remove one");
    check(tree.is_selected("b"), "retain other");
    tree.clear_selection();
    check(not tree.is_selected("b"), "clear");
    model_filter(tree);
    check(tree.is_filtering(), "filter active");
    check(tree.visible_len() == 2, "match and ancestor");
    check(tree.is_match("b"), "matched");
    check(not tree.is_match("src"), "ancestor");
    item = TreeItem.new("b").highlight("b").label_color(tok_accent(0, True)).icon_color(
        tok_accent(1, True)
    ).changes(2, 1).dot(tok_accent(2, True)).badge("2").trailing(text("end"));
    style = TreeStyle.from_kit(Kit.neutral(True)).hover(tok_accent(1, True)).gap(4.0).radius(
        3.0
    ).fade_long_labels(12.0).chevron_only_folders(True).chevron_colors(
        tok_accent(1, True), tok_accent(2, True)
    ).chevron_nudge(1.0).guides_on_hover(0.5);
    check(finite(model_row(tree, item, style)), "filtered tree layout");
    tree.clear_filter();
    check(not tree.is_filtering(), "filter cleared");
    tree.clear();
    check(tree.is_empty(), "empty tree");
    FileTree.new().key("files").compact_folders(True).dirs_first(True);
    print("Rune tree checks passed");
    column = TableColumn.new("age", "Age").width(80.0);
    check(column.id() == "age", "column id");
    check(column.title() == "Age", "column title");
    check(column.fixed_width().is_some(), "explicit width");
    check(column.flex_weight().is_none(), "no flex");
    check(finite(column.size_el(text("20"), column.fixed_width())), "column layout");
    table = TableState.new();
    check(table.sort().is_none(), "initial sort");
    table.set_sort("age", SortDir.Ascending);
    check(table.next_sort("age") == SortDir.Descending, "reverse sort");
    check(table.next_sort("name") == SortDir.Ascending, "other sort");
    check(table.cursor().is_none(), "initial cursor");
    table.select("b");
    check(table.cursor().is_some(), "selected cursor");
    check(table.dragged_column().is_none(), "no drag");
    check(table.laid_out_width("age").is_none(), "no layout");
    table.set_column_width("age", 80.0);
    check(table.column_width("age").is_some(), "saved width");
    table.reset_column_width("age");
    check(table.column_width("age").is_none(), "reset width");
    TableStyle.from_kit(Kit.neutral(True));
    RuneKitCell.text("age").mono().muted().color(tok_accent(1, True));
    RuneKitCell.el(text("20"));
    print("Rune table checks passed");
    whitespace = FileDiff.from_texts_with(
        "tabs.rs", "old", " old ", DiffOptions.new().context(0).ignore_edge_whitespace(True)
    );
    check(whitespace.additions() == 0, "ignore whitespace");
    change = FileDiff.from_texts("notes.rs", "old", "new");
    check(change.path() == "notes.rs", "file path");
    check(change.language().is_some(), "Rust file");
    check(len(str(change.patch())) > 0, "patch text");
    check(change.additions() == 1, "line added");
    check(change.deletions() == 1, "line removed");
    check(change.expandable(), "full text");
    check(change.sole_side().is_none(), "both sides");
    check(change.text(RuneKitSide.Old).is_some(), "old text");
    check(change.side_text_line(RuneKitSide.New, 1).is_some(), "new text");
    check(change.side_text_line(RuneKitSide.New, 2).is_none(), "missing line");
    change.fold(0);
    FileDiff.from_texts_with_context("added.rs", "", "body", 1);
    print("Rune diff checks passed");
    combo = model_combo();
    check(combo.is_open(), "combo opened");
    check(combo.active().is_some(), "combo highlighted");
    combo.close();
    check(not combo.is_open(), "combo closed");
    check(combo.active().is_none(), "highlight cleared");
    recorder = model_recorder();
    check(recorder.shortcut().is_none(), "empty shortcut");
    recorder.begin();
    check(recorder.is_recording(), "capture");
    check(recorder.error().is_none(), "no error");
    check(recorder.refused().is_none(), "no refusal");
    recorder.cancel();
    check(not recorder.is_recording(), "cancel");
    recorder.mark_unregistered();
    print("Rune input state checks passed");
}
