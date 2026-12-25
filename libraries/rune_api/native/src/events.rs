//! Element events: hover, keys, pointer drags, drops, scrolling and focus.
//!
//! These are the El handlers whose arguments Jac cannot take: each passes plain values to a Jac
//! function and runs it through `deliver`, as the generated adapters do.

use std::rc::Rc;
use std::time::Duration;

use rune::{Drag, El, Key, KeyEvent, Phase, PointerEvent, ScrollPos, Tx, WheelEvent};

use super::*;

/// Delivers a report Rune makes as an element is first drawn (its mount, rect or scroll position).
/// Jac takes no call before the first revision is on screen, so one made then waits for the next
/// poll.
fn report(app: &mut App, tx: &mut Tx, call: impl FnOnce() -> i64 + 'static) {
    if app.component_poll.is_some() && app.component_revision.get() <= 0 {
        commands::command(move |app, tx| {
            deliver(app, Some(tx), call);
        });
        tx.wake_after(Duration::ZERO);
    } else {
        deliver(app, Some(tx), call);
    }
}

fn key_name(key: &Key) -> String {
    match key {
        Key::Text(text) => text.clone(),
        Key::Command(letter) => letter.to_string(),
        Key::Function(number) => format!("F{number}"),
        named => format!("{named:?}"),
    }
}

/// `f(key, shift, cmd, alt, ctrl)` for each key while the element or one inside it has focus; the
/// answer 1 consumes the key.
pub fn region_on_key(e: El, f: impl Fn(&str, bool, bool, bool, bool) -> i64 + 'static) -> El {
    e.on_key(move |app: &mut App, event: &KeyEvent, tx: &mut Tx| {
        let mods = event.mods;
        deliver(app, Some(tx), || f(&key_name(&event.key), mods.shift, mods.cmd, mods.alt, mods.ctrl))
    })
}

/// `f(dx, dy, x, y)` for each wheel or trackpad delta over the element; the answer 1 consumes it,
/// so nothing around the element scrolls.
pub fn region_on_wheel(e: El, f: impl Fn(f32, f32, f32, f32) -> i64 + 'static) -> El {
    e.on_wheel(move |app: &mut App, wheel: WheelEvent, tx: &mut Tx| {
        deliver(app, Some(tx), || f(wheel.dx, wheel.dy, wheel.x, wheel.y))
    })
}

/// `f(x, y, max_x, max_y)` when a scrolling element is first drawn and whenever it scrolls.
pub fn region_on_scroll(e: El, f: impl Fn(f32, f32, f32, f32) -> i64 + 'static) -> El {
    let f = Rc::new(f);
    e.on_scroll_offset_state(move |app: &mut App, at: ScrollPos, tx: &mut Tx| {
        let f = f.clone();
        report(app, tx, move || f(at.offset[0], at.offset[1], at.max[0], at.max[1]));
    })
}

/// `f(phase, x, y, dx, dy, width, height, cancelled)` through a pointer drag on the element: phase
/// 0 as it starts, 1 as it moves and 2 as it ends.
pub fn region_on_drag(e: El, f: impl Fn(i64, f32, f32, f32, f32, f32, f32, bool) -> i64 + 'static) -> El {
    e.on_drag(move |app: &mut App, drag: &mut Drag, tx: &mut Tx| {
        let phase = match drag.phase {
            Phase::Down => 0,
            Phase::Move => 1,
            Phase::Up => 2,
        };
        deliver(app, Some(tx), || f(phase, drag.x, drag.y, drag.dx, drag.dy, drag.w, drag.h, drag.cancelled()));
    })
}

/// `f(paths)` for files dropped on the element from another app; the paths are separated by NUL,
/// which no path contains.
pub fn region_on_drop_files(e: El, f: impl Fn(&str) -> i64 + 'static) -> El {
    e.on_drop_files(move |app: &mut App, paths: &[std::path::PathBuf], tx: &mut Tx| {
        let joined = paths.iter().map(|path| path.to_string_lossy()).collect::<Vec<_>>().join("\0");
        deliver(app, Some(tx), || f(&joined));
    })
}

/// `f(x, y, window_x, window_y)` for a secondary click or the Menu key: where on the element, and
/// where in the window to open a menu.
pub fn region_on_menu(e: El, f: impl Fn(f32, f32, f32, f32) -> i64 + 'static) -> El {
    e.on_secondary_press_local(move |app: &mut App, at: PointerEvent, tx: &mut Tx| {
        deliver(app, Some(tx), || f(at.x, at.y, at.window_x, at.window_y));
    })
}

/// `f()` on the second press of a double click.
pub fn region_on_double_press(e: El, f: impl Fn() -> i64 + 'static) -> El {
    e.on_double_press(move |app: &mut App, tx: &mut Tx| {
        deliver(app, Some(tx), || f());
    })
}

/// `f(x, y, window_x, window_y)` once a press has been held on the element.
pub fn region_on_long_press(e: El, f: impl Fn(f32, f32, f32, f32) -> i64 + 'static) -> El {
    e.on_long_press(move |app: &mut App, at: PointerEvent, tx: &mut Tx| {
        deliver(app, Some(tx), || f(at.x, at.y, at.window_x, at.window_y));
    })
}

/// `f()` once, when the element appears.
pub fn region_on_mount(e: El, f: impl Fn() -> i64 + 'static) -> El {
    let f = Rc::new(f);
    e.on_mount(move |app: &mut App, tx: &mut Tx| {
        let f = f.clone();
        report(app, tx, move || f());
    })
}

/// `f(x, y, width, height)` with the element's rect in the window, when it appears and whenever
/// layout moves or resizes it.
pub fn region_on_layout(e: El, f: impl Fn(f32, f32, f32, f32) -> i64 + 'static) -> El {
    let f = Rc::new(f);
    e.on_layout_tx(move |app: &mut App, [x, y, width, height]: [f32; 4], tx: &mut Tx| {
        let f = f.clone();
        report(app, tx, move || f(x, y, width, height));
    })
}
