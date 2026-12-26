impl WidgetView.el(render: Render) -> El {
    build = self.build;
    return styled(build(render), self.style, self.id, render.kit);
}

impl SceneWidgetView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    build = self.build;
    return build(scene, render);
}

impl choices(labels: list[str], details: list[str] = []) -> WidgetOptions {
    options = WidgetOptions.new();
    for i in range(len(labels)) {
        options = options.option(labels[i], details[i] if i < len(details) else "");
    }
    return options;
}

impl Icon(
    name: str, size: float = 16.0, style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return widget_icon(name, size); },
        style=style,
        id=id,
    );
}

impl SvgIcon(
    name: str, svg: str, size: float = 16.0, style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_svg_icon(name, svg, size);
        },
        style=style,
        id=id,
    );
}

impl Badge(
    text: str,
    variant: str = "neutral",
    icon: str = "",
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_badge(render.kit, text, variant, icon);
        },
        style=style,
        id=id,
    );
}

impl Divider(vertical: bool = False, style: Style | None = None) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_divider(render.kit, vertical);
        },
        style=style,
    );
}

impl Callout(
    title: str,
    description: str = "",
    variant: str = "info",
    children: Children = [],
    on_close: Callable[[], None] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View {
    body = as_list(children);
    return WidgetView(
        build=lambda (render: Render) -> El {
            callout = widget_callout(variant, title, description);
            for child in body {
                callout = callout.child(child.el(render));
            }
            close = on_close;
            if close is not None {
                callout = callout_on_close(callout, render.guard(close));
            }
            return callout.build(render.kit);
        },
        style=style,
        id=id,
    );
}

impl Progress(
    value: float | None = None,
    label: str = "",
    show_value: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    shown = -1.0 if value is None else value;
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_progress(render.kit, shown, label, show_value);
        },
        style=style,
        id=id,
    );
}

impl ProgressCircle(
    value: float,
    size: float = 24.0,
    label: str = "",
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_progress_circle(render.kit, value, size, label);
        },
        style=style,
        id=id,
    );
}

impl Spinner(size: float = 16.0, style: Style | None = None, id: str = "") -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_spinner(render.kit, size);
        },
        style=style,
        id=id,
    );
}

impl Loader(size: float = 16.0, style: Style | None = None, id: str = "") -> View {
    return WidgetView(
        build=lambda (render: Render) -> El { return widget_loader(render.kit, size); },
        style=style,
        id=id,
    );
}

impl Skeleton(
    width: float = 120.0,
    height: float = 16.0,
    circle: bool = False,
    lines: int = 1,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_skeleton(render.kit, width, height, circle, lines);
        },
        style=style,
        id=id,
    );
}

impl RollingText(text: str, id: str, style: Style | None = None) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_rolling_text(render.kit, id, text);
        },
        style=style,
    );
}

impl Keybind(
    keys: str, ghost: bool = False, style: Style | None = None, id: str = ""
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_keybind(render.kit, keys, ghost);
        },
        style=style,
        id=id,
    );
}

impl Link(
    text: str,
    on_press: Callable[[], None],
    variant: str = "accent",
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_link(render.kit, text, variant, render.guard(on_press));
        },
        style=style,
        id=id or text,
    );
}

impl IconButton(
    icon: str,
    label: str,
    on_press: Callable[[], None],
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_icon_button(
                render.kit, icon, label, disabled, render.guard(on_press)
            );
        },
        style=style,
        id=id or label,
    );
}

impl Toggle(
    label: str,
    on: bool,
    on_change: Callable[[bool], None],
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_toggle(
                render.kit,
                label,
                on,
                disabled,
                render.guard(lambda { on_change(not on); }),
            );
        },
        style=style,
        id=id or label,
    );
}

impl Checkbox(
    label: str,
    checked: bool,
    on_change: Callable[[bool], None],
    description: str = "",
    indeterminate: bool = False,
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_checkbox(
                render.kit,
                checked,
                indeterminate,
                disabled,
                label,
                description,
                render.guard(lambda { on_change(not checked); }),
            );
        },
        style=style,
        id=id or label,
    );
}

impl Switch(
    label: str,
    checked: bool,
    on_change: Callable[[bool], None],
    description: str = "",
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    key = id or label;
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_switch(
                render.kit,
                key,
                checked,
                disabled,
                label,
                description,
                render.guard(lambda { on_change(not checked); }),
            );
        },
        style=style,
        id=key,
    );
}

impl BoundToggle(
    label: str,
    value: Binding[bool],
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    get = value.get;
    return Toggle(label, get(), value.put, disabled=disabled, style=style, id=id);
}

impl BoundCheckbox(
    label: str,
    value: Binding[bool],
    description: str = "",
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    get = value.get;
    return Checkbox(
        label,
        get(),
        value.put,
        description=description,
        disabled=disabled,
        style=style,
        id=id,
    );
}

