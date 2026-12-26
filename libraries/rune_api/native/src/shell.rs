//! Window control: the app's options, commands on the window, events of the app as a whole,
//! timers, background work and further windows.
//!
//! Everything here but `shell_job_done` runs on the UI thread, where Jac renders, handles
//! events and runs effects.

use std::cell::RefCell;
use std::collections::HashMap;
use std::path::PathBuf;
use std::rc::Rc;
use std::result::Result;
use std::sync::Mutex;
use std::sync::atomic::{AtomicI64, Ordering};
use std::time::Duration;

use rune::{
    AppHandle, CloseResponse, FileDialogOptions, LiveRegion, MenuItem, PopupAnchor, PopupMenuRequest,
    SharedWindowSpec, Shortcut, Tray, TrayEvent, TrayIcon, TrayItem, TraySpec, Waker, WindowHandle,
};

use super::*;
use crate::commands::{command, forget_window};
use crate::scene::SceneWindow;

/// An event of the app as a whole: a menu, shortcut or tray pick, a link or files the system
/// opened with the app, or a failure of one of these.
#[derive(Clone)]
pub struct ShellEvent {
    id: String,
    paths: Vec<String>,
}

impl ShellEvent {
    /// The item's id, the link, or the failure's text.
    pub fn id(&self) -> String {
        self.id.clone()
    }

    pub fn path_count(&self) -> i64 {
        self.paths.len() as i64
    }

    pub fn path(&self, at: i64) -> String {
        self.paths[at as usize].clone()
    }
}

/// What a file dialog answered: the chosen paths, none when cancelled, or why none could show.
#[derive(Clone)]
pub struct ShellPaths {
    paths: Vec<String>,
    error: String,
}

impl ShellPaths {
    pub fn count(&self) -> i64 {
        self.paths.len() as i64
    }

    pub fn path(&self, at: i64) -> String {
        self.paths[at as usize].clone()
    }

    pub fn error(&self) -> String {
        self.error.clone()
    }
}

type Listener = Rc<dyn Fn(ShellEvent) -> i64>;
type KeyListener = Rc<dyn Fn(KeyEvent) -> i64>;
type Run = Rc<dyn Fn() -> i64>;

struct Timer {
    id: i64,
    delay: f64,
    repeat: bool,
    /// The frame clock it fires at, set by the first poll that sees it.
    due: Option<f64>,
    run: Run,
}

struct MenuEntry {
    menu: String,
    /// Empty for a separator.
    id: String,
    title: String,
    accelerator: String,
}

#[derive(Default)]
struct TrayPlan {
    id: String,
    tooltip: String,
    icon_name: String,
    items: Vec<(String, String)>,
}

struct OpenWindow {
    handle: WindowHandle,
    title: String,
}

#[derive(Default)]
struct Shell {
    last_id: i64,
    listeners: Vec<(i64, String, Listener)>,
    keys: Vec<(i64, KeyListener)>,
    timers: Vec<Timer>,
    jobs: Vec<(i64, Box<dyn FnOnce() -> i64>)>,
    min_size: Option<(f32, f32)>,
    menu: Vec<MenuEntry>,
    menu_stale: bool,
    shortcuts: Vec<(String, String)>,
    registered: usize,
    tray_plan: Option<TrayPlan>,
    tray: Option<Tray>,
    handle: Option<AppHandle<App>>,
    windows: HashMap<String, OpenWindow>,
}

thread_local! {
    static SHELL: RefCell<Shell> = RefCell::new(Shell::default());
}

