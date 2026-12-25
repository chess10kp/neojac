"""Element events: hover, keys, pointer drags, drops, scrolling and focus."""

obj KeyPress {
    has key: str,
        shift: bool,
        cmd: bool,
        alt: bool,
        ctrl: bool;
}

obj PointerAt {
    has x: f32,
        y: f32,
        window_x: f32,
        window_y: f32;
}

obj DragStep {
    has phase: str,
        x: f32,
        y: f32,
        dx: f32,
        dy: f32,
        width: f32,
        height: f32,
        cancelled: bool;
}

obj WheelStep {
    has dx: f32,
        dy: f32,
        x: f32,
        y: f32;
}

obj ScrollAt {
    has x: f32,
        y: f32,
        max_x: f32,
        max_y: f32;
}

obj Bounds {
    has x: f32,
        y: f32,
        width: f32,
        height: f32;
}

obj RegionView(BoxView) {
    has on_hover: Callable[[bool], None] | None = None,
        on_key: Callable[[KeyPress], bool] | None = None,
        on_focus: Callable[[bool], None] | None = None,
        on_wheel: Callable[[WheelStep], bool] | None = None,
        on_scroll: Callable[[ScrollAt], None] | None = None,
        on_drag: Callable[[DragStep], None] | None = None,
        on_drop: Callable[[list[str]], None] | None = None,
        on_menu: Callable[[PointerAt], None] | None = None,
        on_double_press: Callable[[], None] | None = None,
        on_long_press: Callable[[PointerAt], None] | None = None,
        on_mount: Callable[[], None] | None = None,
        on_layout: Callable[[Bounds], None] | None = None;

    override def base(render: Render) -> El;
}

def Region(
    children: Children,
    id: str,
    style: Style | None = None,
    across: bool = False,
    scroll: bool = False,
    on_hover: Callable[[bool], None] | None = None,
    on_key: Callable[[KeyPress], bool] | None = None,
    on_focus: Callable[[bool], None] | None = None,
    on_wheel: Callable[[WheelStep], bool] | None = None,
    on_scroll: Callable[[ScrollAt], None] | None = None,
    on_drag: Callable[[DragStep], None] | None = None,
    on_drop: Callable[[list[str]], None] | None = None,
    on_menu: Callable[[PointerAt], None] | None = None,
    on_double_press: Callable[[], None] | None = None,
    on_long_press: Callable[[PointerAt], None] | None = None,
    on_mount: Callable[[], None] | None = None,
    on_layout: Callable[[Bounds], None] | None = None,
) -> View;

def:priv key_answer(render: Render, handler: Callable[[KeyPress], bool]) -> Callable[[
    str,
    bool,
    bool,
    bool,
    bool,
], int];

def:priv wheel_answer(
    render: Render, handler: Callable[[WheelStep], bool]
) -> Callable[[f32, f32, f32, f32], int];

def:priv pointer_report(
    render: Render, handler: Callable[[PointerAt], None]
) -> Callable[[f32, f32, f32, f32], int];

def:priv scroll_report(
    render: Render, handler: Callable[[ScrollAt], None]
) -> Callable[[f32, f32, f32, f32], int];

def:priv layout_report(render: Render, handler: Callable[[Bounds], None]) -> Callable[[
    f32,
    f32,
    f32,
    f32,
], int];

def:priv drag_report(render: Render, handler: Callable[[DragStep], None]) -> Callable[[
    int,
    f32,
    f32,
    f32,
    f32,
    f32,
    f32,
    bool,
], int];

def:priv drop_report(render: Render, handler: Callable[[list[str]], None]) -> Callable[[
    str,
], int];
