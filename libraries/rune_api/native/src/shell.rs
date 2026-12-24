//! Window control: the app's options, commands on the window, timers and background work.

use super::*;

/// Adds the program's window options to the app before it runs.
pub(crate) fn configure_app(app: rune::App<App>) -> rune::App<App> {
    app
}

/// Runs what came due since the last poll; true if state changed.
pub(crate) fn run_due(_app: &mut App, _tx: &mut Tx) -> bool {
    false
}

/// Forgets the closed window's registrations.
pub(crate) fn window_closed() {}
