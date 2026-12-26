impl PanelView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    return self.build(scene, render);
}

impl part(view: View, render: Render, fill: bool = False) -> ComponentScene {
    base = col();
    if fill {
        base = base.w_full().h_full().min_w(0.0).min_h(0.0);
    }
    return view.place(ComponentScene.new(base), render);
}

impl parts(views: Children, render: Render) -> PanelParts {
    out = panel_parts();
    for view in as_list(views) {
        out = panel_add(out, part(view, render));
    }
    return out;
}

impl use_chart(me: WindowHooks, name: str) -> StateId {
    held = me.lazy("chart:" + name, lambda -> StateId { return chart_state(); });
    return held.read().clone();
}

impl use_pane(me: WindowHooks, name: str, width: float = 200.0) -> StateId {
    held = me.lazy(
        "pane:" + name, lambda -> StateId { return pane_state(f32(width)); }
    );
    return held.read().clone();
}

impl use_sortable(me: WindowHooks, name: str) -> StateId {
    held = me.lazy("sortable:" + name, lambda -> StateId { return sortable_state(); });
    return held.read().clone();
}

impl use_dock(
    me: WindowHooks, name: str, panes: list[tuple[str, str, str]]
) -> StateId {
    held = me.lazy(
        "dock:" + name,
        lambda -> StateId {
            made = dock_layout();
            for (pane, beside, side) in panes {
                dock_add(made, pane, beside, side);
            }
            return made;
        },
    );
    return held.read().clone();
}

impl use_nav(me: WindowHooks, name: str, home: str) -> StateId {
    held = me.lazy("nav:" + name, lambda -> StateId { return nav_state(home); });
    return held.read().clone();
}

impl use_swipes(me: WindowHooks, name: str) -> StateId {
    held = me.lazy("swipes:" + name, lambda -> StateId { return swipe_state(); });
    return held.read().clone();
}

impl use_zoom(me: WindowHooks, name: str) -> StateId {
    held = me.lazy("zoom:" + name, lambda -> StateId { return zoom_state(); });
    return held.read().clone();
}

impl use_graph(
    me: WindowHooks, name: str, setup: Callable[[StateId], None]
) -> StateId {
    held = me.lazy(
        "graph:" + name,
        lambda -> StateId {
            made = graph_state();
            setup(made);
            return made;
        },
    );
    return held.read().clone();
}

impl use_timeline(
    me: WindowHooks, name: str, setup: Callable[[StateId], None]
) -> StateId {
    held = me.lazy(
        "timeline:" + name,
        lambda -> StateId {
            made = timeline_state();
            setup(made);
            return made;
        },
    );
    return held.read().clone();
}

impl use_log(me: WindowHooks, name: str, max_lines: int = 10000) -> StateId {
    held = me.lazy(
        "log:" + name, lambda -> StateId { return panel_log_state(max_lines); }
    );
    return held.read().clone();
}

impl Card(
    children: Children,
    id: str,
    title: str = "",
    description: str = "",
    actions: Children = [],
    accent: Color | None = None,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            ink = accent;
            if ink is None {
                ink = render.kit.c.icon_base;
            }
            return scene_card(
                scene,
                id,
                title,
                description,
                ink,
                parts(actions, render),
                parts(children, render),
            );
        },
    );
}

impl ListRow(
    title: str,
    id: str,
    description: str = "",
    leading: Children = [],
    trailing: Children = [],
    chevron: bool = False,
    selected: bool = False,
    on_press: Callable[[], None] | None = None,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            press = on_press;
            interactive = press is not None;
            if press is None {
                press = nothing;
            }
            return scene_list_row(
                scene,
                id,
                title,
                description,
                chevron,
                selected,
                interactive,
                parts(leading, render),
                parts(trailing, render),
                render.guard(press),
            );
        },
    );
}

impl KitList(
    entries: list[ListEntry],
    id: str,
    footer: Children = [],
    search: EditorId | None = None,
    placeholder: str = "Search",
    empty: str = "No results",
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            rows = panel_list(empty);
            for each in entries {
                rows = panel_list_item(rows, each.label, each.group, each.selected);
            }
            box = search;
            if box is not None {
                rows = panel_list_search(rows, box, placeholder);
            }
            return scene_kit_list(
                scene,
                id,
                rows,
                parts(footer, render),
                render.guard1(lambda (at: int) { entries[at].on_select(); }),
            );
        },
    );
}

