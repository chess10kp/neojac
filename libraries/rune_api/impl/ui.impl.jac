impl Style.apply(element: El, kit: Kit) -> El {
    out = element;
    if self.width is not None {
        out = out.w(f32(self.width));
    }
    if self.height is not None {
        out = out.h(f32(self.height));
    }
    if self.grow is not None {
        out = out.grow(f32(self.grow)).min_w(0.0).min_h(0.0);
    }
    if self.padding is not None {
        out = out.padding(f32(self.padding));
    }
    if self.pad_x is not None {
        out = out.px(f32(self.pad_x));
    }
    if self.pad_y is not None {
        out = out.py(f32(self.pad_y));
    }
    if self.gap is not None {
        out = out.gap(f32(self.gap));
    }
    if self.radius is not None {
        out = out.radius(f32(self.radius));
    }
    if self.center {
        out = out.items_center();
    }
    if self.middle {
        out = out.justify_center();
    }
    if self.size is not None or self.weight is not None {
        themed = kit.ty.ui;
        size = themed.size if self.size is None else f32(self.size);
        weight = themed.weight if self.weight is None else f32(self.weight);
        out = out.font(TextStyle.new(size, weight));
    }
    fill = self.fill;
    if fill is not None {
        out = out.fill(fill);
    }
    ink = self.color;
    if ink is not None {
        out = out.color(ink);
    }
    hover = self.hover;
    if hover is not None {
        out = out.hover_fill(hover);
    }
    return out;
}

impl styled(element: El, style: Style | None, id: str, kit: Kit) -> El {
    out = element;
    if style is not None {
        out = style.apply(out, kit);
    }
    if id != "" {
        out = out.key(id);
    }
    return out;
}

impl nothing {}

impl WindowHooks.text_box(name: str, initial: str = "") -> EditorId {
    box = self.lazy("box:" + name, lambda -> EditorId { return text_box(initial); });
    return box.read().clone();
}

impl dispatch_event(ui: NativeRoot, token: int, handler: Callable[[], int]) -> int {
    if ui.schedule.closed or (token != ui.installed and token != ui.shown) {
        return 0;
    }
    return dispatch(ui, token, handler);
}

impl Render.guard(handler: Callable[[], None]) -> Callable[[], int] {
    ui = self.ui;
    token = self.token;
    return lambda -> int {
        return dispatch_event(
            ui,
            token,
            lambda -> int {
                handler();
                return 1;
            },
        );
    };
}

impl Render.guard1[A](handler: Callable[[A], None]) -> Callable[[A], int] {
    ui = self.ui;
    token = self.token;
    return lambda (value: A) -> int {
        return dispatch_event(
            ui,
            token,
            lambda -> int {
                handler(value);
                return 1;
            },
        );
    };
}

impl Render.guard2[A, B](handler: Callable[[A, B], None]) -> Callable[[A, B], int] {
    ui = self.ui;
    token = self.token;
    return lambda (first: A, second: B) -> int {
        return dispatch_event(
            ui,
            token,
            lambda -> int {
                handler(first, second);
                return 1;
            },
        );
    };
}

impl Render.guard3[A, B, C](handler: Callable[[A, B, C], None]) -> Callable[[
    A,
    B,
    C,
], int] {
    ui = self.ui;
    token = self.token;
    return lambda (first: A, second: B, third: C) -> int {
        return dispatch_event(
            ui,
            token,
            lambda -> int {
                handler(first, second, third);
                return 1;
            },
        );
    };
}

impl Render.later(handler: Callable[[], None]) -> Callable[[], int] {
    ui = self.ui;
    return lambda -> int {
        return dispatch_event(
            ui,
            ui.installed,
            lambda -> int {
                handler();
                return 1;
            },
        );
    };
}

impl Render.__enter__ -> Render {
    rendering = self;
    return self;
}

impl Render.__exit__(exc_type: any, exc: any, trace: any) -> bool {
    rendering = None;
    return False;
}

impl use(kind: str, id: str = "") -> Scope {
    now = rendering;
    if now is None {
        raise RuntimeError("use() works only while run_app is rendering");
    }
    return Scope(render=now, kind=kind, id=id);
}

impl Scope.__enter__ -> WindowHooks {
    parents = self.render.parents;
    parent = parents[-1] if len(parents) > 0 else "";
    frame = component(self.render.ui, self.kind, self.id, parent);
    parents.append(frame.identity);
    return WindowHooks(ui=self.render.ui, frame=frame);
}

