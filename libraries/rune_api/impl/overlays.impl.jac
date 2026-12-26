impl MenuEntry.add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries {
    raise RuntimeError("a menu takes MenuItem, MenuSeparator and MenuHeading");
}

impl MenuItem.add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries {
    out = entries.item(len(ids), self.id, self.label);
    ids.append(self.id);
    if self.shortcut != "" {
        out = out.shortcut(self.shortcut);
    }
    if self.description != "" {
        out = out.description(self.description);
    }
    if self.disabled {
        out = out.disabled();
    }
    if self.danger {
        out = out.danger();
    }
    on = self.checked;
    if on is not None {
        if self.radio {
            out = out.radio(on);
        } else {
            out = out.checkbox(on);
        }
    }
    if len(self.items) > 0 {
        out = out.submenu(entries_of(self.items, ids));
    }
    return out;
}

impl MenuSeparator.add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries {
    return entries.separator();
}

impl MenuHeading.add(entries: OverlayEntries, ids: list[str]) -> OverlayEntries {
    return entries.heading(self.label);
}

impl PlacedView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    return self.build(scene, render);
}

impl entries_of(items: list[MenuEntry], ids: list[str]) -> OverlayEntries {
    out = OverlayEntries.new();
    for item in items {
        out = item.add(out, ids);
    }
    return out;
}

impl choices_of(choices: list[Choice]) -> OverlayChoices {
    out = OverlayChoices.new();
    for item in choices {
        out = out.choice(item.id, item.label, item.detail, item.group, item.disabled);
    }
    return out;
}

impl position_of(choices: list[Choice], id: str) -> int {
    for at in range(len(choices)) {
        if choices[at].id == id {
            return at;
        }
    }
    return -1;
}

impl panel(
    children: list[View], render: Render, across: bool = False
) -> ComponentScene {
    base = col();
    if across {
        base = row().justify_end();
    }
    scene = ComponentScene.new(base.gap(8.0));
    for child in children {
        scene = child.place(scene, render);
    }
    return scene;
}

impl submenus_of(me: WindowHooks) -> StateId {
    return me.lazy(
        "submenus", lambda -> StateId { return overlay_submenus(); }
    ).read().clone();
}

impl Menu(
    id: str,
    trigger: View,
    items: list[MenuEntry],
    open: bool,
    on_close: Callable[[], None],
    on_pick: Callable[[str], None],
    placement: str = "bottom-start",
) -> View {
    with use("Menu", id) as me {
        subs = submenus_of(me);
        return PlacedView(
            build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
                ids: list[str] = [];
                entries = entries_of(items, ids);
                return overlay_menu(
                    scene,
                    subs,
                    id,
                    trigger.el(render),
                    entries,
                    open,
                    placement,
                    render.guard1(lambda (at: int) { on_pick(ids[at]); }),
                    render.guard(on_close),
                );
            },
        );
    }
}

impl ContextMenu(
    id: str,
    area: Children,
    items: list[MenuEntry],
    open: bool,
    on_open: Callable[[], None],
    on_close: Callable[[], None],
    on_pick: Callable[[str], None],
) -> View {
    with use("ContextMenu", id) as me {
        subs = submenus_of(me);
        point = me.lazy(
            "point", lambda -> StateId { return overlay_press_point(); }
        ).read().clone();
        return PlacedView(
            build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
                ids: list[str] = [];
                entries = entries_of(items, ids);
                return overlay_context_menu(
                    scene,
                    point,
                    subs,
                    id,
                    panel(as_list(area), render),
                    entries,
                    open,
                    render.guard(on_open),
                    render.guard1(lambda (at: int) { on_pick(ids[at]); }),
                    render.guard(on_close),
                );
            },
        );
    }
}

impl Menubar(
    id: str,
    menus: list[MenubarMenu],
    open: str,
    on_open_change: Callable[[str], None],
    on_pick: Callable[[str], None],
) -> View {
    with use("Menubar", id) as me {
        subs = submenus_of(me);
        return PlacedView(
            build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
                ids: list[str] = [];
                keys: list[str] = [];
                bar = OverlayBar.new();
                current = -1;
                for menu in menus {
                    if menu.id == open {
                        current = len(keys);
                    }
                    keys.append(menu.id);
                    bar = bar.menu(menu.id, menu.label, entries_of(menu.items, ids));
                }
                return overlay_menubar(
                    scene,
                    subs,
                    id,
                    bar,
                    current,
                    render.guard1(
                        lambda (at: int) {
                            on_open_change(keys[at] if at >= 0 else "");
                        },
                    ),
                    render.guard1(lambda (at: int) { on_pick(ids[at]); }),
                );
            },
        );
    }
}

impl Popover(
    id: str,
    trigger: View,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    title: str = "",
    placement: str = "bottom-start",
    width: float = 0.0,
    arrow: bool = False,
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return overlay_popover(
                scene,
                id,
                title,
                trigger.el(render),
                panel(as_list(children), render),
                open,
                placement,
                f32(width),
                arrow,
                render.guard(on_close),
            );
        },
    );
}

impl Tooltip(
    id: str,
    trigger: View,
    text: str,
    open: bool,
    on_hover: Callable[[bool], None],
    on_close: Callable[[], None],
    placement: str = "top",
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return overlay_tooltip(
                scene,
                id,
                text,
                trigger.el(render),
                open,
                placement,
                render.guard1(on_hover),
                render.guard(on_close),
            );
        },
    );
}

