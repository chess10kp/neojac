impl Hooks.state[T](name: str, initial: T) -> Cell[T] {
    return state_cell(self.root_ui, self.frame, name, initial);
}

impl Hooks.on_change(name: str, deps: list[str], enter: Callable[[], Callable[[], None]]) {
    effect(self.root_ui, self.frame, name, deps, enter);
}

impl Hooks.text_box(name: str, initial: str = "") -> EditorId {
    key = self.frame.identity + name;
    if key not in boxes {
        boxes[key] = text_box(initial);
    }
    effect(
        self.root_ui,
        self.frame,
        "box:" + name,
        [],
        lambda -> Callable[[], None] {
            return lambda {
                del boxes[key];
            };
        },
    );
    return boxes[key].clone();
}

impl use(kind: str, id: str = "") -> Hooks {
    now = stamp.root_ui;
    if now is None {
        raise RuntimeError("use() works only while run_app is rendering");
    }
    return Hooks(root_ui=now, frame=component(now, kind, id));
}

impl guard(handler: Callable[[], int]) -> Callable[[], int] {
    now = stamp.root_ui;
    token = stamp.token;
    if now is None {
        raise RuntimeError("handlers can only be made while run_app is rendering");
    }
    return lambda -> int { return dispatch(now, token, handler); };
}

impl View.el -> El {
    raise RuntimeError("this view needs a window scene, so it cannot be a list row");
}

impl View.place(scene: ComponentScene) -> ComponentScene {
    return scene.child(self.el());
}

impl ColumnView.base -> El {
    return rune_col().w_full().grow(1.0).padding(self.padding).gap(self.gap);
}

impl ColumnView.el -> El {
    tree = self.base();
    for child in self.children {
        tree = tree.child(child.el());
    }
    return tree;
}

impl ColumnView.place(scene: ComponentScene) -> ComponentScene {
    inner = ComponentScene.new(self.base());
    for child in self.children {
        inner = child.place(inner);
    }
    return scene.branch(inner);
}

impl ButtonView.el -> El {
    return on_press(kit_button(self.text, kit).key(self.id), self.press);
}

impl TextBoxView.place(scene: ComponentScene) -> ComponentScene {
    return scene_text_box(scene, self.box, self.label, self.label, self.changed);
}

impl LazyListView.place(scene: ComponentScene) -> ComponentScene {
    build = self.row;
    now = self.root_ui;
    token = self.token;
    return scene_list(
        scene,
        "list",
        self.count,
        self.row_height,
        self.row_id,
        lambda (at: int) -> El {
            stamp.root_ui = now;
            stamp.token = token;
            return build(at).el();
        },
    );
}

impl Column(children: list[View], gap: f32 = 0.0, padding: f32 = 0.0) -> View {
    return ColumnView(children=children, gap=gap, padding=padding);
}

impl Button(text: str, on_press: Callable[[], int], id: str = "") -> View {
    return ButtonView(text=text, id=id or text, press=guard(on_press));
}

impl TextBox(box: EditorId, label: str, on_change: Callable[[], int]) -> View {
    return TextBoxView(box=box, label=label, changed=guard(on_change));
}

impl LazyList(
    count: int, row_height: f32, row_id: Callable[[int], int], row: Callable[[int], View]
) -> View {
    return LazyListView(
        count=count,
        row_height=row_height,
        row_id=row_id,
        row=row,
        root_ui=stamp.root_ui,
        token=stamp.token,
    );
}

impl text_of(box: EditorId) -> str {
    return str(box_text(box).as_str());
}

impl mount(view: View) -> ComponentScene {
    return view.place(ComponentScene.new(rune_col().w_full().h_full()));
}

impl run_app(app: Callable[[], View]) {
    run_scene_component(
        lambda (now: NativeRoot, token: int) -> ComponentScene {
            stamp.root_ui = now;
            stamp.token = token;
            return mount(app());
        },
        lambda -> bool { return False; },
    );
}
