
// Specialize state, callback and slice arguments inside Rust. Each control
// returned here is owned. No borrowed editor, table row or callback crosses
// the language boundary.
// TabItem and TabStrip carry a lifetime even for static titles. Expose
// owned items and finish the borrowed builders within the same Rust call.
pub struct WorkspaceTab(rune_kit::shell::TabItem<'static, i64>);

pub fn work_tab(id: impl Into<String>, title: impl Into<String>, avatar: El,
                pinned: bool, closable: bool, marked: bool, pulse: u32) -> WorkspaceTab {
    WorkspaceTab(rune_kit::shell::TabItem::new(id.into(), title.into())
        .avatar(avatar).pinned(pinned).closable(closable).marked(marked).pulse(pulse))
}

pub fn work_editor(tab: WorkspaceTab, field: El) -> WorkspaceTab {
    WorkspaceTab(tab.0.editor(field))
}

pub fn work_strip(orientation: TabOrientation, first: WorkspaceTab, second: WorkspaceTab,
                  width: Option<f32>, overflow: TabOverflow, trailing: El,
                  kit: &Kit, layers: &mut Vec<El>) -> El {
    rune_kit::TabStrip::new("documents", orientation)
        .tabs([first.0, second.0]).viewport_width(width).overflow(overflow)
        .gap(2.).row_height(28.).select_on_drag_start(true)
        .reorder_spring(rune::Spring::new(0.25, 0.)).trailing_action(trailing)
        .trailing_width(20.).hover_none(false).close_tab_stop(true)
        .words(TabWords::default()).label("Documents").build_layered(kit, layers)
}

pub fn work_layers() -> Vec<El> { Vec::new() }
pub fn work_count(layers: &Vec<El>) -> i64 { layers.len() as i64 }
pub fn work_width() -> Option<f32> { Some(200.) }
pub fn work_overflow() -> TabOverflow { TabOverflow::HORIZONTAL_DEFAULT }
pub fn work_insets() -> ChromeInsets { ChromeInsets::default() }
pub fn work_icon() -> IconButton { IconButton::new(Kit::neutral(true).glyph.close) }
pub fn work_segments() -> SegmentedControl {
    SegmentedControl::new(&["Files", "History"], Some(0))
}
pub fn work_keys() -> RuneKitKeybind { RuneKitKeybind::new(&["Ctrl", "K"]) }
pub fn work_progress() -> Option<f32> { Some(0.75) }

pub fn work_recorder() -> rune_kit::ShortcutRecorder<ShortcutRecorderState> {
    rune_kit::ShortcutRecorder::new("bind", &ShortcutRecorderState::new(None), |s| s)
}

pub fn work_choice() -> rune_kit::Combobox<ComboboxState> {
    rune_kit::Combobox::new(
        "filter",
        &ComboboxState::default(),
        &[ComboboxOption::new("all", "All"), ComboboxOption::new("open", "Open")],
        |s| s,
    )
}

// Virtual table rows, tree rows and diff hunks read the runtime's concrete
// state while laying out. Keep that state type through the entire frame.
pub struct WorkspaceData {
    table: TableState,
    nodes: rune_kit::TreeModel<String>,
    diff: DiffState,
    frame: Option<El>,
}

pub fn work_data() -> WorkspaceData {
    let mut nodes = rune_kit::TreeModel::new();
    assert!(nodes.insert_branch(None, "docs", "Docs".to_owned()));
    assert!(nodes.insert(Some("docs"), "plan", "Plan".to_owned()));
    nodes.expand_all();
    WorkspaceData {
        table: TableState::new(),
        nodes,
        diff: DiffState::new(vec![FileDiff::from_texts("notes", "first\n", "second\n")]),
        frame: None,
    }
}

pub fn work_layout(root: El, mut data: WorkspaceData) -> bool {
    data.frame = Some(root.key("layout").w_full().h_full());
    let mut rt = Runtime::new(data, |s, _| s.frame.clone().unwrap(),
                              (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    rt.find("layout").is_some_and(|(x, y)| x.is_finite() && y.is_finite())
}

pub fn work_table() -> rune_kit::Table<WorkspaceData> {
    rune_kit::Table::<WorkspaceData>::new(
        |s| &s.table, |s| &mut s.table, |_| 2, |_, i| ["a", "b"][i].into(),
    ).cell(|_, i, column| RuneKitCell::text(format!("{column} {i}")))
}

pub fn work_tree() -> rune_kit::Tree<WorkspaceData, String> {
    rune_kit::Tree::new(|s: &WorkspaceData| &s.nodes, |s| &mut s.nodes, String::as_str)
}

pub fn work_review() -> rune_kit::diff::DiffView<WorkspaceData> {
    rune_kit::diff::DiffView::new(|s: &WorkspaceData| &s.diff, |s| &mut s.diff)
}

pub fn work_tx() -> Tx { Tx::default() }
pub fn work_zoom() -> StageZoom { StageZoom::default() }
pub fn work_canvas(content: El) -> rune_kit::Canvas<ZoomPan> {
    rune_kit::Canvas::new(|s| s, [400., 300.], content)
}

// Keep fixed-size coordinate arrays in Rust until the binding supports them.
pub fn work_frame(canvas: rune_kit::Canvas<ZoomPan>, zoom: &ZoomPan) -> El {
    canvas.build(zoom, [200., 150.])
}

pub fn work_stage(content: El) -> rune_kit::Stage<StageZoom> {
    rune_kit::Stage::new(|s| s, [300., 200.], content)
}

pub fn work_preview(stage: rune_kit::Stage<StageZoom>, zoom: &StageZoom) -> El {
    stage.build(zoom, &Kit::neutral(true), [200., 150.])
}