impl Scope.__exit__(exc_type: any, exc: any, trace: any) -> bool {
    self.render.parents.pop();
    return False;
}

impl View.el(render: Render) -> El {
    raise RuntimeError(
        "this view needs a window scene, so it cannot be inside a pressable, a list "
        "row or a sidebar",
    );
}

impl View.place(scene: ComponentScene, render: Render) -> ComponentScene {
    return scene.child(self.el(render));
}

impl BoxView.base(render: Render) -> El {
    out = col();
    if self.across {
        out = row();
    }
    if self.scrolls {
        out = out.scroll(ScrollSpec(stick_bottom=False)).min_h(0.0);
    }
    return styled(out, self.style, self.id, render.kit);
}

impl BoxView.el(render: Render) -> El {
    tree = self.base(render);
    for child in self.children {
        tree = tree.child(child.el(render));
    }
    return tree;
}

impl BoxView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    inner = ComponentScene.new(self.base(render));
    for child in self.children {
        inner = child.place(inner, render);
    }
    return scene.branch(inner);
}

impl TextView.el(render: Render) -> El {
    return styled(text(self.content).wrap(), self.style, "", render.kit);
}

impl ButtonView.el(render: Render) -> El {
    button = input_button(
        self.label, self.variant, self.disabled, self.icon, render.kit
    );
    out = styled(button, self.style, self.id, render.kit);
    if self.disabled {
        return out;
    }
    return on_press(out, render.guard(self.press));
}

impl PressableView.el(render: Render) -> El {
    return on_press(super.el(render), render.guard(self.press));
}

impl PressableView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    return scene.child(self.el(render));
}

impl TextBoxView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    return scene_text_box(
        scene,
        self.box,
        self.id,
        self.label,
        self.placeholder,
        self.disabled,
        self.secret,
        self.spellcheck,
        render.guard(self.changed),
        render.guard(self.submit),
    );
}

impl CodeView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    return scene_code(
        scene,
        self.box,
        self.id,
        self.label,
        self.language,
        self.spellcheck,
        render.guard(self.changed),
    );
}

impl watched_row(
    ui: NativeRoot, watches: dict[int, Observation], at: int, build: Callable[[], El]
) -> El {
    watch = watches.get(at);
    if watch is None {
        watch = Observation(notify=lambda { invalidate_root(ui); });
        watches[at] = watch;
    }
    watch.begin();
    built = False;
    try {
        element = build();
        built = True;
        return element;
    } finally {
        watch.end();
        if built {
            watch.commit();
        } else {
            watch.abort();
        }
    }
}

impl drop_rows(
    watches: dict[int, list[dict[int, Observation]]], before: int | None = None
) {
    for token in [t for t in watches if before is None or t < before] {
        for rows in watches.pop(token) {
            for watch in rows.values() {
                watch.dispose();
            }
        }
    }
}

impl LazyListView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    build = self.item;
    ui = render.ui;
    watches: dict[int, Observation] = {};
    render.row_watches.append(watches);
    return scene_list(
        scene,
        self.id,
        self.count,
        self.row_height,
        self.follow_end,
        self.row_id,
        lambda (at: int) -> El {
            return watched_row(
                ui, watches, at, lambda -> El { return build(at).el(render); }
            );
        },
    );
}

impl SidebarView.el(render: Render) -> El {
    side = KitSidebar.new();
    if self.title != "" {
        side = side.header(SidebarHeader.new(self.title).build(render.kit));
    }
    for child in self.children {
        side = side.child(child.el(render));
    }
    for child in self.footer {
        side = side.footer(child.el(render));
    }
    frame = col().w(200.0).h_full().fill(render.kit.c.layer_01);
    return styled(frame, self.style, "", render.kit).child(side.build(render.kit));
}

impl SidebarItemView.el(render: Render) -> El {
    item = SidebarRow.new(self.label).selected(self.selected).depth(u8(self.depth));
    if self.badge != "" {
        item = item.badge(self.badge);
    }
    return sidebar_row_on_select(item, render.guard(self.press)).build(render.kit).key(
        self.id
    );
}

impl SidebarSectionView.el(render: Render) -> El {
    section = KitSidebarSection.new(self.title).collapsed(self.collapsed);
    for child in self.children {
        section = section.row(child.el(render));
    }
    return sidebar_section_on_toggle(section, render.guard(self.toggle)).build(
        render.kit
    );
}

impl as_list(children: Children) -> list[View] {
    if isinstance(children, list) {
        return children;
    }
    return [children];
}

