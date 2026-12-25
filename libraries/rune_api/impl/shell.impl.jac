impl quit_app {
    shell_quit();
}

impl focus(key: str) {
    shell_focus(key);
}

impl blur {
    shell_blur();
}

impl scroll_into_view(key: str) {
    shell_scroll_into_view(key);
}

impl scroll_to(key: str, x: float = 0.0, y: float = 0.0) {
    shell_scroll_to(key, x, y);
}

impl scroll_to_bottom(key: str) {
    shell_scroll_to_bottom(key);
}

impl open_url(url: str) {
    shell_open_url(url);
}

impl set_title(title: str) {
    shell_set_title(title);
}

impl minimize {
    shell_minimize();
}

impl toggle_maximized {
    shell_toggle_maximized();
}

impl set_full_screen(on: bool) {
    shell_set_full_screen(on);
}

impl toggle_full_screen {
    shell_toggle_full_screen();
}

impl resize(width: float, height: float) {
    shell_resize(width, height);
}

impl size_limits(
    min_width: float = 0.0,
    min_height: float = 0.0,
    max_width: float = 0.0,
    max_height: float = 0.0,
) {
    shell_size_limits(min_width, min_height, max_width, max_height);
}

impl close_window {
    shell_close_window();
}

impl focus_window(key: str) {
    shell_focus_window(key);
}

impl copy_text(text: str) {
    shell_copy(text);
}

impl announce(text: str, urgent: bool = False) {
    shell_announce(text, urgent);
}

impl later(me: WindowHooks, run: Callable[[], None]) -> int {
    return dispatch_event(
        me.ui,
        me.ui.installed,
        lambda -> int {
            run();
            return 1;
        },
    );
}

impl read_clipboard(me: WindowHooks, done: Callable[[str], None]) {
    shell_read_clipboard(
        lambda (text: str) -> int { return later(me, lambda { done(text); }); }
    );
}

impl popup_menu(
    me: WindowHooks,
    items: list[tuple[str, str]],
    on_pick: Callable[[str], None],
    anchor: str = "",
    at: tuple[float, float] | None = None,
) {
    menu = PopupMenu.new();
    for (id, title) in items {
        if id == "" {
            menu = menu.separator();
        } else {
            menu = menu.item(PopupItem.new(id, title));
        }
    }
    picked = lambda (id: str) -> int { return later(me, lambda { on_pick(id); }); };
    if at is None {
        shell_popup_menu(menu, anchor, picked);
    } else {
        (x, y) = at;
        shell_popup_menu_at(menu, x, y, picked);
    }
}

impl answered(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    failed: Callable[[str], None] | None,
) -> Callable[[ShellPaths], int] {
    return lambda (answer: ShellPaths) -> int {
        error = str(answer.error().as_str());
        paths = [str(answer.path(at).as_str()) for at in range(answer.count())];
        return later(
            me,
            lambda {
                if error != "" and failed is not None {
                    failed(error);
                } else {
                    done(paths);
                }
            },
        );
    };
}

impl filter_lines(filters: dict[str, list[str]]) -> str {
    return "\n".join([name + ":" + ",".join(filters[name]) for name in filters]);
}

impl open_files(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    title: str = "",
    directory: str = "",
    filters: dict[str, list[str]] = {},
    multiple: bool = True,
    failed: Callable[[str], None] | None = None,
) {
    shell_open_file_dialog(
        title, directory, filter_lines(filters), multiple, answered(me, done, failed)
    );
}

impl open_folder(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    title: str = "",
    directory: str = "",
    multiple: bool = False,
    failed: Callable[[str], None] | None = None,
) {
    shell_open_folder_dialog(title, directory, multiple, answered(me, done, failed));
}

impl save_file(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    title: str = "",
    directory: str = "",
    file_name: str = "",
    filters: dict[str, list[str]] = {},
    failed: Callable[[str], None] | None = None,
) {
    shell_save_file_dialog(
        title, directory, file_name, filter_lines(filters), answered(me, done, failed)
    );
}

impl min_size(width: float, height: float) {
    shell_min_size(width, height);
}

impl app_menu(items: list[tuple[str, str, str, str]]) {
    shell_menu_clear();
    for (menu, id, title, accelerator) in items {
        shell_menu_item(menu, id, title, accelerator);
    }
}

impl global_shortcut(accelerator: str, id: str) {
    shell_global_shortcut(accelerator, id);
}

impl tray(
    id: str, items: list[tuple[str, str]] = [], icon_name: str = "", tooltip: str = ""
) {
    shell_tray(id, tooltip, icon_name);
    for (item, label) in items {
        shell_tray_item(item, label);
    }
}

impl latest(me: WindowHooks, name: str, value: any) -> Latest {
    kept = me.lazy("latest:" + name, lambda -> Latest { return Latest(value=value); });
    holder = kept.read();
    holder.value = value;
    return holder;
}

impl listen(me: WindowHooks, kind: str, heard: Callable[[ShellEvent], None]) {
    enter = lambda -> Callable[[], None] {
        id = shell_listen(
            kind,
            lambda (event: ShellEvent) -> int {
                return later(me, lambda { heard(event); });
            },
        );
        return lambda { shell_unlisten(id); };
    };
    me.effect("listen:" + kind, [], enter);
}

