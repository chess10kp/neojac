"""Value and display widgets from Rune Kit, as views."""

import from stdjac { Binding }

obj WidgetView(View) {
    has build: Callable[[Render], El],
        style: Style | None = None,
        id: str = "";

    override def el(render: Render) -> El;
}

obj SceneWidgetView(View) {
    has build: Callable[[ComponentScene, Render], ComponentScene];

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj DocTab {
    has id: str,
        title: str;
}

def:priv choices(labels: list[str], details: list[str] = []) -> WidgetOptions;

def Icon(
    name: str, size: float = 16.0, style: Style | None = None, id: str = ""
) -> View;

def SvgIcon(
    name: str, svg: str, size: float = 16.0, style: Style | None = None, id: str = ""
) -> View;

def Badge(
    text: str,
    variant: str = "neutral",
    icon: str = "",
    style: Style | None = None,
    id: str = "",
) -> View;

def Divider(vertical: bool = False, style: Style | None = None) -> View;

def Callout(
    title: str,
    description: str = "",
    variant: str = "info",
    children: Children = [],
    on_close: Callable[[], None] | None = None,
    style: Style | None = None,
    id: str = "",
) -> View;

def Progress(
    value: float | None = None,
    label: str = "",
    show_value: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def ProgressCircle(
    value: float,
    size: float = 24.0,
    label: str = "",
    style: Style | None = None,
    id: str = "",
) -> View;

def Spinner(size: float = 16.0, style: Style | None = None, id: str = "") -> View;

def Loader(size: float = 16.0, style: Style | None = None, id: str = "") -> View;

def Skeleton(
    width: float = 120.0,
    height: float = 16.0,
    circle: bool = False,
    lines: int = 1,
    style: Style | None = None,
    id: str = "",
) -> View;

def RollingText(text: str, id: str, style: Style | None = None) -> View;

def Keybind(
    keys: str, ghost: bool = False, style: Style | None = None, id: str = ""
) -> View;

def Link(
    text: str,
    on_press: Callable[[], None],
    variant: str = "accent",
    style: Style | None = None,
    id: str = "",
) -> View;

def IconButton(
    icon: str,
    label: str,
    on_press: Callable[[], None],
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def Toggle(
    label: str,
    on: bool,
    on_change: Callable[[bool], None],
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def Checkbox(
    label: str,
    checked: bool,
    on_change: Callable[[bool], None],
    description: str = "",
    indeterminate: bool = False,
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def Switch(
    label: str,
    checked: bool,
    on_change: Callable[[bool], None],
    description: str = "",
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def BoundToggle(
    label: str,
    value: Binding[bool],
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def BoundCheckbox(
    label: str,
    value: Binding[bool],
    description: str = "",
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def BoundSwitch(
    label: str,
    value: Binding[bool],
    description: str = "",
    disabled: bool = False,
    style: Style | None = None,
    id: str = "",
) -> View;

def RadioGroup(
    options: list[str],
    selected: int,
    on_select: Callable[[int], None],
    id: str,
    label: str = "",
    details: list[str] = [],
    horizontal: bool = False,
    style: Style | None = None,
) -> View;

def SegmentedControl(
    options: list[str],
    selected: int,
    on_select: Callable[[int], None],
    id: str,
    label: str = "",
    style: Style | None = None,
) -> View;

def Tabs(
    titles: list[str],
    selected: int,
    on_select: Callable[[int], None],
    children: list[View],
    id: str,
    style: Style | None = None,
) -> View;

def Slider(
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
) -> View;

def BoundSlider(
    value: Binding[float],
    id: str,
    label: str = "",
    minimum: float = 0.0,
    maximum: float = 1.0,
    step: float = 0.01,
    disabled: bool = False,
    style: Style | None = None,
) -> View;

def RangeSlider(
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
) -> View;

def Field(
    label: str,
    control: View,
    prefix: str = "",
    suffix: str = "",
    error: str = "",
    info: bool = False,
) -> View;

def color_state(me: WindowHooks, name: str, initial: str = "#3366ff") -> StateId;

def color_hex(color: StateId) -> str;

def set_color(color: StateId, hex: str) -> bool;

def ColorPicker(
    color: StateId,
    on_change: Callable[[str], None],
    id: str,
    label: str = "",
    swatches: list[str] = [],
) -> View;

def copy_state(me: WindowHooks, name: str) -> StateId;

def CopyButton(
    copy: StateId,
    value: str,
    id: str,
    label: str = "",
    show_label: bool = True,
    seconds: float = 2.0,
    on_copy: Callable[[], None] = nothing,
) -> View;

def wheel_state(me: WindowHooks, name: str, selected: int = 0) -> StateId;

def WheelPicker(
    wheel: StateId,
    options: list[str],
    selected: int,
    on_select: Callable[[int], None],
    id: str,
    label: str = "",
    width: float = 160.0,
) -> View;

def date_wheel_state(
    me: WindowHooks, name: str, year: int, month: int, day: int
) -> StateId;

def date_wheel_text(date: StateId) -> str;

def DateWheel(date: StateId, on_change: Callable[[str], None], id: str) -> View;

def time_wheel_state(me: WindowHooks, name: str, hour: int, minute: int) -> StateId;

def time_wheel_text(time: StateId) -> str;

def TimeWheel(
    time: StateId,
    on_change: Callable[[str], None],
    id: str,
    minute_step: int = 1,
    twelve_hour: bool = False,
) -> View;

def tabs_state(me: WindowHooks, name: str) -> StateId;

def TabStrip(
    tabs: list[DocTab],
    active: str,
    state: StateId,
    on_select: Callable[[str], None],
    on_close: Callable[[str], None],
    on_reorder: Callable[[int, int], None],
    id: str,
) -> View;

def BoundRadioGroup(
    options: list[str],
    value: Binding[int],
    id: str,
    label: str = "",
    details: list[str] = [],
    horizontal: bool = False,
    style: Style | None = None,
) -> View;

def BoundSegmentedControl(
    options: list[str],
    value: Binding[int],
    id: str,
    label: str = "",
    style: Style | None = None,
) -> View;

def BoundTabs(
    titles: list[str],
    value: Binding[int],
    children: list[View],
    id: str,
    style: Style | None = None,
) -> View;

def BoundRangeSlider(
    low: Binding[float],
    high: Binding[float],
    id: str,
    label: str = "",
    minimum: float = 0.0,
    maximum: float = 1.0,
    step: float = 0.01,
    disabled: bool = False,
    style: Style | None = None,
) -> View;

def BoundWheelPicker(
    wheel: StateId,
    options: list[str],
    value: Binding[int],
    id: str,
    label: str = "",
    width: float = 160.0,
) -> View;

def BoundTabStrip(
    tabs: list[DocTab],
    value: Binding[str],
    state: StateId,
    on_close: Callable[[str], None],
    on_reorder: Callable[[int, int], None],
    id: str,
) -> View;