impl Accordion(sections: list[Section], id: str) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            held = panel_sections();
            for section in sections {
                held = panel_section(
                    held,
                    section.id or section.title,
                    section.title,
                    section.open,
                    part(section.body, render),
                );
            }
            return scene_accordion(
                scene,
                id,
                held,
                render.guard1(lambda (at: int) { sections[at].on_toggle(); }),
            );
        },
    );
}

impl Collapsible(
    title: str, open: bool, on_toggle: Callable[[], None], body: View, id: str
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_collapsible(
                scene, id, title, open, part(body, render), render.guard(on_toggle)
            );
        },
    );
}

impl DescriptionList(
    facts: list[Fact], id: str, stacked: bool = False, dividers: bool = False
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            held = panel_facts();
            for fact in facts {
                value = fact.value;
                if isinstance(value, str) {
                    held = panel_fact(held, fact.label, value, fact.mono);
                } else {
                    held = panel_fact_view(held, fact.label, part(value, render));
                }
            }
            return scene_description_list(scene, id, held, stacked, dividers);
        },
    );
}

impl BarChart(
    bars: list[tuple[str, float]],
    state: StateId,
    id: str,
    name: str = "",
    horizontal: bool = False,
    height: float = 160.0,
    unit: str = "",
    low: float = 0.0,
    high: float = 0.0,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            chart = panel_chart_series(panel_chart(unit), name);
            for (label, value) in bars {
                chart = panel_chart_point(chart, label, f32(value));
            }
            return scene_bar_chart(
                scene, id, chart, horizontal, f32(height), f32(low), f32(high), state
            );
        },
    );
}

impl LineChart(
    labels: list[str],
    series: dict[str, list[float]],
    state: StateId,
    id: str,
    height: float = 160.0,
    unit: str = "",
    low: float = 0.0,
    high: float = 0.0,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            chart = panel_chart(unit);
            for (name, values) in series.items() {
                chart = panel_chart_series(chart, name);
                for (label, value) in zip(labels, values) {
                    chart = panel_chart_point(chart, label, f32(value));
                }
            }
            return scene_line_chart(
                scene, id, chart, f32(height), f32(low), f32(high), state
            );
        },
    );
}

impl Page(
    body: View,
    id: str,
    title: str = "",
    leading: Children = [],
    trailing: Children = [],
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_page(
                scene,
                id,
                title,
                parts(leading, render),
                parts(trailing, render),
                part(body, render, True),
            );
        },
    );
}

impl Toolbar(
    id: str,
    title: str = "",
    leading: Children = [],
    center: Children = [],
    trailing: Children = [],
    window_drag: bool = False,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_toolbar(
                scene,
                id,
                title,
                window_drag,
                parts(leading, render),
                parts(center, render),
                parts(trailing, render),
            );
        },
    );
}

impl WindowTitlebar(
    id: str,
    title: str = "",
    leading: Children = [],
    trailing: Children = [],
    height: float = 0.0,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_titlebar(
                scene,
                id,
                title,
                f32(height),
                parts(leading, render),
                parts(trailing, render),
            );
        },
    );
}

impl MasterDetail(
    master: View,
    detail: View,
    id: str,
    master_width: float = 240.0,
    detail_min_width: float = 340.0,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_master_detail(
                scene,
                id,
                f32(master_width),
                f32(detail_min_width),
                part(master, render),
                part(detail, render),
            );
        },
    );
}

impl ScrollOverflow(children: Children, id: str, gap: float = 8.0) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            inner = ComponentScene.new(row().gap(f32(gap)));
            for child in as_list(children) {
                inner = child.place(inner, render);
            }
            return scene_scroll_overflow(scene, id, inner);
        },
    );
}

impl ScrollArea(children: Children, id: str) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            inner = ComponentScene.new(col());
            for child in as_list(children) {
                inner = child.place(inner, render);
            }
            return scene_scroll_bar(scene, id, inner);
        },
    );
}

