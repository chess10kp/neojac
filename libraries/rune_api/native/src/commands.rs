//! Work a Jac handler asks of the window, such as moving focus or quitting.
//!
//! Jac runs while Rune holds the app, so a request is queued and the next poll runs it with that
//! poll's transaction, after installing the pending revision: a command can name an element the
//! handler's own change adds. A request made while a further window's event is handled waits for
//! that window's poll.

use std::cell::RefCell;

use super::*;

type Command = Box<dyn FnOnce(&mut App, &mut Tx)>;

thread_local! {
    static QUEUE: RefCell<Vec<(Option<String>, Command)>> = const { RefCell::new(Vec::new()) };
    /// The further window whose event Jac is handling; none for the main window.
    static TARGET: RefCell<Option<String>> = const { RefCell::new(None) };
}

fn further(key: Option<&str>) -> Option<&str> {
    key.filter(|key| *key != "main")
}

/// Queues `run` for the next poll.
pub(crate) fn command(run: impl FnOnce(&mut App, &mut Tx) + 'static) {
    let target = TARGET.with(|target| target.borrow().clone());
    QUEUE.with(|queue| queue.borrow_mut().push((target, Box::new(run))));
}

/// Runs `call` with its commands bound to the window of `key`.
pub(crate) fn in_window<R>(key: Option<&str>, call: impl FnOnce() -> R) -> R {
    let next = further(key).map(str::to_string);
    let previous = TARGET.with(|target| target.replace(next));
    let answer = call();
    TARGET.with(|target| target.replace(previous));
    answer
}

/// Runs what is queued for the transaction's window; true if anything was.
pub(crate) fn run_commands(app: &mut App, tx: &mut Tx) -> bool {
    let window = further(tx.window_key()).map(str::to_string);
    let queued: Vec<Command> = QUEUE.with(|queue| {
        let mut queue = queue.borrow_mut();
        if queue.is_empty() {
            return Vec::new();
        }
        let (mine, others): (Vec<_>, Vec<_>) =
            std::mem::take(&mut *queue).into_iter().partition(|(target, _)| *target == window);
        *queue = others;
        mine.into_iter().map(|(_, run)| run).collect()
    });
    let any = !queued.is_empty();
    for run in queued {
        run(app, tx);
    }
    any
}

/// Drops what a window closed before running.
pub(crate) fn forget_window(key: &str) {
    let dropped: Vec<_> = QUEUE.with(|queue| {
        let mut queue = queue.borrow_mut();
        let (gone, kept): (Vec<_>, Vec<_>) =
            std::mem::take(&mut *queue).into_iter().partition(|(target, _)| target.as_deref() == Some(key));
        *queue = kept;
        gone
    });
    drop(dropped);
}

/// Drops what a closed app never ran.
pub(crate) fn clear_commands() {
    drop(QUEUE.with(|queue| std::mem::take(&mut *queue.borrow_mut())));
}
