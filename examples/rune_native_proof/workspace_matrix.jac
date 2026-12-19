"""Lay out Rune Kit navigation, commands, virtual data views and zoom controls."""
import from desktop {
    El,
    Kit,
    WindowTitlebar,
    TabOrientation,
    TabDragState,
    IconButtonVariant,
    ControlSize,
    RuneKitState,
    KeybindVariant,
    Progress,
    Placement,
    TableColumn,
    TableStyle,
    TreeStyle,
    ScrollBarStyle,
    FoldRow,
    ZoomPan,
    work_tab,
    work_strip,
    work_width,
    work_overflow,
    work_editor,
    work_icon,
    work_segments,
    work_keys,
    work_insets,
    work_recorder,
    work_choice,
    work_layers,
    work_count,
    work_progress,
    work_table,
    work_data,
    work_layout,
    work_review,
    work_tree,
    work_tx,
    work_zoom,
    work_stage,
    work_preview,
    work_canvas,
    work_frame,
    tok_accent,
    text,
    layout_finite,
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
    drag = TabDragState.new();
    check(drag.dragging().is_none(), "drag idle");
    check(drag.hovered().is_none(), "no hover");
    check(drag.incoming_slot().is_none(), "no incoming tab");
    drag.phase();
    check(not drag.torn_out(), "no detached tab");
    drag.cancel();
    check(not drag.handed_off(), "no handoff");
    policy = work_overflow();
    check(policy.tab_width(200.0, 2, 0, 0.0) == 100.0, "equal tab width");
    file = work_tab("notes", "Notes", text("N"), False, True, True, 1);
    log = work_tab("log", "Log", text("L"), False, True, False, 0);
    horizontal = work_layers();
    strip = work_strip(
        TabOrientation.Horizontal,
        file,
        log,
        work_width(),
        policy,
        text("+"),
        Kit.neutral(True),
        horizontal,
    );
    check(work_count(horizontal) == 0, "title bar layers");
    band = WindowTitlebar.from_insets(work_insets()).key("bar").height(46.0).top_padding(
        3.0
    ).leading_padding(4.0).trailing_padding(5.0).gap(2.0).fill(tok_accent(2, True)).leading(
        text("File")
    ).tabs(strip).trailing(text("More"));
    check(finite(band.build(Kit.neutral(True))), "tabbed titlebar");
    tabs_layer = work_layers();
    edit = work_editor(work_tab("notes", "Notes", text("N"), False, True, False, 0), text("Notes"));
    errors = work_tab("errors", "Errors", text("!"), False, True, False, 0);
    check(
        finite(
            work_strip(
                TabOrientation.Vertical,
                edit,
                errors,
                work_width(),
                work_overflow(),
                text("+"),
                Kit.neutral(False),
                tabs_layer,
            ),
        ),
        "vertical tabs",
    );
    check(work_count(tabs_layer) == 0, "no floating drag");
    print("Rune workspace tabs passed");

    modes = work_segments().label("Mode").width(work_width()).fit().segment_state(
        0, RuneKitState.Focus
    ).trailing(1, text("2")).help(0, "Show files").shortcut(0, "Ctrl+1").description(
        1, "Previous edits"
    ).controls(0, "files").as_tabs();
    check(finite(modes.build(Kit.neutral(True))), "segmented modes");
    check(
        finite(
            work_icon().variant(IconButtonVariant.Ghost).control_size(ControlSize.Regular).state(
                RuneKitState.Hover
            ).disabled(False).expanded(False).label("Close").help("Close document").shortcut(
                "Ctrl+W"
            ).build(Kit.neutral(True)),
        ),
        "close button",
    );
    check(
        finite(work_keys().variant(KeybindVariant.Ghost).keep_case().build(Kit.neutral(False))),
        "keyboard shortcut",
    );
    check(
        finite(
            Progress.new(work_progress()).label("Indexing").show_value().build(Kit.neutral(True))
        ),
        "index progress",
    );
    check(
        finite(
            work_recorder().label("Search").allow_unmodified().width(180.0).disabled(False).build(
                Kit.neutral(False)
            ),
        ),
        "shortcut recorder",
    );
    options = work_layers();
    combo = work_choice().label("Filter").placeholder("Choose").search_placeholder(
        "Find status"
    ).search_label("Status").empty_message("No results").width(160.0).max_height(90.0).placement(
        Placement.Bottom
    ).trigger(text("Status")).disabled(False).animate_filtering(True);
    check(finite(combo.build(Kit.neutral(True), options)), "filter field");
    check(work_count(options) == 0, "filter starts closed");
    print("Rune workspace commands passed");

    rows = work_data();
    grid = work_table().column(
        TableColumn.new("name", "Name").width(100.0).sortable().resizable(True)
    ).column(TableColumn.new("state", "State").flex(1.0)).zebra(True).stick_bottom(
        False
    ).cursor_outline(True).scroll_wide(True).virtual_columns(True).frozen_columns(
        1
    ).virtual_overscan(32.0, 12.0).style(TableStyle.from_kit(Kit.neutral(True))).name("Files");
    check(work_layout(grid.build(rows, Kit.neutral(True)), rows), "virtual table");
    headers = work_data();
    check(
        work_layout(
            work_table().column(TableColumn.new("name", "Name")).header(headers, Kit.neutral(True)),
            headers,
        ),
        "table header",
    );
    nodes = work_data();
    tree = work_tree().name("Documents").right_to_left(False).scroll_bar(True).scroll_bar_styled(
        ScrollBarStyle.neutral(False)
    ).style(TreeStyle.from_kit(Kit.neutral(False)));
    check(work_layout(tree.build(nodes, Kit.neutral(False)), nodes), "expanded tree");
    changes = work_data();
    review = work_review().key("review").fold_row(FoldRow.Summary).scroll_bar(
        True
    ).scroll_bar_styled(ScrollBarStyle.neutral(True));
    check(work_layout(review.build(changes, Kit.neutral(True)), changes), "file diff");
    print("Rune workspace data views passed");

    zoom = ZoomPan.new();
    check(zoom.fitted(), "initial fit");
    check(not zoom.panning(), "initial pan");
    canvas = work_canvas(text("Plan")).key("canvas").label("Diagram").padding(4.0).min_scale(
        0.1
    ).max_scale(4.0).grows(True);
    check(finite(work_frame(canvas, zoom)), "diagram");
    check(zoom.scale() > 0.0, "visible scale");
    zoom.zoom_by(2.0, work_tx());
    check(not zoom.fitted(), "manual zoom");
    zoom.fit(work_tx());
    check(zoom.fitted(), "restore automatic fit");
    image = work_zoom();
    check(not image.zoomed(), "preview fit");
    stage = work_stage(text("Image")).grows(True).labels("Enlarge", "Shrink", "Reset", "Zoom");
    check(finite(work_preview(stage, image)), "image stage");
    image.zoom_by(2.0, work_tx());
    check(image.zoomed(), "zoom in");
    image.reset(work_tx());
    check(not image.zoomed(), "reset preview");
    print("Rune workspace zoom passed");
}