impl SplitPane(
    first: View,
    second: View,
    ratio: float,
    on_change: Callable[[float], None],
    id: str,
    vertical: bool = False,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_split_pane(
                scene,
                id,
                vertical,
                f32(ratio),
                part(first, render, True),
                part(second, render, True),
                render.guard1(on_change),
            );
        },
    );
}

impl SplitView(
    body: View,
    id: str,
    title: str = "",
    sidebar: View | None = None,
    sidebar_state: StateId | None = None,
    inspector: View | None = None,
    inspector_state: StateId | None = None,
    trailing: Children = [],
    on_resize: Callable[[], None] = nothing,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            side = ComponentScene.new(col());
            side_state = sidebar_state;
            with_side = False;
            left = sidebar;
            if left is not None {
                if side_state is None {
                    raise ValueError("a SplitView sidebar needs sidebar_state");
                }
                side = part(left, render, True);
                with_side = True;
            }
            if side_state is None {
                side_state = pane_state(f32(200.0));
            }
            inspect = ComponentScene.new(col());
            inspect_state = inspector_state;
            with_inspect = False;
            right = inspector;
            if right is not None {
                if inspect_state is None {
                    raise ValueError("a SplitView inspector needs inspector_state");
                }
                inspect = part(right, render, True);
                with_inspect = True;
            }
            if inspect_state is None {
                inspect_state = pane_state(f32(200.0));
            }
            return scene_split_view(
                scene,
                id,
                title,
                parts(trailing, render),
                part(body, render, True),
                with_side,
                side_state,
                side,
                with_inspect,
                inspect_state,
                inspect,
                render.guard(on_resize),
            );
        },
    );
}

impl SortableList(
    items: list[SortItem],
    state: StateId,
    on_move: Callable[[str, int, int], None],
    id: str,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            held = panel_items();
            for item in items {
                held = panel_item(held, item.id, item.label, part(item.view, render));
            }
            ui = render.ui;
            token = render.token;
            return scene_sortable(
                scene,
                id,
                state,
                held,
                lambda (moved: str, from_at: int, to_at: int) -> int {
                    return dispatch_event(
                        ui,
                        token,
                        lambda -> int {
                            on_move(moved, from_at, to_at);
                            return 1;
                        },
                    );
                },
            );
        },
    );
}

impl Dock(
    panes: list[DockPane],
    state: StateId,
    id: str,
    on_change: Callable[[], None] = nothing,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            held = panel_items();
            for pane in panes {
                held = panel_item(
                    held, pane.id, pane.title, part(pane.view, render, True)
                );
            }
            return scene_dock(scene, id, state, held, render.guard(on_change));
        },
    );
}

impl DockPreview(side: str, under: View, id: str) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_dock_preview(scene, id, side, part(under, render, True));
        },
    );
}

impl NavigationStack(
    pages: list[NavPage],
    state: StateId,
    id: str,
    on_pop: Callable[[str], None] | None = None,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            held = panel_items();
            for page in pages {
                held = panel_item(held, page.id, page.title, part(page.view, render));
            }
            popped = on_pop;
            return scene_navigation(
                scene,
                id,
                state,
                held,
                render.guard1(
                    lambda (page_id: str) {
                        if popped is not None {
                            popped(page_id);
                        }
                    },
                ),
            );
        },
    );
}

impl SwipeRow(body: View, actions: list[SwipeButton], state: StateId, id: str) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            held = panel_swipes();
            for action in actions {
                held = panel_swipe(
                    held, action.id, action.label, action.leading, action.danger
                );
            }
            return scene_swipe_row(
                scene,
                id,
                state,
                held,
                part(body, render),
                render.guard1(
                    lambda (chosen: str) {
                        for action in actions {
                            if action.id == chosen {
                                action.on_press();
                            }
                        }
                    },
                ),
            );
        },
    );
}

impl Mark.draw(drawing: PanelDrawing) -> PanelDrawing {
    raise RuntimeError("use RectMark, CircleMark, PathMark or TextMark");
}

impl RectMark.draw(drawing: PanelDrawing) -> PanelDrawing {
    return draw_rect(
        drawing,
        f32(self.x),
        f32(self.y),
        f32(self.width),
        f32(self.height),
        f32(self.radius),
        self.color,
    );
}

