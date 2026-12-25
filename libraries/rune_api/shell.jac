"""The window: commands, app events and options, timers, work and further windows."""

def quit_app;

def focus(key: str);

def blur;

def scroll_into_view(key: str);

def scroll_to(key: str, x: float = 0.0, y: float = 0.0);

def scroll_to_bottom(key: str);

def open_url(url: str);

def set_title(title: str);

def minimize;

def toggle_maximized;

def set_full_screen(on: bool);

def toggle_full_screen;

def resize(width: float, height: float);

def size_limits(
    min_width: float = 0.0,
    min_height: float = 0.0,
    max_width: float = 0.0,
    max_height: float = 0.0,
);

def close_window;

def focus_window(key: str);

def copy_text(text: str);

def announce(text: str, urgent: bool = False);

def later(me: WindowHooks, run: Callable[[], None]) -> int;

def read_clipboard(me: WindowHooks, done: Callable[[str], None]);

def popup_menu(
    me: WindowHooks,
    items: list[tuple[str, str]],
    on_pick: Callable[[str], None],
    anchor: str = "",
    at: tuple[float, float] | None = None,
);

def:priv answered(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    failed: Callable[[str], None] | None,
) -> Callable[[ShellPaths], int];

def:priv filter_lines(filters: dict[str, list[str]]) -> str;

def open_files(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    title: str = "",
    directory: str = "",
    filters: dict[str, list[str]] = {},
    multiple: bool = True,
    failed: Callable[[str], None] | None = None,
);

def open_folder(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    title: str = "",
    directory: str = "",
    multiple: bool = False,
    failed: Callable[[str], None] | None = None,
);

def save_file(
    me: WindowHooks,
    done: Callable[[list[str]], None],
    title: str = "",
    directory: str = "",
    file_name: str = "",
    filters: dict[str, list[str]] = {},
    failed: Callable[[str], None] | None = None,
);

def min_size(width: float, height: float);

def app_menu(items: list[tuple[str, str, str, str]]);

def global_shortcut(accelerator: str, id: str);

def tray(
    id: str, items: list[tuple[str, str]] = [], icon_name: str = "", tooltip: str = ""
);

obj Latest {
    has value: any;
}

def:priv latest(me: WindowHooks, name: str, value: any) -> Latest;

def:priv listen(me: WindowHooks, kind: str, heard: Callable[[ShellEvent], None]);

def on_menu(me: WindowHooks, handler: Callable[[str], None]);

def on_shortcut(me: WindowHooks, handler: Callable[[str], None]);

def on_tray(me: WindowHooks, handler: Callable[[str], None]);

def on_open_url(me: WindowHooks, handler: Callable[[str], None]);

def on_open_files(me: WindowHooks, handler: Callable[[list[str]], None]);

def on_app_error(me: WindowHooks, handler: Callable[[str], None]);

def on_app_key(me: WindowHooks, handler: Callable[[KeyEvent], bool]);

def key_name(key: KeyEvent) -> str;

def:priv timed(
    me: WindowHooks, name: str, seconds: float, repeat: bool, run: Callable[[], None]
);

def after(me: WindowHooks, name: str, seconds: float, run: Callable[[], None]);

def every(me: WindowHooks, name: str, seconds: float, run: Callable[[], None]);

def:priv job_run(job: int, work: imm Callable[[], any]) -> any;

def run_background(
    me: WindowHooks,
    work: imm Callable[[], any],
    done: Callable[[any], None],
    failed: Callable[[Exception], None] | None = None,
) -> int;

def use_background(
    me: WindowHooks,
    name: str,
    deps: list[any],
    work: imm Callable[[], any],
    done: Callable[[any], None],
    failed: Callable[[Exception], None] | None = None,
);

obj WindowView(View) {
    has key: str,
        title: str,
        width: float,
        height: float,
        children: list[View],
        on_close: Callable[[], None] | None;

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

def Window(
    key: str,
    title: str,
    children: Children,
    width: float = 480.0,
    height: float = 320.0,
    on_close: Callable[[], None] | None = None,
) -> View;
