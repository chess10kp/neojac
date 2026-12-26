"""The gallery's widgets page."""

import from rune_api.ui {
    View,
    Style,
    Column,
    Row,
    Button,
    Text,
    TextBox,
    WindowHooks,
    use,
    text_of,
}
import from rune_api.kit { KitBadge, KitHeadlessCombobox, KitTooltip }
import from rune_api.inputs { combobox_state }
import from rune_api.native { Tooltip, ComboData, ErasedCombobox, rune_text }
import from rune_api.widgets {
    Icon,
    SvgIcon,
    Badge,
    Note,
    Divider,
    Callout,
    Progress,
    ProgressCircle,
    Spinner,
    Loader,
    Skeleton,
    RollingText,
    Keybind,
    Link,
    IconButton,
    Toggle,
    Checkbox,
    Switch,
    RadioGroup,
    SegmentedControl,
    Tabs,
    Slider,
    RangeSlider,
    Field,
    ColorPicker,
    CopyButton,
    WheelPicker,
    DateWheel,
    TimeWheel,
    TabStrip,
    DocTab,
    color_state,
    color_hex,
    set_color,
    copy_state,
    wheel_state,
    date_wheel_state,
    date_wheel_text,
    time_wheel_state,
    time_wheel_text,
    tabs_state,
}

glob page = Style(gap=10.0),
     line = Style(gap=12.0, center=True),
     wheels = Style(width=360.0),
     square = "<svg viewBox=\"0 0 16 16\"><rect x=\"2\" y=\"2\" width=\"12\" "
         "height=\"12\" fill=\"currentColor\"/></svg>";

def display_section(me: WindowHooks) -> View;

def fruit_data -> ComboData;

def choice_section(me: WindowHooks) -> View;

def slider_section(me: WindowHooks) -> View;

def picker_section(me: WindowHooks) -> View;

def wheel_section(me: WindowHooks) -> View;

def strip_section(me: WindowHooks) -> View;

def widgets_page -> View;