impl Column(
    children: Children, style: Style | None = None, id: str = "", scroll: bool = False
) -> View {
    return BoxView(
        children=as_list(children), across=False, scrolls=scroll, style=style, id=id
    );
}

impl Row(children: Children, style: Style | None = None, id: str = "") -> View {
    return BoxView(
        children=as_list(children), across=True, scrolls=False, style=style, id=id
    );
}

impl Spacer -> View {
    return BoxView(
        children=[], across=False, scrolls=False, style=Style(grow=1.0), id=""
    );
}

impl Text(content: str, style: Style | None = None) -> View {
    return TextView(content=content, style=style);
}

impl Button(
    text: str,
    on_press: Callable[[], None],
    id: str = "",
    style: Style | None = None,
    variant: str = "neutral",
    disabled: bool = False,
    icon: str = "",
) -> View {
    return ButtonView(
        label=text,
        id=id or text,
        style=style,
        press=on_press,
        variant=variant,
        disabled=disabled,
        icon=icon,
    );
}

impl Pressable(
    children: Children,
    on_press: Callable[[], None],
    id: str,
    style: Style | None = None,
    across: bool = True,
) -> View {
    return PressableView(
        children=as_list(children),
        across=across,
        scrolls=False,
        style=style,
        id=id,
        press=on_press,
    );
}

impl TextBox(
    box: EditorId,
    label: str,
    id: str = "",
    on_change: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
    placeholder: str = "",
    disabled: bool = False,
    secret: bool = False,
    spellcheck: bool = False,
) -> View {
    return TextBoxView(
        box=box,
        label=label,
        id=id or label,
        changed=on_change,
        submit=on_submit,
        placeholder=placeholder,
        disabled=disabled,
        secret=secret,
        spellcheck=spellcheck,
    );
}

impl CodeEditor(
    box: EditorId,
    label: str,
    id: str,
    on_change: Callable[[], None] = nothing,
    language: str = "",
    spellcheck: bool = False,
) -> View {
    return CodeView(
        box=box,
        label=label,
        id=id,
        changed=on_change,
        language=language,
        spellcheck=spellcheck,
    );
}

impl LazyList(
    count: int,
    row_height: f32,
    row_id: Callable[[int], int],
    item: Callable[[int], View],
    id: str = "list",
    follow_end: bool = False,
) -> View {
    return LazyListView(
        id=id,
        count=count,
        row_height=row_height,
        follow_end=follow_end,
        row_id=row_id,
        item=item,
    );
}

impl Sidebar(
    children: Children,
    title: str = "",
    footer: Children = [],
    style: Style | None = None,
) -> View {
    return SidebarView(
        title=title, children=as_list(children), footer=as_list(footer), style=style
    );
}

impl SidebarItem(
    label: str,
    on_press: Callable[[], None],
    id: str = "",
    selected: bool = False,
    badge: str = "",
    depth: int = 0,
) -> View {
    return SidebarItemView(
        label=label,
        id=id or label,
        press=on_press,
        selected=selected,
        badge=badge,
        depth=depth,
    );
}

impl SidebarSection(
    title: str, children: Children, collapsed: bool, on_toggle: Callable[[], None]
) -> View {
    return SidebarSectionView(
        title=title, children=as_list(children), collapsed=collapsed, toggle=on_toggle
    );
}

impl BoundSidebarSection(
    title: str, children: Children, collapsed: Binding[bool]
) -> View {
    get = collapsed.get;
    return SidebarSection(
        title,
        children,
        get(),
        lambda {
            put = collapsed.put;
            put(not get());
        },
    );
}

impl text_of(box: EditorId) -> str {
    return str(box_text(box).as_str());
}

impl set_text(box: EditorId, content: str) {
    box_set(box, content);
}

impl run_app(
    app: Callable[[], View],
    title: str = "Jac/Rune",
    width: f32 = 320.0,
    height: f32 = 240.0,
    kit: Kit = Kit.neutral(True),
) {
    window_setup(title, width, height, kit);
    watches: dict[int, list[dict[int, Observation]]] = {};
    try {
        run_scene_component(
            lambda (now: NativeRoot, token: int) -> ComponentScene {
                drop_rows(watches, now.installed);
                with Render(ui=now, token=token, kit=kit) as render {
                    scene = app().place(
                        ComponentScene.new(col().w_full().h_full()), render
                    );
                    watches[token] = render.row_watches;
                    return scene;
                }
            },
        );
    } finally {
        drop_rows(watches);
    }
}
