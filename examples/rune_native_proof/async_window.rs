// Appended to the pinned desktop host alongside reactor.rs on Linux.
// Only the UI thread may program a deadline or replace descriptor interests.
thread_local! {
    static ASYNC_REACTOR: RefCell<Option<reactor::ReadinessReactor>> = const { RefCell::new(None) };
    static NEXT_TURN: std::cell::Cell<Option<std::time::Instant>> = const { std::cell::Cell::new(None) };
}

pub fn request_turn(delay_us: i64) -> bool {
    if delay_us < 0 || !ASYNC_REACTOR.with(|slot| slot.borrow().is_some()) {
        return false;
    }
    let Some(due) =
        std::time::Instant::now().checked_add(std::time::Duration::from_micros(delay_us as u64))
    else {
        return false;
    };
    NEXT_TURN.with(|slot| slot.set(Some(slot.get().map_or(due, |prior| prior.min(due)))));
    true
}

pub fn watch_descriptor(generation: i64, fd: i64, read: bool, write: bool) -> bool {
    let Ok(fd) = i32::try_from(fd) else {
        return false;
    };
    if generation <= 0 || (fd < 0 && (read || write)) {
        return false;
    }
    ASYNC_REACTOR.with(|slot| {
        let mut current = slot.borrow_mut();
        let Some(worker) = current.as_mut() else {
            return false;
        };
        let interest = [reactor::Interest { fd, read, write }];
        worker
            .replace(
                generation as u64,
                if read || write { &interest } else { &[] },
            )
            .is_ok()
    })
}

pub fn ready_generation() -> i64 {
    ASYNC_REACTOR.with(|slot| {
        slot.borrow()
            .as_ref()
            .and_then(|worker| worker.take_ready())
            .unwrap_or(0) as i64
    })
}

fn async_window_poll(app: &mut App, clock: f64, tx: &mut Tx) -> bool {
    let updated = window_poll(app, clock, tx);
    NEXT_TURN.with(|slot| {
        if let Some(deadline) = slot.take() {
            tx.wake_after(deadline.saturating_duration_since(std::time::Instant::now()));
        }
    });
    updated
}

pub fn run_async_window() {
    struct AsyncCleanup;
    impl Drop for AsyncCleanup {
        fn drop(&mut self) {
            let worker = ASYNC_REACTOR.with(|slot| slot.borrow_mut().take());
            if let Some(mut worker) = worker {
                if let Err(error) = worker.shutdown() {
                    eprintln!("Rune reactor shutdown failed: {error}");
                }
            }
            NEXT_TURN.with(|slot| slot.set(None));
            drop(WINDOW_UPDATE.with(|pending| pending.borrow_mut().take()));
            drop(PENDING_WINDOW.with(|pending| pending.borrow_mut().take()));
        }
    }
    assert!(ASYNC_REACTOR.with(|slot| slot.borrow().is_none()));
    let _registration = WINDOW_REGISTRATION.with(|staged| staged.borrow_mut().take());
    let _cleanup = AsyncCleanup;
    rune::orderly_exit();
    let mut spec = AppSpec::new(
        "Jac/Rune async window",
        (320.0, 240.0),
        window_init,
        view_app,
    );
    spec.poll = Some(async_window_poll);
    let application = rune::App::new(spec).turn_scope(turn_enter, turn_leave);
    let handle = application.handle();
    let worker = reactor::ReadinessReactor::new(move || handle.wake()).expect("start Rune reactor");
    ASYNC_REACTOR.with(|slot| *slot.borrow_mut() = Some(worker));
    application.run();
}
