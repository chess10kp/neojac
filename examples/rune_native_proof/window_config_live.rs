// Append after window_config.rs. Keep the spec on the UI thread when the
// foreign-wait boundary releases the Jac runtime lock.
thread_local! {
    static CONFIGURED_WINDOW: std::cell::RefCell<Option<NativeWindow>> = const {
        std::cell::RefCell::new(None)
    };
}

impl NativeWindow {
    pub fn on_created(self, callback: impl Fn() -> i64 + 'static) -> Self {
        Self(self.0.on_created(move |_| {
            callback();
        }))
    }

    pub fn on_window(self, callback: impl Fn() -> i64 + 'static) -> Self {
        Self(self.0.on_window(move |_| {
            callback();
        }))
    }

    pub fn on_ready(self, callback: impl Fn() -> i64 + 'static) -> Self {
        Self(self.0.on_ready(move |_| {
            callback();
        }))
    }

    pub fn on_display_close(self, callback: impl Fn() -> i64 + 'static) -> Self {
        Self(self.0.on_display_close(move || {
            callback();
        }))
    }
}

pub fn stage_configured_window(window: NativeWindow) -> bool {
    CONFIGURED_WINDOW.with(|slot| {
        let mut pending = slot.borrow_mut();
        if pending.is_some() {
            return false;
        }
        *pending = Some(window);
        true
    })
}

pub fn run_configured_window() -> bool {
    let Some(window) = CONFIGURED_WINDOW.with(|slot| slot.borrow_mut().take()) else {
        return false;
    };
    rune::orderly_exit();
    match rune::try_run_windows_with_args(rune::RunOptions::default(), [], move |_| [window.0]) {
        Ok(()) => true,
        Err(error) => {
            eprintln!("{error}");
            false
        }
    }
}
