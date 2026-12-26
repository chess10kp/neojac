"""Menus, popovers, dialogs, selects, drawers and sheets."""

import from stdjac { Binding }

obj MenuEntry {
    def add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries;
}

obj MenuItem(MenuEntry) {
    has id: str,
        label: str,
        shortcut: str = "",
        description: str = "",
        disabled: bool = False,
        danger: bool = False,
        checked: bool | None = None,
        radio: bool = False,
        items: list[MenuEntry] = [];

    override def add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries;
}

obj MenuSeparator(MenuEntry) {
    override def add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries;
}

obj MenuHeading(MenuEntry) {
    has label: str;

    override def add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries;
}

obj MenubarMenu {
    has id: str,
        label: str,
        items: list[MenuEntry];
}

obj Choice {
    has id: str,
        label: str,
        detail: str = "",
        group: str = "",
        disabled: bool = False;
}

obj Toast {
    has id: str,
        title: str,
        description: str = "",
        action: str = "",
        progress: float | None = None;
}

obj PlacedView(View) {
    has build: Callable[[ComponentScene, Render], ComponentScene];

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

def:priv entries_of(items: list[MenuEntry], ids: list[str]) -> OverlayEntries;

def:priv choices_of(choices: list[Choice]) -> OverlayChoices;

def:priv position_of(choices: list[Choice], id: str) -> int;

def:priv panel(
    children: list[View], render: Render, across: bool = False
) -> ComponentScene;

def:priv submenus_of(me: WindowHooks) -> StateId;

def Menu(
    id: str,
    trigger: View,
    items: list[MenuEntry],
    open: bool,
    on_close: Callable[[], None],
    on_pick: Callable[[str], None],
    placement: str = "bottom-start",
) -> View;

def ContextMenu(
    id: str,
    area: Children,
    items: list[MenuEntry],
    open: bool,
    on_open: Callable[[], None],
    on_close: Callable[[], None],
    on_pick: Callable[[str], None],
) -> View;

def Menubar(
    id: str,
    menus: list[MenubarMenu],
    open: str,
    on_open_change: Callable[[str], None],
    on_pick: Callable[[str], None],
) -> View;

def Popover(
    id: str,
    trigger: View,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    title: str = "",
    placement: str = "bottom-start",
    width: float = 0.0,
    arrow: bool = False,
) -> View;

def Tooltip(
    id: str,
    trigger: View,
    text: str,
    open: bool,
    on_hover: Callable[[bool], None],
    on_close: Callable[[], None],
    placement: str = "top",
) -> View;

def HoverCard(
    id: str,
    trigger: View,
    children: Children,
    open: bool,
    on_hover: Callable[[bool], None],
    on_close: Callable[[], None],
    placement: str = "bottom",
    width: float = 0.0,
) -> View;

def Dialog(
    id: str,
    title: str,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    description: str = "",
    footer: Children = [],
    width: float = 0.0,
    keep_open_outside: bool = False,
) -> View;

def AlertDialog(
    id: str,
    title: str,
    description: str,
    open: bool,
    on_confirm: Callable[[], None],
    on_cancel: Callable[[], None],
    confirm: str = "OK",
    cancel: str = "Cancel",
) -> View;

def Select(
    id: str,
    label: str,
    choices: list[Choice],
    value: str,
    open: bool,
    on_toggle: Callable[[], None],
    on_close: Callable[[], None],
    on_change: Callable[[str], None],
    placeholder: str = "Choose",
    width: float = 0.0,
) -> View;

def PopupList(
    id: str,
    label: str,
    anchor: Children,
    choices: list[Choice],
    open: bool,
    active: str,
    on_active: Callable[[str], None],
    on_pick: Callable[[str], None],
    on_close: Callable[[], None],
    placement: str = "bottom-start",
) -> View;

def:priv ignore_id(id: str);

def:priv ignore_hover(id: str, inside: bool);

def ToastRegion(
    toasts: list[Toast],
    on_close: Callable[[str], None],
    on_action: Callable[[str], None] = ignore_id,
    on_hover: Callable[[str, bool], None] = ignore_hover,
) -> View;

def Drawer(
    id: str,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    title: str = "",
    right: bool = False,
    width: float = 0.0,
    footer: Children = [],
) -> View;

def Sheet(
    id: str,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    title: str = "",
    description: str = "",
    desktop: str = "dialog",
    trigger: View | None = None,
    footer: Children = [],
) -> View;

def BoundSelect(
    id: str,
    label: str,
    choices: list[Choice],
    value: Binding[str],
    open: bool,
    on_toggle: Callable[[], None],
    on_close: Callable[[], None],
    placeholder: str = "Choose",
    width: float = 0.0,
) -> View;
