impl RegionView.base(render: Render) -> El {
    element = super.base(render);
    hover = self.on_hover;
    if hover is not None {
        element = el_on_hover_change(element, render.guard1(hover));
    }
    key = self.on_key;
    focus = self.on_focus;
    if key is not None or focus is not None {
        element = element.focusable(True);
    }
    if key is not None {
        element = region_on_key(element, key_answer(render, key));
    }
    if focus is not None {
        element = el_on_focus_within_change(element, render.guard1(focus));
    }
    wheel = self.on_wheel;
    if wheel is not None {
        element = region_on_wheel(element, wheel_answer(render, wheel));
    }
    scrolled = self.on_scroll;
    if scrolled is not None {
        element = region_on_scroll(element, scroll_report(render, scrolled));
    }
    drag = self.on_drag;
    if drag is not None {
        element = region_on_drag(element, drag_report(render, drag));
    }
    drop = self.on_drop;
    if drop is not None {
        element = region_on_drop_files(element, drop_report(render, drop));
    }
    menu = self.on_menu;
    if menu is not None {
        element = region_on_menu(element, pointer_report(render, menu));
    }
    double_press = self.on_double_press;
    if double_press is not None {
        element = region_on_double_press(element, render.guard(double_press));
    }
    long_press = self.on_long_press;
    if long_press is not None {
        element = region_on_long_press(element, pointer_report(render, long_press));
    }
    mount = self.on_mount;
    if mount is not None {
        element = region_on_mount(element, render.guard(mount));
    }
    layout = self.on_layout;
    if layout is not None {
        element = region_on_layout(element, layout_report(render, layout));
    }
    return element;
}

impl Region(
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
) -> View {
    return RegionView(
        children=as_list(children),
        across=across,
        scrolls=scroll,
        style=style,
        id=id,
        on_hover=on_hover,
        on_key=on_key,
        on_focus=on_focus,
        on_wheel=on_wheel,
        on_scroll=on_scroll,
        on_drag=on_drag,
        on_drop=on_drop,
        on_menu=on_menu,
        on_double_press=on_double_press,
        on_long_press=on_long_press,
        on_mount=on_mount,
        on_layout=on_layout,
    );
}

impl key_answer(render: Render, handler: Callable[[KeyPress], bool]) -> Callable[[
    str,
    bool,
    bool,
    bool,
    bool,
], int] {
    ui = render.ui;
    token = render.token;
    return lambda (key: str, shift: bool, cmd: bool, alt: bool, ctrl: bool) -> int {
        press = KeyPress(key=key, shift=shift, cmd=cmd, alt=alt, ctrl=ctrl);
        return dispatch_event(
            ui, token, lambda -> int { return 1 if handler(press) else 0; }
        );
    };
}

impl wheel_answer(render: Render, handler: Callable[[WheelStep], bool]) -> Callable[[
    f32,
    f32,
    f32,
    f32,
], int] {
    ui = render.ui;
    token = render.token;
    return lambda (dx: f32, dy: f32, x: f32, y: f32) -> int {
        step = WheelStep(dx=dx, dy=dy, x=x, y=y);
        return dispatch_event(
            ui, token, lambda -> int { return 1 if handler(step) else 0; }
        );
    };
}

impl pointer_report(render: Render, handler: Callable[[PointerAt], None]) -> Callable[[
    f32,
    f32,
    f32,
    f32,
], int] {
    tell = render.guard1(handler);
    return lambda (x: f32, y: f32, window_x: f32, window_y: f32) -> int {
        return tell(PointerAt(x=x, y=y, window_x=window_x, window_y=window_y));
    };
}

impl scroll_report(render: Render, handler: Callable[[ScrollAt], None]) -> Callable[[
    f32,
    f32,
    f32,
    f32,
], int] {
    tell = render.guard1(handler);
    return lambda (x: f32, y: f32, max_x: f32, max_y: f32) -> int {
        return tell(ScrollAt(x=x, y=y, max_x=max_x, max_y=max_y));
    };
}

impl layout_report(render: Render, handler: Callable[[Bounds], None]) -> Callable[[
    f32,
    f32,
    f32,
    f32,
], int] {
    tell = render.guard1(handler);
    return lambda (x: f32, y: f32, width: f32, height: f32) -> int {
        return tell(Bounds(x=x, y=y, width=width, height=height));
    };
}

impl drag_report(render: Render, handler: Callable[[DragStep], None]) -> Callable[[
    int,
    f32,
    f32,
    f32,
    f32,
    f32,
    f32,
    bool,
], int] {
    tell = render.guard1(handler);
    return lambda (
        phase: int,
        x: f32,
        y: f32,
        dx: f32,
        dy: f32,
        width: f32,
        height: f32,
        cancelled: bool,
    ) -> int {
        name = "start" if phase == 0 else ("move" if phase == 1 else "end");
        return tell(
            DragStep(
                phase=name,
                x=x,
                y=y,
                dx=dx,
                dy=dy,
                width=width,
                height=height,
                cancelled=cancelled,
            ),
        );
    };
}

impl drop_report(render: Render, handler: Callable[[list[str]], None]) -> Callable[[
    str,
], int] {
    tell = render.guard1(handler);
    return lambda (joined: str) -> int { return tell(joined.split("\x00")); };
}