impl HoverCard(
    id: str,
    trigger: View,
    children: Children,
    open: bool,
    on_hover: Callable[[bool], None],
    on_close: Callable[[], None],
    placement: str = "bottom",
    width: float = 0.0,
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return overlay_hover_card(
                scene,
                id,
                trigger.el(render),
                panel(as_list(children), render),
                open,
                placement,
                f32(width),
                render.guard1(on_hover),
                render.later(lambda { on_hover(False); }),
                render.guard(on_close),
            );
        },
    );
}

impl Dialog(
    id: str,
    title: str,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    description: str = "",
    footer: Children = [],
    width: float = 0.0,
    keep_open_outside: bool = False,
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            spec = OverlayDialog.new(id, title).description(description).width(
                f32(width)
            );
            if keep_open_outside {
                spec = spec.keep_open_outside();
            }
            return overlay_dialog(
                scene,
                spec,
                panel(as_list(children), render),
                panel(as_list(footer), render, True),
                open,
                render.guard(on_close),
            );
        },
    );
}

impl AlertDialog(
    id: str,
    title: str,
    description: str,
    open: bool,
    on_confirm: Callable[[], None],
    on_cancel: Callable[[], None],
    confirm: str = "OK",
    cancel: str = "Cancel",
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            buttons: list[View] = [
                Button(cancel, on_press=on_cancel, id=id + "-cancel"),
                Button(confirm, on_press=on_confirm, id=id + "-confirm"),
            ];
            return overlay_dialog(
                scene,
                OverlayDialog.new(id, title).alert().description(description),
                panel([], render),
                panel(buttons, render, True),
                open,
                render.guard(on_cancel),
            );
        },
    );
}

impl Select(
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
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return overlay_select(
                scene,
                id,
                label,
                placeholder,
                choices_of(choices),
                position_of(choices, value),
                open,
                f32(width),
                render.guard(on_toggle),
                render.guard(on_close),
                render.guard1(
                    lambda (at: int) {
                        on_change(choices[at].id);
                        on_close();
                    },
                ),
            );
        },
    );
}

impl PopupList(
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
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return overlay_popup_list(
                scene,
                id,
                label,
                panel(as_list(anchor), render),
                choices_of(choices),
                open,
                position_of(choices, active),
                placement,
                render.guard1(lambda (at: int) { on_active(choices[at].id); }),
                render.guard1(lambda (at: int) { on_pick(choices[at].id); }),
                render.guard(on_close),
            );
        },
    );
}

impl ignore_id(id: str) {}

impl ignore_hover(id: str, inside: bool) {}

impl ToastRegion(
    toasts: list[Toast],
    on_close: Callable[[str], None],
    on_action: Callable[[str], None] = ignore_id,
    on_hover: Callable[[str, bool], None] = ignore_hover,
) -> View {
    return PlacedView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            stack = OverlayToasts.new();
            for at in range(len(toasts)) {
                note = toasts[at];
                stack = stack.toast(at, note.id, note.title);
                if note.description != "" {
                    stack = stack.description(note.description);
                }
                if note.action != "" {
                    stack = stack.action(note.action);
                }
                done = note.progress;
                if done is not None {
                    stack = stack.progress(f32(done));
                }
            }
            ids = [shown.id for shown in toasts];
            return overlay_toasts(
                scene,
                stack,
                render.guard1(lambda (at: int) { on_action(ids[at]); }),
                render.guard1(lambda (at: int) { on_close(ids[at]); }),
                render.guard2(
                    lambda (at: int, inside: bool) { on_hover(ids[at], inside); }
                ),
            );
        },
    );
}

impl Drawer(
    id: str,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    title: str = "",
    right: bool = False,
    width: float = 0.0,
    footer: Children = [],
) -> View {
    with use("Drawer", id) as me {
        state = me.lazy(
            "state", lambda -> StateId { return overlay_drawer_state(); }
        ).read().clone();
        return PlacedView(
            build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
                return overlay_drawer(
                    scene,
                    state,
                    id,
                    title,
                    right,
                    f32(width),
                    panel(as_list(children), render),
                    panel(as_list(footer), render, True),
                    open,
                    render.guard(on_close),
                );
            },
        );
    }
}

impl Sheet(
    id: str,
    children: Children,
    open: bool,
    on_close: Callable[[], None],
    title: str = "",
    description: str = "",
    desktop: str = "dialog",
    trigger: View | None = None,
    footer: Children = [],
) -> View {
    with use("Sheet", id) as me {
        state = me.lazy(
            "state", lambda -> StateId { return overlay_sheet_state(); }
        ).read().clone();
        return PlacedView(
            build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
                anchor = col();
                below = trigger;
                if below is not None {
                    anchor = below.el(render);
                }
                return overlay_sheet(
                    scene,
                    state,
                    id,
                    title,
                    description,
                    desktop,
                    anchor,
                    below is not None,
                    panel(as_list(children), render),
                    panel(as_list(footer), render, True),
                    open,
                    render.guard(on_close),
                );
            },
        );
    }
}

impl BoundSelect(
    id: str,
    label: str,
    choices: list[Choice],
    value: Binding[str],
    open: bool,
    on_toggle: Callable[[], None],
    on_close: Callable[[], None],
    placeholder: str = "Choose",
    width: float = 0.0,
) -> View {
    get = value.get;
    return Select(
        id,
        label,
        choices,
        get(),
        open,
        on_toggle,
        on_close,
        value.put,
        placeholder=placeholder,
        width=width,
    );
}