impl CircleMark.draw(drawing: PanelDrawing) -> PanelDrawing {
    return draw_circle(drawing, f32(self.x), f32(self.y), f32(self.radius), self.color);
}

impl PathMark.draw(drawing: PanelDrawing) -> PanelDrawing {
    out = drawing;
    for (x, y) in self.points {
        out = draw_point(out, f32(x), f32(y));
    }
    if self.width > 0.0 {
        return draw_stroke(out, f32(self.width), self.color);
    }
    return draw_fill(out, self.color);
}

impl TextMark.draw(drawing: PanelDrawing) -> PanelDrawing {
    return draw_label(
        drawing, f32(self.x), f32(self.y), self.text, f32(self.size), self.color
    );
}

impl Canvas(
    marks: list[Mark], width: float, height: float, id: str, label: str = "Drawing"
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            drawing = panel_drawing();
            for mark in marks {
                drawing = mark.draw(drawing);
            }
            return scene_drawing(scene, id, label, f32(width), f32(height), drawing);
        },
    );
}

impl ZoomCanvas(
    body: View,
    state: StateId,
    content_width: float,
    content_height: float,
    width: float,
    height: float,
    id: str,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return scene_zoom_canvas(
                scene,
                id,
                state,
                f32(content_width),
                f32(content_height),
                f32(width),
                f32(height),
                part(body, render),
            );
        },
    );
}

impl NodeGraph(
    state: StateId,
    width: float,
    height: float,
    id: str,
    on_change: Callable[[str], None] | None = None,
    read_only: bool = False,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            changed = on_change;
            return scene_node_graph(
                scene,
                id,
                state,
                f32(width),
                f32(height),
                read_only,
                render.guard1(
                    lambda (kind: str) {
                        if changed is not None {
                            changed(kind);
                        }
                    },
                ),
            );
        },
    );
}

impl Timeline(
    state: StateId,
    width: float,
    height: float,
    id: str,
    on_change: Callable[[str], None] | None = None,
    read_only: bool = False,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            changed = on_change;
            return scene_timeline(
                scene,
                id,
                state,
                f32(width),
                f32(height),
                read_only,
                render.guard1(
                    lambda (kind: str) {
                        if changed is not None {
                            changed(kind);
                        }
                    },
                ),
            );
        },
    );
}

impl LineNumberGutter(
    source: str,
    id: str,
    on_press: Callable[[int], None] | None = None,
    first_line: int = 1,
    active_line: int = 0,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            pressed = on_press;
            return scene_gutter(
                scene,
                id,
                source,
                first_line,
                active_line,
                render.guard1(
                    lambda (line: int) {
                        if pressed is not None {
                            pressed(line);
                        }
                    },
                ),
            );
        },
    );
}

impl log_push(state: StateId, chunk: str) {
    panel_log_push(state, chunk);
}

impl log_clear(state: StateId) {
    panel_log_clear(state);
}

impl log_line_count(state: StateId) -> int {
    return panel_log_lines(state);
}

impl log_text(state: StateId) -> str {
    return str(panel_log_text(state).as_str());
}

impl LogView(
    state: StateId,
    height: float,
    id: str,
    line_numbers: bool = False,
    virtual_rows: bool = True,
    follow: bool = True,
    on_at_bottom: Callable[[bool], None] | None = None,
) -> View {
    return PanelView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            reported = on_at_bottom;
            return scene_log(
                scene,
                id,
                state,
                f32(height),
                line_numbers,
                virtual_rows,
                follow,
                render.guard1(
                    lambda (bottom: bool) {
                        if reported is not None {
                            reported(bottom);
                        }
                    },
                ),
            );
        },
    );
}

impl BoundCollapsible(title: str, value: Binding[bool], body: View, id: str) -> View {
    get = value.get;
    return Collapsible(
        title,
        get(),
        lambda {
            put = value.put;
            put(not get());
        },
        body,
        id,
    );
}

impl BoundSplitPane(
    first: View, second: View, value: Binding[float], id: str, vertical: bool = False
) -> View {
    get = value.get;
    return SplitPane(first, second, get(), value.put, id, vertical=vertical);
}