static JOB_IDS: AtomicI64 = AtomicI64::new(0);
static JOBS_DONE: Mutex<Vec<i64>> = Mutex::new(Vec::new());
static TRAY_PICKS: Mutex<Vec<(&'static str, String)>> = Mutex::new(Vec::new());
static WAKER: Mutex<Option<Waker>> = Mutex::new(None);

fn shell<R>(call: impl FnOnce(&mut Shell) -> R) -> R {
    SHELL.with(|shell| call(&mut shell.borrow_mut()))
}

fn next_id(shell: &mut Shell) -> i64 {
    shell.last_id += 1;
    shell.last_id
}

/// Wakes the window's poll from any thread.
pub(crate) fn wake() {
    let waker = WAKER.lock().unwrap().clone();
    if let Some(waker) = waker {
        waker();
    }
}

pub(crate) fn setup(_app: &mut App, waker: Waker) {
    *WAKER.lock().unwrap() = Some(waker);
}

// --- commands ----------------------------------------------------------------

pub fn shell_quit() {
    command(|_, tx| tx.quit());
}

/// Focuses the element keyed `key`, once it is shown.
pub fn shell_focus(key: &str) {
    let key = key.to_string();
    command(move |_, tx| tx.focus_when_shown(key, true));
}

pub fn shell_blur() {
    command(|_, tx| tx.blur());
}

pub fn shell_scroll_into_view(key: &str) {
    let key = key.to_string();
    command(move |_, tx| tx.scroll_into_view(key));
}

pub fn shell_scroll_to(key: &str, x: f64, y: f64) {
    let key = key.to_string();
    command(move |_, tx| tx.scroll_to(key, x as f32, y as f32));
}

pub fn shell_scroll_to_bottom(key: &str) {
    let key = key.to_string();
    command(move |_, tx| tx.scroll_to_bottom(key));
}

/// Opens a web or mail link in the system's handler; a refused link is an `app_error` event.
pub fn shell_open_url(url: &str) {
    let url = url.to_string();
    command(move |app, tx| {
        if let Err(error) = tx.open_url(&url) {
            report(app, tx, error.to_string());
        }
    });
}

pub fn shell_set_title(title: &str) {
    let title = title.to_string();
    command(move |_, tx| tx.set_title(title));
}

pub fn shell_minimize() {
    command(|_, tx| tx.minimize());
}

pub fn shell_toggle_maximized() {
    command(|_, tx| tx.toggle_maximized());
}

pub fn shell_set_full_screen(on: bool) {
    command(move |_, tx| tx.set_full_screen(on));
}

pub fn shell_toggle_full_screen() {
    command(|_, tx| tx.toggle_full_screen());
}

pub fn shell_resize(width: f64, height: f64) {
    command(move |_, tx| tx.resize_window((width as f32, height as f32)));
}

/// Limits the window's size; a pair with a zero is no limit.
pub fn shell_size_limits(min_width: f64, min_height: f64, max_width: f64, max_height: f64) {
    let pair = |w: f64, h: f64| (w > 0.0 && h > 0.0).then_some((w as f32, h as f32));
    let (min, max) = (pair(min_width, min_height), pair(max_width, max_height));
    command(move |_, tx| tx.set_window_size_limits(min, max));
}

pub fn shell_close_window() {
    command(|_, tx| tx.close_window());
}

pub fn shell_focus_window(key: &str) {
    let key = key.to_string();
    command(move |_, tx| tx.focus_window(key));
}

pub fn shell_copy(text: &str) {
    let text = text.to_string();
    command(move |_, tx| tx.copy(text));
}

/// Gives `done` the clipboard's plain text.
pub fn shell_read_clipboard(done: impl Fn(&str) -> i64 + 'static) {
    command(move |_, tx| {
        tx.read_clipboard(move |app: &mut App, content, tx| {
            let text = content.text().to_string();
            deliver(app, Some(tx), || done(&text));
        });
    });
}

/// Says `text` through the screen reader.
pub fn shell_announce(text: &str, urgent: bool) {
    let text = text.to_string();
    let how = if urgent { LiveRegion::Assertive } else { LiveRegion::Polite };
    command(move |_, tx| tx.announce(text, how));
}

/// Opens a native pop-up menu below the element keyed `anchor`; `done` gets the picked id,
/// empty when dismissed.
pub fn shell_popup_menu(menu: PopupMenu, anchor: &str, done: impl Fn(&str) -> i64 + 'static) {
    popup(menu, PopupAnchor::Key(anchor.to_string()), done);
}

/// `shell_popup_menu` at a point of the window.
pub fn shell_popup_menu_at(menu: PopupMenu, x: f64, y: f64, done: impl Fn(&str) -> i64 + 'static) {
    popup(menu, PopupAnchor::Point(x as f32, y as f32), done);
}

fn popup(menu: PopupMenu, anchor: PopupAnchor, done: impl Fn(&str) -> i64 + 'static) {
    command(move |_, tx| {
        tx.popup_menu(menu, anchor, move |app: &mut App, picked, tx| {
            let picked = picked.unwrap_or_default().to_string();
            deliver(app, Some(tx), || done(&picked));
        });
    });
}

/// Keeps the menu request Rune asks the app to draw, where there is no native pop-up menu.
fn show_popup(app: &mut App, request: PopupMenuRequest, _tx: &mut Tx) {
    app.popup = Some(request);
}

/// Draws the open pop-up menu above the window.
pub(crate) fn popup_overlay(app: &App, cx: &Cx<App>, layer: &mut Vec<El>) {
    let Some(request) = app.popup.as_ref().filter(|request| request.is_open()) else { return };
    if cx.window_key().is_some_and(|key| key != "main") {
        return;
    }
    rune_kit::Menu::from_popup_menu("shell-popup", request, |app: &mut App, picked, tx: &mut Tx| {
        app.popup = None;
        tx.resolve_popup_menu(picked);
    })
    .build_overlay(&app.kit, layer);
}

/// Draws the declared app menu atop the main window where the system shows none, as most Linux
/// desktops do not. Its accelerators work while it is drawn.
pub(crate) fn menu_bar(app: &App, cx: &Cx<App>, layer: &mut Vec<El>) -> Option<El> {
    if cx.has_native_menubar() || cx.window_key().is_some_and(|key| key != "main") {
        return None;
    }
    // A bad accelerator was reported when the menu was installed.
    let items = shell(|shell| menu_items(&shell.menu, &mut Vec::new()));
    if items.is_empty() {
        return None;
    }
    rune_kit::native_menu_bar("shell-menubar", &items, &app.menubar, menubar_state, cx, &app.kit, layer)
}

fn menubar_state(app: &mut App) -> &mut rune_kit::MenubarState {
    &mut app.menubar
}

// --- file dialogs ------------------------------------------------------------

/// `filters` is one filter a line, `name:ext,ext`.
fn dialog_options(title: &str, directory: &str, file_name: &str, filters: &str) -> FileDialogOptions {
    let mut options = FileDialogOptions {
        title: title.to_string(),
        directory: (!directory.is_empty()).then(|| PathBuf::from(directory)),
        file_name: (!file_name.is_empty()).then(|| file_name.to_string()),
        ..Default::default()
    };
    for line in filters.lines() {
        if let Some((name, extensions)) = line.split_once(':') {
            let extensions: Vec<String> = extensions.split(',').map(str::to_string).collect();
            options.filters.push((name.to_string(), extensions));
        }
    }
    options
}

fn answered<E: std::fmt::Display>(
    app: &mut App,
    tx: &mut Tx,
    result: Result<Option<Vec<PathBuf>>, E>,
    done: &dyn Fn(ShellPaths) -> i64,
) {
    let answer = match result {
        Ok(paths) => ShellPaths {
            paths: paths.unwrap_or_default().iter().map(|path| path.to_string_lossy().into_owned()).collect(),
            error: String::new(),
        },
        Err(error) => ShellPaths { paths: Vec::new(), error: error.to_string() },
    };
    deliver(app, Some(tx), || done(answer));
}

pub fn shell_open_file_dialog(
    title: &str,
    directory: &str,
    filters: &str,
    multiple: bool,
    done: impl Fn(ShellPaths) -> i64 + 'static,
) {
    let options = dialog_options(title, directory, "", filters);
    command(move |_, tx| {
        if multiple {
            tx.open_files(options, move |app: &mut App, result, tx| answered(app, tx, result, &done));
        } else {
            tx.open_file(options, move |app: &mut App, result, tx| {
                answered(app, tx, result.map(|path| path.map(|path| vec![path])), &done);
            });
        }
    });
}

pub fn shell_open_folder_dialog(
    title: &str,
    directory: &str,
    multiple: bool,
    done: impl Fn(ShellPaths) -> i64 + 'static,
) {
    let options = dialog_options(title, directory, "", "");
    command(move |_, tx| {
        if multiple {
            tx.open_folders(options, move |app: &mut App, result, tx| answered(app, tx, result, &done));
        } else {
            tx.open_folder(options, move |app: &mut App, result, tx| {
                answered(app, tx, result.map(|path| path.map(|path| vec![path])), &done);
            });
        }
    });
}

pub fn shell_save_file_dialog(
    title: &str,
    directory: &str,
    file_name: &str,
    filters: &str,
    done: impl Fn(ShellPaths) -> i64 + 'static,
) {
    let options = dialog_options(title, directory, file_name, filters);
    command(move |_, tx| {
        tx.save_file(options, move |app: &mut App, result, tx| {
            answered(app, tx, result.map(|path| path.map(|path| vec![path])), &done);
        });
    });
}

// --- app options -------------------------------------------------------------

/// The smallest size the window can take, whether it is open yet or not.
pub fn shell_min_size(width: f64, height: f64) {
    let min = (width as f32, height as f32);
    let open = shell(|shell| {
        shell.min_size = Some(min);
        shell.handle.is_some()
    });
    if open {
        command(move |_, tx| tx.set_window_size_limits(Some(min), None));
    }
}

pub(crate) fn min_size() -> Option<(f32, f32)> {
    shell(|shell| shell.min_size)
}

/// Empties the menu bar, before its items are declared again.
pub fn shell_menu_clear() {
    shell(|shell| {
        shell.menu.clear();
        shell.menu_stale = true;
    });
}

/// Adds an item to the menu titled `menu`; an empty `id` is a separator.
pub fn shell_menu_item(menu: &str, id: &str, title: &str, accelerator: &str) {
    let entry = MenuEntry {
        menu: menu.to_string(),
        id: id.to_string(),
        title: title.to_string(),
        accelerator: accelerator.to_string(),
    };
    shell(|shell| {
        shell.menu.push(entry);
        shell.menu_stale = true;
    });
}

/// Registers a system-wide shortcut, once for each accelerator.
pub fn shell_global_shortcut(accelerator: &str, id: &str) {
    shell(|shell| {
        if !shell.shortcuts.iter().any(|(known, _)| known == accelerator) {
            shell.shortcuts.push((accelerator.to_string(), id.to_string()));
        }
    });
}

/// Puts an icon in the system tray, replacing the one before. A primary click is a tray event
/// with the id `activate`.
pub fn shell_tray(id: &str, tooltip: &str, icon_name: &str) {
    let plan = TrayPlan {
        id: id.to_string(),
        tooltip: tooltip.to_string(),
        icon_name: icon_name.to_string(),
        items: Vec::new(),
    };
    shell(|shell| {
        shell.tray = None;
        shell.tray_plan = Some(plan);
    });
}

/// Adds an item to the tray's menu; an empty `id` is a separator.
pub fn shell_tray_item(id: &str, label: &str) {
    shell(|shell| {
        if let Some(plan) = &mut shell.tray_plan {
            plan.items.push((id.to_string(), label.to_string()));
        }
    });
}

pub(crate) fn configure_app(app: rune::App<App>) -> rune::App<App> {
    let handle = app.handle();
    shell(|shell| shell.handle = Some(handle));
    app.on_popup_menu(show_popup)
        .on_open_url(|app: &mut App, url: &str, tx: &mut Tx| {
            emit(app, tx, "open_url", ShellEvent { id: url.to_string(), paths: Vec::new() });
        })
        .on_open_files(|app: &mut App, files: &[PathBuf], tx: &mut Tx| {
            let paths = files.iter().map(|path| path.to_string_lossy().into_owned()).collect();
            emit(app, tx, "open_files", ShellEvent { id: String::new(), paths });
        })
}

// --- events ------------------------------------------------------------------

/// Hears the events of one kind: `menu`, `shortcut`, `tray`, `open_url`, `open_files` or
/// `app_error`. Returns the id `shell_unlisten` takes.
pub fn shell_listen(kind: &str, heard: impl Fn(ShellEvent) -> i64 + 'static) -> i64 {
    shell(|shell| {
        let id = next_id(shell);
        shell.listeners.push((id, kind.to_string(), Rc::new(heard)));
        id
    })
}

/// Hears the keys nothing focused took; an answer of 1 means handled.
pub fn shell_listen_keys(heard: impl Fn(KeyEvent) -> i64 + 'static) -> i64 {
    shell(|shell| {
        let id = next_id(shell);
        shell.keys.push((id, Rc::new(heard)));
        id
    })
}

/// The pressed key's name, such as `Escape` or `Text("k")`.
pub fn shell_key_name(key: &KeyEvent) -> String {
    format!("{:?}", key.key)
}

pub fn shell_unlisten(id: i64) {
    // The closure drops outside the borrow.
    let dropped = shell(|shell| {
        let at = shell.listeners.iter().position(|(known, ..)| *known == id);
        let event = at.map(|at| shell.listeners.remove(at));
        let at = shell.keys.iter().position(|(known, _)| *known == id);
        (event, at.map(|at| shell.keys.remove(at)))
    });
    drop(dropped);
}

fn emit(app: &mut App, tx: &mut Tx, kind: &str, event: ShellEvent) {
    let heard: Vec<Listener> = shell(|shell| {
        shell.listeners.iter().filter(|(_, known, _)| known == kind).map(|(.., heard)| heard.clone()).collect()
    });
    for listener in heard {
        let event = event.clone();
        deliver(app, Some(tx), || listener(event));
    }
}

fn pick(app: &mut App, tx: &mut Tx, kind: &str, id: String) {
    emit(app, tx, kind, ShellEvent { id, paths: Vec::new() });
}

fn report(app: &mut App, tx: &mut Tx, error: String) {
    pick(app, tx, "app_error", error);
}

pub(crate) fn key_pressed(app: &mut App, key: &KeyEvent, tx: &mut Tx) -> bool {
    let heard: Vec<KeyListener> = shell(|shell| shell.keys.iter().map(|(_, heard)| heard.clone()).collect());
    let mut handled = false;
    for listener in heard {
        let key = key.clone();
        handled |= deliver(app, Some(tx), || listener(key));
    }
    handled
}

// --- timers and background work ----------------------------------------------

/// Runs `run` after `seconds` of the frame clock, again every `seconds` when `repeat`.
/// Returns the id `shell_timer_cancel` takes.
pub fn shell_timer(seconds: f64, repeat: bool, run: impl Fn() -> i64 + 'static) -> i64 {
    shell(|shell| {
        let id = next_id(shell);
        let delay = if repeat { seconds.max(0.001) } else { seconds.max(0.0) };
        shell.timers.push(Timer { id, delay, repeat, due: None, run: Rc::new(run) });
        id
    })
}

pub fn shell_timer_cancel(id: i64) {
    let dropped = shell(|shell| {
        let at = shell.timers.iter().position(|timer| timer.id == id);
        at.map(|at| shell.timers.remove(at))
    });
    drop(dropped);
}

/// A name for one piece of background work.
pub fn shell_job_new() -> i64 {
    JOB_IDS.fetch_add(1, Ordering::Relaxed) + 1
}

/// Says the work is over. Any thread may call it.
pub fn shell_job_done(job: i64) {
    JOBS_DONE.lock().unwrap().push(job);
    wake();
}

/// Runs `then` on the UI thread once the work is over.
pub fn shell_job_then(job: i64, then: impl Fn() -> i64 + 'static) {
    shell(|shell| shell.jobs.push((job, Box::new(then))));
}

pub fn shell_job_cancel(job: i64) {
    let dropped = shell(|shell| {
        let at = shell.jobs.iter().position(|(known, _)| *known == job);
        at.map(|at| shell.jobs.remove(at))
    });
    drop(dropped);
}

/// Delivers what came due since the last poll; true if anything was.
pub(crate) fn run_due(app: &mut App, tx: &mut Tx, clock: f64) -> bool {
    // Jac hears nothing before its first revision shows, so nothing is taken before.
    if app.component_revision.get() <= 0 {
        return false;
    }
    let mut ran = false;
    let picks = std::mem::take(&mut *TRAY_PICKS.lock().unwrap());
    for (kind, id) in picks {
        pick(app, tx, kind, id);
        ran = true;
    }
    let due: Vec<i64> = shell(|shell| {
        shell.timers.iter().filter(|timer| timer.due.is_some_and(|due| due <= clock)).map(|timer| timer.id).collect()
    });
    for id in due {
        // A timer run before this one may have cancelled it.
        let run = shell(|shell| {
            let at = shell.timers.iter().position(|timer| timer.id == id)?;
            if shell.timers[at].repeat {
                let timer = &mut shell.timers[at];
                timer.due = Some(clock + timer.delay);
                Some(timer.run.clone())
            } else {
                Some(shell.timers.remove(at).run)
            }
        });
        if let Some(run) = run {
            deliver(app, Some(tx), || run());
            ran = true;
        }
    }
    let done = std::mem::take(&mut *JOBS_DONE.lock().unwrap());
    for job in done {
        let then = shell(|shell| {
            let at = shell.jobs.iter().position(|(known, _)| *known == job)?;
            Some(shell.jobs.remove(at).1)
        });
        if let Some(then) = then {
            deliver(app, Some(tx), then);
            ran = true;
        }
    }
    ran
}

// --- what follows a poll -----------------------------------------------------

/// Gives the system what Jac declared, opens and closes windows as the scene asks, and asks
/// for the poll the next timer needs.
pub(crate) fn after_poll(app: &mut App, tx: &mut Tx, clock: f64) {
    let failures = install_options();
    for failure in failures {
        report(app, tx, failure);
    }
    if std::mem::take(&mut app.windows_stale) {
        sync_windows(app, tx);
    }
    let next = shell(|shell| {
        shell
            .timers
            .iter_mut()
            .map(|timer| *timer.due.get_or_insert(clock + timer.delay))
            .min_by(f64::total_cmp)
    });
    if let Some(next) = next {
        tx.wake_after(Duration::from_secs_f64((next - clock).max(0.0)));
    }
}

fn install_options() -> Vec<String> {
    let mut failures = Vec::new();
    let Some(handle) = shell(|shell| shell.handle.clone()) else { return failures };
    let menu = shell(|shell| {
        std::mem::take(&mut shell.menu_stale).then(|| menu_items(&shell.menu, &mut failures))
    });
    if let Some(items) = menu {
        if let Err(error) = handle.set_menu(items) {
            failures.push(error.to_string());
        }
    }
    let fresh = shell(|shell| {
        let fresh = shell.shortcuts[shell.registered..].to_vec();
        shell.registered = shell.shortcuts.len();
        fresh
    });
    for (accelerator, id) in fresh {
        let registered = accelerator.parse::<Shortcut>().and_then(|shortcut| {
            handle.register_shortcut(shortcut, move |app: &mut App, tx: &mut Tx| {
                pick(app, tx, "shortcut", id.clone());
            })
        });
        if let Err(error) = registered {
            failures.push(format!("{accelerator}: {error}"));
        }
    }
    let plan = shell(|shell| shell.tray_plan.take());
    // A headless run has no desktop to put an icon on.
    if let Some(plan) = plan.filter(|_| rune::tooling::headless_run().is_none()) {
        match tray(plan) {
            Ok(tray) => shell(|shell| shell.tray = Some(tray)),
            Err(error) => failures.push(error),
        }
    }
    failures
}

fn menu_items(entries: &[MenuEntry], failures: &mut Vec<String>) -> Vec<MenuItem<App>> {
    let mut items = Vec::with_capacity(entries.len());
    for entry in entries {
        if entry.id.is_empty() {
            items.push(MenuItem::separator().menu(entry.menu.clone()));
            continue;
        }
        let id = entry.id.clone();
        let mut item = MenuItem::with_action(entry.title.clone(), move |app: &mut App, tx: &mut Tx| {
            pick(app, tx, "menu", id.clone());
        })
        .id(entry.id.clone())
        .menu(entry.menu.clone());
        if !entry.accelerator.is_empty() {
            match entry.accelerator.parse::<Shortcut>() {
                Ok(shortcut) => item = item.key_equivalent(shortcut),
                Err(error) => failures.push(format!("{}: {error}", entry.accelerator)),
            }
        }
        items.push(item);
    }
    items
}

fn tray(plan: TrayPlan) -> Result<Tray, String> {
    let items = plan
        .items
        .into_iter()
        .map(|(id, label)| if id.is_empty() { TrayItem::Separator } else { TrayItem::action(id, label) })
        .collect();
    // A plain square, drawn when the desktop's theme has no icon of the name.
    let icon = TrayIcon::rgba(16, 16, vec![255; 16 * 16 * 4]);
    let spec = TraySpec::new(plan.id.clone(), plan.id, icon)
        .tooltip(plan.tooltip)
        .icon_name(plan.icon_name)
        .menu(items);
    Tray::new(spec, |event| {
        // On the tray's own thread: queued for the next poll.
        let id = match event {
            TrayEvent::Activate { .. } => "activate".to_string(),
            TrayEvent::Menu(id) => id,
            _ => return,
        };
        TRAY_PICKS.lock().unwrap().push(("tray", id));
        wake();
    })
    .map_err(|error| error.to_string())
}

// --- further windows ---------------------------------------------------------

fn sync_windows(app: &App, tx: &mut Tx) {
    let mut wanted: Vec<&SceneWindow> = Vec::new();
    if let Some(scene) = &app.scene {
        scene.windows(&mut wanted);
    }
    let gone: Vec<(String, OpenWindow)> = shell(|shell| {
        let gone: Vec<String> = shell
            .windows
            .keys()
            .filter(|key| !wanted.iter().any(|window| &window.key == *key))
            .cloned()
            .collect();
        gone.into_iter().filter_map(|key| shell.windows.remove_entry(&key)).collect()
    });
    for (key, window) in gone {
        forget_window(&key);
        window.handle.close();
    }
    for window in wanted {
        if shell(|shell| shell.windows.contains_key(&window.key)) {
            continue;
        }
        let spec = SharedWindowSpec::new(window.key.clone(), window.title.clone(), window.size, view_window)
            .poll(poll_window)
            .on_key(key_pressed)
            .on_close_request(close_requested);
        let handle = tx.open_shared_window(spec);
        let open = OpenWindow { handle, title: window.title.clone() };
        shell(|shell| shell.windows.insert(window.key.clone(), open));
    }
}

fn declared<'a>(app: &'a App, key: Option<&str>) -> Option<&'a SceneWindow> {
    let key = key?;
    let mut windows = Vec::new();
    app.scene.as_ref()?.windows(&mut windows);
    windows.into_iter().find(|window| window.key == key)
}

