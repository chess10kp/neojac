impl Style.apply(element: El) -> El {
    out = element;
    if self.width > 0.0 {
        out = out.w(self.width);
    }
    if self.height > 0.0 {
        out = out.h(self.height);
    }
    if self.grow > 0.0 {
        out = out.grow(self.grow).min_w(0.0).min_h(0.0);
    }
    if self.padding > 0.0 {
        out = out.padding(self.padding);
    }
    if self.pad_x > 0.0 {
        out = out.px(self.pad_x);
    }
    if self.pad_y > 0.0 {
        out = out.py(self.pad_y);
    }
    if self.gap > 0.0 {
        out = out.gap(self.gap);
    }
    if self.radius > 0.0 {
        out = out.radius(self.radius);
    }
    if self.center {
        out = out.items_center();
    }
    if self.middle {
        out = out.justify_center();
    }
    if self.size > 0.0 {
        out = out.font(TextStyle.new(self.size, self.weight));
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

impl styled(element: El, style: Style | None, id: str) -> El {
    out = element;
    if style is not None {
        out = style.apply(out);
    }
    if id != "" {
        out = out.key(id);
    }
    return out;
}

impl nothing {}

impl Hooks.state[T](name: str, initial: T) -> Cell[T] {
    return state_cell(self.live, self.frame, name, initial);
}

impl Hooks.effect(
    name: str, deps: list[any], enter: Callable[[], Callable[[], None] | None]
) {
    effect(self.live, self.frame, name, deps, enter);
}

impl Hooks.list_state[T](name: str, sample: T, initial: list[T]) -> ListState[T] {
    return list_state(self.live, self.frame, name, sample, initial);
}

impl Hooks.map_state[T](name: str, sample: T, initial: dict[str, T]) -> MapState[T] {
    return map_state(self.live, self.frame, name, sample, initial);
}

impl Hooks.text_box(name: str, initial: str = "") -> EditorId {
    box = lazy_cell(
        self.live,
        self.frame,
        "box:" + name,
        lambda -> EditorId { return text_box(initial); },
    );
    return box.read().clone();
}

impl use(kind: str, id: str = "") -> Scope {
    return Scope(kind=kind, id=id);
}

impl Scope.__enter__ -> Hooks {
    now = stamp.live;
    if now is None {
        raise RuntimeError("use() works only while run_app is rendering");
    }
    parent = stamp.parents[-1] if len(stamp.parents) > 0 else "";
    frame = component(now, self.kind, self.id, parent);
    stamp.parents.append(frame.identity);
    return Hooks(live=now, frame=frame);
}

impl Scope.__exit__(exc_type: any, exc: any, trace: any) -> bool {
    stamp.parents.pop();
    return False;
}

impl guard(handler: Callable[[], None]) -> Callable[[], int] {
    now = stamp.live;
    token = stamp.token;
    if now is None {
        raise RuntimeError("handlers can only be made while run_app is rendering");
    }
    return lambda -> int {
        return dispatch(
            now,
            token,
            lambda -> int {
                handler();
                now.schedule.dirty = True;
                return 1;
            },
        );
    };
}

impl View.el -> El {
    raise RuntimeError(
        "this view needs a window scene, so it cannot be inside a pressable or a list "
        "row",
    );
}

impl View.place(scene: ComponentScene) -> ComponentScene {
    return scene.child(self.el());
}

impl BoxView.base -> El {
    out = col();
    if self.across {
        out = row();
    }
    if self.scrolls {
        out = out.scroll(ScrollSpec(stick_bottom=False)).min_h(0.0);
    }
    return styled(out, self.style, self.id);
}

impl BoxView.el -> El {
    tree = self.base();
    for child in self.children {
        tree = tree.child(child.el());
    }
    return tree;
}

impl BoxView.place(scene: ComponentScene) -> ComponentScene {
    inner = ComponentScene.new(self.base());
    for child in self.children {
        inner = child.place(inner);
    }
    return scene.branch(inner);
}

impl TextView.el -> El {
    return styled(text(self.content).wrap(), self.style, "");
}

impl ButtonView.el -> El {
    return on_press(
        styled(RuneButton.new(self.label).build(kit), self.style, self.id), self.press
    );
}

impl PressableView.el -> El {
    return on_press(super.el(), self.press);
}

impl PressableView.place(scene: ComponentScene) -> ComponentScene {
    return scene.child(self.el());
}

impl TextBoxView.place(scene: ComponentScene) -> ComponentScene {
    return scene_text_box(
        scene, self.box, self.id, self.label, self.changed, self.submit
    );
}

impl CodeView.place(scene: ComponentScene) -> ComponentScene {
    return scene_code(scene, self.box, self.id, self.label, self.changed);
}

impl LazyListView.place(scene: ComponentScene) -> ComponentScene {
    build = self.item;
    now = self.live;
    token = self.token;
    return scene_list(
        scene,
        self.id,
        self.count,
        self.row_height,
        self.follow_end,
        self.row_id,
        lambda (at: int) -> El {
            stamp.live = now;
            stamp.token = token;
            return build(at).el();
        },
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
    text: str, on_press: Callable[[], None], id: str = "", style: Style | None = None
) -> View {
    return ButtonView(label=text, id=id or text, style=style, press=guard(on_press));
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
        press=guard(on_press),
    );
}

impl TextBox(
    box: EditorId,
    label: str,
    id: str = "",
    on_change: Callable[[], None] = nothing,
    on_submit: Callable[[], None] = nothing,
) -> View {
    return TextBoxView(
        box=box,
        label=label,
        id=id or label,
        changed=guard(on_change),
        submit=guard(on_submit),
    );
}

impl CodeEditor(
    box: EditorId, label: str, id: str, on_change: Callable[[], None] = nothing
) -> View {
    return CodeView(box=box, label=label, id=id, changed=guard(on_change));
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
        live=stamp.live,
        token=stamp.token,
    );
}

impl text_of(box: EditorId) -> str {
    return str(box_text(box).as_str());
}

impl set_text(box: EditorId, content: str) {
    box_set(box, content);
}

impl mount(view: View) -> ComponentScene {
    return view.place(ComponentScene.new(col().w_full().h_full()));
}

impl never -> bool {
    return False;
}

impl run_app(
    app: Callable[[], View],
    title: str = "Jac/Rune",
    width: f32 = 320.0,
    height: f32 = 240.0,
    until: Callable[[], bool] = never,
) {
    window_setup(title, width, height);
    run_scene_component(
        lambda (now: NativeRoot, token: int) -> ComponentScene {
            stamp.live = now;
            stamp.token = token;
            return mount(app());
        },
        until,
    );
}
