//! Work a Jac handler asks of the window, such as moving focus or quitting.
//!
//! Jac runs while Rune holds the app, so a request is queued and the next poll runs it with that
//! poll's transaction, after installing the pending revision: a command can name an element the
//! handler's own change adds.

use std::cell::RefCell;

use super::*;

type Command = Box<dyn FnOnce(&mut App, &mut Tx)>;

thread_local! {
    static QUEUE: RefCell<Vec<Command>> = const { RefCell::new(Vec::new()) };
}

/// Queues `run` for the next poll.
pub(crate) fn command(run: impl FnOnce(&mut App, &mut Tx) + 'static) {
    QUEUE.with(|queue| queue.borrow_mut().push(Box::new(run)));
}

/// Runs what is queued; true if anything was.
pub(crate) fn run_commands(app: &mut App, tx: &mut Tx) -> bool {
    let queued = QUEUE.with(|queue| std::mem::take(&mut *queue.borrow_mut()));
    let any = !queued.is_empty();
    for run in queued {
        run(app, tx);
    }
    any
}

/// Drops what a closed window never ran.
pub(crate) fn clear_commands() {
    drop(QUEUE.with(|queue| std::mem::take(&mut *queue.borrow_mut())));
}
