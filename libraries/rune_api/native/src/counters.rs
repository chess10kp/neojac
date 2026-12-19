//! Process-wide counters. The getters exist only with the proof-counters feature.

use std::sync::atomic::{AtomicBool, AtomicI64, AtomicU64, Ordering};

pub(crate) static NEXT_ID: AtomicU64 = AtomicU64::new(1);
pub(crate) static LIVE_CALLBACK_ROOTS: AtomicI64 = AtomicI64::new(0);
pub(crate) static LIVE_REGISTRATIONS: AtomicI64 = AtomicI64::new(0);
pub(crate) static CALLBACKS_IN_FLIGHT: AtomicI64 = AtomicI64::new(0);
pub(crate) static TOKEN_CLONES: AtomicI64 = AtomicI64::new(0);
pub(crate) static TOKEN_FINAL_DROPS: AtomicI64 = AtomicI64::new(0);
pub(crate) static WAIT_DEPTH: AtomicI64 = AtomicI64::new(0);
pub(crate) static WAIT_MAX_DEPTH: AtomicI64 = AtomicI64::new(0);
pub(crate) static WAIT_ENTERS: AtomicI64 = AtomicI64::new(0);
pub(crate) static WAIT_LEAVES: AtomicI64 = AtomicI64::new(0);
pub(crate) static CALLBACK_ERRORS: AtomicI64 = AtomicI64::new(0);
pub(crate) static TURN_DEPTH: AtomicI64 = AtomicI64::new(0);
pub(crate) static TURN_ENTERS: AtomicI64 = AtomicI64::new(0);
pub(crate) static TURN_LEAVES: AtomicI64 = AtomicI64::new(0);
pub(crate) static TURN_DRAINED: AtomicI64 = AtomicI64::new(0);
pub(crate) static POLL_DRAINED: AtomicI64 = AtomicI64::new(0);
pub(crate) static POLL_DRAINS: AtomicBool = AtomicBool::new(true);
pub(crate) static FOREIGN_SUBMITTED: AtomicI64 = AtomicI64::new(0);
pub(crate) static FOREIGN_RUN: AtomicI64 = AtomicI64::new(0);
pub(crate) static FOREIGN_TIMED_OUT: AtomicI64 = AtomicI64::new(0);

// Test-only counters: compiled only with the proof-counters feature.
/// Window turns entered through Rune's turn_scope hook.
#[cfg(feature = "proof-counters")]
pub fn turn_enters() -> i64 {
    TURN_ENTERS.load(Ordering::SeqCst)
}

/// Window turns left; equals the enters once the event loop has returned.
#[cfg(feature = "proof-counters")]
pub fn turn_leaves() -> i64 {
    TURN_LEAVES.load(Ordering::SeqCst)
}

/// Window turns currently inside the hook (0 or 1: turns never overlap).
#[cfg(feature = "proof-counters")]
pub fn turn_depth() -> i64 {
    TURN_DEPTH.load(Ordering::SeqCst)
}

/// Handler errors the dispatchers reported (CALLBACK_ERROR results).
#[cfg(feature = "proof-counters")]
pub fn retained_callback_errors() -> i64 {
    CALLBACK_ERRORS.load(Ordering::SeqCst)
}

/// Releases queued by an ending thread, waiting for retained_drain_releases.
#[cfg(feature = "proof-counters")]
pub fn retained_pending_releases() -> i64 {
    crate::registry::pending_release_count() as i64
}

/// Current number of held Jac callback contexts in the process.
#[cfg(feature = "proof-counters")]
pub fn retained_live_roots() -> i64 {
    LIVE_CALLBACK_ROOTS.load(Ordering::SeqCst)
}

/// Current number of open retained runtimes, including one temporarily removed
/// from the registry while its callback is being dispatched.
#[cfg(feature = "proof-counters")]
pub fn retained_live_registrations() -> i64 {
    LIVE_REGISTRATIONS.load(Ordering::SeqCst)
}

/// Current number of Jac callback invocations on the process.
#[cfg(feature = "proof-counters")]
pub fn retained_callbacks_in_flight() -> i64 {
    CALLBACKS_IN_FLIGHT.load(Ordering::SeqCst)
}

/// Total shares of a registration token taken for dispatch.
#[cfg(feature = "proof-counters")]
pub fn retained_token_clones() -> i64 {
    TOKEN_CLONES.load(Ordering::SeqCst)
}

/// Total registration tokens whose last owner dropped (and released the Jac hold).
#[cfg(feature = "proof-counters")]
pub fn retained_token_final_drops() -> i64 {
    TOKEN_FINAL_DROPS.load(Ordering::SeqCst)
}

/// Foreign waits currently entered on the process.
#[cfg(feature = "proof-counters")]
pub fn wait_depth() -> i64 {
    WAIT_DEPTH.load(Ordering::SeqCst)
}

/// Deepest foreign-wait nesting seen so far.
#[cfg(feature = "proof-counters")]
pub fn wait_max_depth() -> i64 {
    WAIT_MAX_DEPTH.load(Ordering::SeqCst)
}

/// Foreign waits entered so far.
#[cfg(feature = "proof-counters")]
pub fn wait_enters() -> i64 {
    WAIT_ENTERS.load(Ordering::SeqCst)
}

/// Foreign waits left so far; equals the enters once every wait has returned.
#[cfg(feature = "proof-counters")]
pub fn wait_leaves() -> i64 {
    WAIT_LEAVES.load(Ordering::SeqCst)
}

/// Foreign-thread requests queued for a UI thread so far.
#[cfg(feature = "proof-counters")]
pub fn retained_foreign_submitted() -> i64 {
    FOREIGN_SUBMITTED.load(Ordering::SeqCst)
}

/// Foreign-thread requests a UI thread ran (and answered).
#[cfg(feature = "proof-counters")]
pub fn retained_foreign_run() -> i64 {
    FOREIGN_RUN.load(Ordering::SeqCst)
}

/// Foreign-thread requests withdrawn because the owning thread did not take them in time.
#[cfg(feature = "proof-counters")]
pub fn retained_foreign_timeouts() -> i64 {
    FOREIGN_TIMED_OUT.load(Ordering::SeqCst)
}

/// Foreign-thread requests queued and not yet taken by their owning thread.
#[cfg(feature = "proof-counters")]
pub fn retained_pending_requests() -> i64 {
    crate::foreign::pending_count() as i64
}

/// Foreign requests the window's turn hook ran (drained at the start of a turn).
#[cfg(feature = "proof-counters")]
pub fn window_turn_drained() -> i64 {
    TURN_DRAINED.load(Ordering::SeqCst)
}

/// Foreign requests the window's poll callback ran.
#[cfg(feature = "proof-counters")]
pub fn window_poll_drained() -> i64 {
    POLL_DRAINED.load(Ordering::SeqCst)
}

/// Test switch: with 0 the window's poll callback no longer drains requests, so
/// only the turn hook can answer one. Returns the previous setting (1 or 0).
#[cfg(feature = "proof-counters")]
pub fn window_poll_drain(enabled: i64) -> i64 {
    i64::from(POLL_DRAINS.swap(enabled != 0, Ordering::SeqCst))
}
