"""The gallery's shell page."""

import from rune_api.ui {
    View,
    Style,
    Column,
    Row,
    Text,
    Button,
    TextBox,
    text_of,
    use,
    WindowHooks,
}
import from rune_api.native { KeyEvent }
import from rune_api.shell {
    Window,
    after,
    announce,
    app_menu,
    blur,
    copy_text,
    every,
    focus,
    focus_window,
    global_shortcut,
    key_name,
    min_size,
    minimize,
    on_app_error,
    on_app_key,
    on_menu,
    on_open_files,
    on_open_url,
    on_shortcut,
    on_tray,
    open_files,
    open_folder,
    open_url,
    popup_menu,
    quit_app,
    read_clipboard,
    resize,
    run_background,
    save_file,
    scroll_into_view,
    scroll_to,
    scroll_to_bottom,
    set_full_screen,
    set_title,
    size_limits,
    toggle_full_screen,
    toggle_maximized,
    tray,
    use_background,
}

glob tight = Style(gap=4.0),
     panel = Style(gap=4.0, height=72.0);

def total_of(limit: int) -> int;

def declare_app_options;

def listen_to_app(me: WindowHooks);

def Ticker -> View;

def Commands(me: WindowHooks) -> View;

def Dialogs(me: WindowHooks) -> View;

def shell_page -> View;