impl BoundSwitch(
    label: str,
    value: Binding[bool],
    description: str = "",
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View {
    get = value.get;
    return Switch(
        label,
        get(),
        value.put,
        description=description,
        disabled=disabled,
        style=style,
        id=id,
    );
}

impl RadioGroup(
    options: list[str],
    selected: int,
    on_select: Callable[[int], None],
    id: str,
    label: str = "",
    details: list[str] = [],
    horizontal: bool = False,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_radio_group(
                render.kit,
                id,
                label,
                choices(options, details),
                selected,
                horizontal,
                render.guard1(on_select),
            );
        },
        style=style,
    );
}

impl SegmentedControl(
    options: list[str],
    selected: int,
    on_select: Callable[[int], None],
    id: str,
    label: str = "",
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_segmented(
                render.kit,
                id,
                label,
                choices(options),
                selected,
                False,
                render.guard1(on_select),
            );
        },
        style=style,
    );
}

impl Tabs(
    titles: list[str],
    selected: int,
    on_select: Callable[[int], None],
    children: list[View],
    id: str,
    style: Style | None = None,
) -> View {
    strip = WidgetView(
        build=lambda (render: Render) -> El {
            return widget_segmented(
                render.kit,
                id,
                "",
                choices(titles),
                selected,
                True,
                render.guard1(on_select),
            );
        },
    );
    shown: list[View] = [strip];
    if 0 <= selected < len(children) {
        shown.append(Column([children[selected]], id=f"{id}:panel:{selected}"));
    }
    return Column(children=shown, style=style);
}

impl Slider(
    value: float,
    on_change: Callable[[float], None],
    id: str,
    label: str = "",
    minimum: float = 0.0,
    maximum: float = 1.0,
    step: float = 0.01,
    on_commit: Callable[[float], None] | None = None,
    disabled: bool = False,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_slider(
                render.kit,
                id,
                label,
                value,
                minimum,
                maximum,
                step,
                disabled,
                render.guard2(
                    lambda (now: float, done: bool) {
                        on_change(now);
                        commit = on_commit;
                        if done and commit is not None {
                            commit(now);
                        }
                    },
                ),
            );
        },
        style=style,
    );
}

impl BoundSlider(
    value: Binding[float],
    id: str,
    label: str = "",
    minimum: float = 0.0,
    maximum: float = 1.0,
    step: float = 0.01,
    disabled: bool = False,
    style: Style | None = None,
) -> View {
    get = value.get;
    return Slider(
        get(),
        value.put,
        id,
        label=label,
        minimum=minimum,
        maximum=maximum,
        step=step,
        disabled=disabled,
        style=style,
    );
}

impl RangeSlider(
    low: float,
    high: float,
    on_change: Callable[[float, float], None],
    id: str,
    label: str = "",
    minimum: float = 0.0,
    maximum: float = 1.0,
    step: float = 0.01,
    disabled: bool = False,
    style: Style | None = None,
) -> View {
    return WidgetView(
        build=lambda (render: Render) -> El {
            return widget_range_slider(
                render.kit,
                id,
                label,
                low,
                high,
                minimum,
                maximum,
                step,
                disabled,
                render.guard2(on_change),
            );
        },
        style=style,
    );
}

impl Field(
    label: str,
    control: View,
    prefix: str = "",
    suffix: str = "",
    error: str = "",
    info: bool = False,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            inner = control.place(ComponentScene.new(col().w_full()), render);
            return widget_field(scene, inner, label, prefix, suffix, error, info);
        },
    );
}

impl color_state(me: WindowHooks, name: str, initial: str = "#3366ff") -> StateId {
    held = me.lazy(
        "color:" + name,
        lambda -> StateId {
            color = HexColor(code=initial);
            return widget_color_state(color.code);
        },
    );
    return held.read().clone();
}

impl color_hex(color: StateId) -> str {
    return str(widget_color_hex(color).as_str());
}

impl set_color(color: StateId, hex: str) -> bool {
    return widget_color_set(color, hex);
}

impl ColorPicker(
    color: StateId,
    on_change: Callable[[str], None],
    id: str,
    label: str = "",
    swatches: list[str] = [],
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return widget_color_picker(
                scene,
                id,
                label,
                color,
                choices(swatches),
                render.guard(lambda { on_change(color_hex(color)); }),
            );
        },
    );
}

impl copy_state(me: WindowHooks, name: str) -> StateId {
    held = me.lazy("copy:" + name, lambda -> StateId { return widget_copy_state(); });
    return held.read().clone();
}

impl CopyButton(
    copy: StateId,
    value: str,
    id: str,
    label: str = "",
    show_label: bool = True,
    seconds: float = 2.0,
    on_copy: Callable[[], None] = nothing,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return widget_copy_button(
                scene,
                id,
                value,
                label,
                show_label,
                seconds,
                copy,
                render.guard(on_copy),
            );
        },
    );
}

impl wheel_state(me: WindowHooks, name: str, selected: int = 0) -> StateId {
    held = me.lazy(
        "wheel:" + name, lambda -> StateId { return widget_wheel_state(selected); }
    );
    return held.read().clone();
}