fn view_window(app: &App, cx: &mut Cx<App>) -> El {
    cx.foreground(app.kit.c.text_base);
    let Some(window) = declared(app, cx.window_key()) else { return rune::el::el() };
    let mut paint = ScenePass { app, cx, layer: Vec::new() };
    let base = window.scene.render(&mut paint).fill(app.kit.c.page);
    rune_kit::headless::root(base, paint.layer)
}

/// Runs the commands this window's handlers queued and keeps its title as declared.
fn poll_window(app: &mut App, _clock: f64, tx: &mut Tx) -> bool {
    let title = declared(app, tx.window_key()).map(|window| window.title.clone());
    let changed = title.and_then(|title| {
        let key = tx.window_key()?.to_string();
        shell(|shell| {
            let open = shell.windows.get_mut(&key)?;
            (open.title != title).then(|| {
                open.title.clone_from(&title);
                title
            })
        })
    });
    if let Some(title) = changed {
        tx.set_title(title);
    }
    run_commands(app, tx)
}

/// A window with an `on_close` stays open until Jac stops declaring it.
fn close_requested(app: &mut App, tx: &mut Tx) -> CloseResponse {
    let heard = declared(app, tx.window_key()).and_then(|window| window.on_close.clone());
    match heard {
        Some(heard) => {
            deliver(app, Some(tx), || heard());
            CloseResponse::Defer
        }
        None => {
            if let Some(key) = tx.window_key() {
                forget_window(key);
            }
            CloseResponse::Close
        }
    }
}

/// Forgets the closed window's registrations.
pub(crate) fn window_closed() {
    // Jac closures and the tray drop outside the borrow.
    let closed = SHELL.with(|shell| std::mem::take(&mut *shell.borrow_mut()));
    drop(closed);
    WAKER.lock().unwrap().take();
    JOBS_DONE.lock().unwrap().clear();
    TRAY_PICKS.lock().unwrap().clear();
}