impl on_menu(me: WindowHooks, handler: Callable[[str], None]) {
    holder = latest(me, "menu", handler);
    listen(
        me,
        "menu",
        lambda (event: ShellEvent) {
            run: Callable[[str], None] = holder.value;
            run(str(event.id().as_str()));
        },
    );
}

impl on_shortcut(me: WindowHooks, handler: Callable[[str], None]) {
    holder = latest(me, "shortcut", handler);
    listen(
        me,
        "shortcut",
        lambda (event: ShellEvent) {
            run: Callable[[str], None] = holder.value;
            run(str(event.id().as_str()));
        },
    );
}

impl on_tray(me: WindowHooks, handler: Callable[[str], None]) {
    holder = latest(me, "tray", handler);
    listen(
        me,
        "tray",
        lambda (event: ShellEvent) {
            run: Callable[[str], None] = holder.value;
            run(str(event.id().as_str()));
        },
    );
}

impl on_open_url(me: WindowHooks, handler: Callable[[str], None]) {
    holder = latest(me, "open_url", handler);
    listen(
        me,
        "open_url",
        lambda (event: ShellEvent) {
            run: Callable[[str], None] = holder.value;
            run(str(event.id().as_str()));
        },
    );
}

impl on_open_files(me: WindowHooks, handler: Callable[[list[str]], None]) {
    holder = latest(me, "open_files", handler);
    listen(
        me,
        "open_files",
        lambda (event: ShellEvent) {
            run: Callable[[list[str]], None] = holder.value;
            run([str(event.path(at).as_str()) for at in range(event.path_count())]);
        },
    );
}

impl on_app_error(me: WindowHooks, handler: Callable[[str], None]) {
    holder = latest(me, "app_error", handler);
    listen(
        me,
        "app_error",
        lambda (event: ShellEvent) {
            run: Callable[[str], None] = holder.value;
            run(str(event.id().as_str()));
        },
    );
}

impl on_app_key(me: WindowHooks, handler: Callable[[KeyEvent], bool]) {
    holder = latest(me, "key", handler);
    enter = lambda -> Callable[[], None] {
        id = shell_listen_keys(
            lambda (key: KeyEvent) -> int {
                run: Callable[[KeyEvent], bool] = holder.value;
                return dispatch_event(
                    me.ui,
                    me.ui.installed,
                    lambda -> int { return 1 if run(key) else 0; },
                );
            },
        );
        return lambda { shell_unlisten(id); };
    };
    me.effect("listen:key", [], enter);
}

impl key_name(key: KeyEvent) -> str {
    return str(shell_key_name(key).as_str());
}

impl timed(
    me: WindowHooks, name: str, seconds: float, repeat: bool, run: Callable[[], None]
) {
    holder = latest(me, "timer:" + name, run);
    enter = lambda -> Callable[[], None] {
        id = shell_timer(
            seconds,
            repeat,
            lambda -> int {
                due: Callable[[], None] = holder.value;
                return later(me, due);
            },
        );
        return lambda { shell_timer_cancel(id); };
    };
    me.effect("timer:" + name, [seconds, repeat], enter);
}

impl after(me: WindowHooks, name: str, seconds: float, run: Callable[[], None]) {
    timed(me, name, seconds, False, run);
}

impl every(me: WindowHooks, name: str, seconds: float, run: Callable[[], None]) {
    timed(me, name, seconds, True, run);
}

impl job_run(job: int, work: imm Callable[[], any]) -> any {
    try {
        return work();
    } finally {
        shell_job_done(job);
    }
}

impl run_background(
    me: WindowHooks,
    work: imm Callable[[], any],
    done: Callable[[any], None],
    failed: Callable[[Exception], None] | None = None,
) -> int {
    job = shell_job_new();
    task = flow job_run(job, work);
    shell_job_then(
        job,
        lambda -> int {
            return later(
                me,
                lambda {
                    try {
                        result = wait task;
                    } except Exception as error {
                        if failed is None {
                            raise;
                        }
                        failed(error);
                        return;
                    }
                    done(result);
                },
            );
        },
    );
    return job;
}

impl use_background(
    me: WindowHooks,
    name: str,
    deps: list[any],
    work: imm Callable[[], any],
    done: Callable[[any], None],
    failed: Callable[[Exception], None] | None = None,
) {
    enter = lambda -> Callable[[], None] {
        job = run_background(me, work, done, failed);
        return lambda { shell_job_cancel(job); };
    };
    me.effect("job:" + name, deps, enter);
}

impl WindowView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    content = ComponentScene.new(col().w_full().h_full());
    for child in self.children {
        content = child.place(content, render);
    }
    close = self.on_close;
    controlled = close is not None;
    heard: Callable[[], None] = nothing;
    if close is not None {
        heard = close;
    }
    return scene.window(
        self.key,
        self.title,
        self.width,
        self.height,
        content,
        controlled,
        render.guard(heard),
    );
}

impl Window(
    key: str,
    title: str,
    children: Children,
    width: float = 480.0,
    height: float = 320.0,
    on_close: Callable[[], None] | None = None,
) -> View {
    return WindowView(
        key=key,
        title=title,
        width=width,
        height=height,
        children=as_list(children),
        on_close=on_close,
    );
}