impl WheelPicker(
    wheel: StateId,
    options: list[str],
    selected: int,
    on_select: Callable[[int], None],
    id: str,
    label: str = "",
    width: float = 160.0,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return widget_wheel(
                scene,
                id,
                label,
                wheel,
                choices(options),
                selected,
                width,
                render.guard1(on_select),
            );
        },
    );
}

impl date_wheel_state(
    me: WindowHooks, name: str, year: int, month: int, day: int
) -> StateId {
    held = me.lazy(
        "date:" + name,
        lambda -> StateId {
            date = CalendarDate(year=year, month=month, day=day);
            return widget_date_state(date.year, date.month, date.day);
        },
    );
    return held.read().clone();
}

impl date_wheel_text(date: StateId) -> str {
    return str(widget_date_text(date).as_str());
}

impl DateWheel(date: StateId, on_change: Callable[[str], None], id: str) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return widget_date_wheel(
                scene,
                id,
                date,
                render.guard(lambda { on_change(date_wheel_text(date)); }),
            );
        },
    );
}

impl time_wheel_state(me: WindowHooks, name: str, hour: int, minute: int) -> StateId {
    held = me.lazy(
        "time:" + name,
        lambda -> StateId {
            time = ClockTime(hour=hour, minute=minute);
            return widget_time_state(time.hour, time.minute);
        },
    );
    return held.read().clone();
}

impl time_wheel_text(time: StateId) -> str {
    return str(widget_time_text(time).as_str());
}

impl TimeWheel(
    time: StateId,
    on_change: Callable[[str], None],
    id: str,
    minute_step: int = 1,
    twelve_hour: bool = False,
) -> View {
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return widget_time_wheel(
                scene,
                id,
                time,
                minute_step,
                twelve_hour,
                render.guard(lambda { on_change(time_wheel_text(time)); }),
            );
        },
    );
}

impl tabs_state(me: WindowHooks, name: str) -> StateId {
    held = me.lazy("tabs:" + name, lambda -> StateId { return widget_tabs_state(); });
    return held.read().clone();
}

impl TabStrip(
    tabs: list[DocTab],
    active: str,
    state: StateId,
    on_select: Callable[[str], None],
    on_close: Callable[[str], None],
    on_reorder: Callable[[int, int], None],
    id: str,
) -> View {
    titles = [tab.title for tab in tabs];
    ids = [tab.id for tab in tabs];
    return SceneWidgetView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return widget_tab_strip(
                scene,
                id,
                choices(titles, ids),
                active,
                state,
                render.guard1(on_select),
                render.guard1(on_close),
                render.guard2(on_reorder),
            );
        },
    );
}

impl BoundRadioGroup(
    options: list[str],
    value: Binding[int],
    id: str,
    label: str = "",
    details: list[str] = [],
    horizontal: bool = False,
    style: Style | None = None,
) -> View {
    get = value.get;
    return RadioGroup(
        options,
        get(),
        value.put,
        id,
        label=label,
        details=details,
        horizontal=horizontal,
        style=style,
    );
}

impl BoundSegmentedControl(
    options: list[str],
    value: Binding[int],
    id: str,
    label: str = "",
    style: Style | None = None,
) -> View {
    get = value.get;
    return SegmentedControl(options, get(), value.put, id, label=label, style=style);
}

impl BoundTabs(
    titles: list[str],
    value: Binding[int],
    children: list[View],
    id: str,
    style: Style | None = None,
) -> View {
    get = value.get;
    return Tabs(titles, get(), value.put, children, id, style=style);
}

impl BoundRangeSlider(
    low: Binding[float],
    high: Binding[float],
    id: str,
    label: str = "",
    minimum: float = 0.0,
    maximum: float = 1.0,
    step: float = 0.01,
    disabled: bool = False,
    style: Style | None = None,
) -> View {
    get_low = low.get;
    get_high = high.get;
    return RangeSlider(
        get_low(),
        get_high(),
        lambda (bottom: float, top: float) {
            if bottom != get_low() {
                put = low.put;
                put(bottom);
            }
            if top != get_high() {
                put = high.put;
                put(top);
            }
        },
        id,
        label=label,
        minimum=minimum,
        maximum=maximum,
        step=step,
        disabled=disabled,
        style=style,
    );
}

impl BoundWheelPicker(
    wheel: StateId,
    options: list[str],
    value: Binding[int],
    id: str,
    label: str = "",
    width: float = 160.0,
) -> View {
    get = value.get;
    return WheelPicker(wheel, options, get(), value.put, id, label=label, width=width);
}

impl BoundTabStrip(
    tabs: list[DocTab],
    value: Binding[str],
    state: StateId,
    on_close: Callable[[str], None],
    on_reorder: Callable[[int, int], None],
    id: str,
) -> View {
    get = value.get;
    return TabStrip(tabs, get(), state, value.put, on_close, on_reorder, id);
}
