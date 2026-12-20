mod owned_window_lifecycle {
    use rune::{AppSpec, CpuFirst, Cx, El, Tx, WindowOptions, el};
    use std::cell::RefCell;

    // Each Rune function pointer accesses callbacks owned by its window state.
    struct LifecycleState {
        tree: El,
        title: Option<String>,
        close_request: Option<Box<dyn Fn() -> bool>>,
        closed: Option<Box<dyn Fn() -> i64>>,
        quitting: Option<Box<dyn Fn() -> i64>>,
    }

    fn lifecycle_init() -> LifecycleState {
        LifecycleState {
            tree: el(),
            title: None,
            close_request: None,
            closed: None,
            quitting: None,
        }
    }

    fn lifecycle_view(state: &LifecycleState, _: &mut Cx<LifecycleState>) -> El {
        state.tree.clone()
    }

    fn lifecycle_poll(state: &mut LifecycleState, _: f64, tx: &mut Tx) -> bool {
        if let Some(title) = state.title.take() {
            tx.set_title(title);
            return true;
        }
        false
    }

    fn lifecycle_close_request(state: &mut LifecycleState, _: &mut Tx) -> rune::CloseResponse {
        if state
            .close_request
            .as_ref()
            .is_none_or(|callback| callback())
        {
            rune::CloseResponse::Close
        } else {
            rune::CloseResponse::Defer
        }
    }

    fn lifecycle_closed(state: &mut LifecycleState, _: &mut Tx) {
        if let Some(callback) = &state.closed {
            callback();
        }
    }

    fn lifecycle_quitting(state: &mut LifecycleState, _: &mut Tx) {
        if let Some(callback) = &state.quitting {
            callback();
        }
    }

    pub struct NativeLifecycleWindow {
        spec: rune::WindowSpec<LifecycleState>,
        state: LifecycleState,
    }

    impl NativeLifecycleWindow {
        pub fn new(
            key: impl Into<String>,
            title: impl Into<String>,
            width: f32,
            height: f32,
            tree: El,
        ) -> Self {
            let mut app = AppSpec::new("Rune", (width, height), lifecycle_init, lifecycle_view);
            // AppSpec takes a static startup title. Apply caller content on the
            // first turn through the same transaction used for later title changes.
            app.poll = Some(lifecycle_poll);
            let spec = rune::WindowSpec::new(key, app)
                .on_close_request(lifecycle_close_request)
                .on_close(lifecycle_closed)
                .on_quit(lifecycle_quitting);
            Self {
                spec,
                state: LifecycleState {
                    tree,
                    title: Some(title.into()),
                    ..lifecycle_init()
                },
            }
        }

        pub fn options(mut self, options: WindowOptions) -> Self {
            self.spec = self.spec.options(options);
            self
        }

        pub fn cpu_first(mut self, policy: CpuFirst) -> Self {
            self.spec = self.spec.cpu_first(policy);
            self
        }

        /// Return true to close. Return false to defer the native request.
        pub fn on_close_request(mut self, callback: impl Fn() -> bool + 'static) -> Self {
            self.state.close_request = Some(Box::new(callback));
            self
        }

        pub fn on_close(mut self, callback: impl Fn() -> i64 + 'static) -> Self {
            self.state.closed = Some(Box::new(callback));
            self
        }

        pub fn on_quit(mut self, callback: impl Fn() -> i64 + 'static) -> Self {
            self.state.quitting = Some(Box::new(callback));
            self
        }

        pub fn on_ready(mut self, callback: impl Fn() -> i64 + 'static) -> Self {
            self.spec = self.spec.on_ready(move |_| {
                callback();
            });
            self
        }

        pub fn on_display_close(mut self, callback: impl Fn() -> i64 + 'static) -> Self {
            self.spec = self.spec.on_display_close(move || {
                callback();
            });
            self
        }
    }

    /// Close the window from an explicit confirmation, bypassing its close guard.
    pub fn lifecycle_confirm_close(element: El, callback: impl Fn() -> i64 + 'static) -> El {
        element.on_press(move |_: &mut LifecycleState, tx: &mut Tx| {
            callback();
            tx.close_window();
        })
    }

    thread_local! {
        static LIFECYCLE_WINDOW: RefCell<Option<NativeLifecycleWindow>> = const { RefCell::new(None) };
    }

    pub fn stage_lifecycle_window(window: NativeLifecycleWindow) -> bool {
        LIFECYCLE_WINDOW.with(|slot| {
            let mut pending = slot.borrow_mut();
            if pending.is_some() {
                return false;
            }
            *pending = Some(window);
            true
        })
    }

    pub fn run_lifecycle_window() -> bool {
        let Some(window) = LIFECYCLE_WINDOW.with(|slot| slot.borrow_mut().take()) else {
            return false;
        };
        rune::orderly_exit();
        match rune::try_run_windows_with_args(rune::RunOptions::default(), [], move |_| {
            [window.spec.state(window.state)]
        }) {
            Ok(()) => true,
            Err(error) => {
                eprintln!("{error}");
                false
            }
        }
    }
}

pub use owned_window_lifecycle::{
    NativeLifecycleWindow, lifecycle_confirm_close, run_lifecycle_window, stage_lifecycle_window,
};
