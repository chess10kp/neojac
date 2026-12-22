use super::*;

// The callback sees an owned snapshot and a revocable request queue.
// No Rune borrow crosses the Jac boundary.
mod component_context {
    use super::{Cx, El, Env, Runtime, Tx, el};
    use std::cell::{Cell, RefCell};
    use std::rc::{Rc, Weak};

    #[derive(Clone)]
    pub struct Environment {
        env: Env,
        contrast: bool,
        motion: bool,
        locale: Option<String>,
        inset: f32,
        touch: bool,
    }

    impl Environment {
        fn capture(cx: &Cx<Root>) -> Self {
            Self {
                env: cx.env(),
                contrast: cx.system_increased_contrast(),
                motion: cx.system_reduced_motion(),
                locale: cx.locale().map(str::to_owned),
                inset: cx.titlebar_inset(),
                touch: cx.touch_controls(),
            }
        }
        pub fn dark(&self) -> bool {
            self.env.system_dark
        }
        pub fn scale(&self) -> f32 {
            self.env.scale
        }
        pub fn increased_contrast(&self) -> bool {
            self.contrast
        }
        pub fn reduced_motion(&self) -> bool {
            self.motion
        }
        pub fn locale(&self) -> String {
            self.locale.clone().unwrap_or_default()
        }
        pub fn titlebar_inset(&self) -> f32 {
            self.inset
        }
        pub fn touch_controls(&self) -> bool {
            self.touch
        }
        pub fn kit(&self) -> rune_kit::Kit {
            rune_kit::Kit::neutral(self.dark())
        }
    }

    enum Requests {
        View {
            env: Environment,
            tree: Option<El>,
            foreground: Option<rune::Color>,
        },
        Input {
            focus: Option<String>,
            title: Option<String>,
        },
    }

    // The active scope is owned on the Rust call stack. Escaped Jac handles
    // retain only Weak references to their original scope, never a later one.
    type Pending = RefCell<Option<Requests>>;
    #[derive(Default)]
    struct Active {
        bound: Cell<bool>,
        current: RefCell<Weak<Pending>>,
    }
    pub struct ContextPort(Rc<Active>);
    pub struct ViewScope(Weak<Pending>);
    pub struct InputScope(Weak<Pending>);

    impl ContextPort {
        pub fn new() -> Self {
            Self(Rc::new(Active::default()))
        }
        pub fn view(&self) -> ViewScope {
            ViewScope(self.0.current.borrow().clone())
        }
        pub fn input(&self) -> InputScope {
            InputScope(self.0.current.borrow().clone())
        }

        pub fn host(&self, render: impl Fn() -> i64 + 'static) -> ContextHost {
            if self.0.bound.replace(true) {
                return ContextHost(RefCell::new(None));
            }
            let state = Root {
                port: self.0.clone(),
                render: Box::new(render),
                result: 0,
                errors: Cell::new(0),
            };
            ContextHost(RefCell::new(Some(Runtime::new(
                state,
                view,
                (320., 240.),
                Env::new(true, 1.0),
            ))))
        }

        pub fn pressable(&self, tree: El, handler: impl Fn() -> i64 + 'static) -> El {
            let owner = Rc::downgrade(&self.0);
            tree.on_press(move |state: &mut Root, tx: &mut Tx| {
                if !Weak::ptr_eq(&owner, &Rc::downgrade(&state.port)) {
                    return;
                }
                state.result = -1;
                let batch = Requests::Input {
                    focus: None,
                    title: None,
                };
                if let Some(Requests::Input { focus, title }) = state.call(batch, &handler) {
                    apply_input(tx, focus, title);
                    state.result = 1;
                }
            })
        }
    }

    impl ViewScope {
        pub fn active(&self) -> bool {
            self.0
                .upgrade()
                .is_some_and(|p| matches!(*p.borrow(), Some(Requests::View { .. })))
        }
        pub fn snapshot(&self) -> Option<Environment> {
            let pending = self.0.upgrade()?;
            match &*pending.borrow() {
                Some(Requests::View { env, .. }) => Some(env.clone()),
                _ => None,
            }
        }
        pub fn publish(&self, value: El) -> bool {
            let Some(p) = self.0.upgrade() else {
                return false;
            };
            let mut slot = p.borrow_mut();
            if let Some(Requests::View { tree, .. }) = &mut *slot {
                if tree.is_none() {
                    *tree = Some(value);
                    return true;
                }
            }
            false
        }
        pub fn foreground(&self, value: rune::Color) -> bool {
            let Some(p) = self.0.upgrade() else {
                return false;
            };
            if let Some(Requests::View { foreground, .. }) = &mut *p.borrow_mut() {
                *foreground = Some(value);
                return true;
            }
            false
        }
    }

    impl InputScope {
        pub fn focus(&self, key: impl Into<String>) -> bool {
            let Some(p) = self.0.upgrade() else {
                return false;
            };
            if let Some(Requests::Input { focus, .. }) = &mut *p.borrow_mut() {
                *focus = Some(key.into());
                return true;
            }
            false
        }
        pub fn title(&self, value: impl Into<String>) -> bool {
            let Some(p) = self.0.upgrade() else {
                return false;
            };
            if let Some(Requests::Input { title, .. }) = &mut *p.borrow_mut() {
                *title = Some(value.into());
                return true;
            }
            false
        }
    }

    fn apply_input(tx: &mut Tx, focus: Option<String>, title: Option<String>) {
        if let Some(key) = focus {
            tx.focus(key, true);
        }
        if let Some(name) = title {
            tx.set_title(name);
        }
    }

    struct Root {
        port: Rc<Active>,
        render: Box<dyn Fn() -> i64>,
        result: i64,
        errors: Cell<i64>,
    }

    impl Root {
        fn call(&self, requests: Requests, handler: &dyn Fn() -> i64) -> Option<Requests> {
            if self.port.current.borrow().upgrade().is_some() {
                return None;
            }
            let batch = Rc::new(RefCell::new(Some(requests)));
            self.port.current.replace(Rc::downgrade(&batch));
            if handler() == 1 { batch.take() } else { None }
        }
    }

    fn view(state: &Root, cx: &mut Cx<Root>) -> El {
        let batch = Requests::View {
            env: Environment::capture(cx),
            tree: None,
            foreground: None,
        };
        if let Some(Requests::View {
            tree: Some(tree),
            foreground,
            ..
        }) = state.call(batch, &*state.render)
        {
            if let Some(color) = foreground {
                cx.foreground(color);
            }
            tree
        } else {
            state.errors.set(state.errors.get() + 1);
            el()
        }
    }

    pub struct ContextHost(RefCell<Option<Runtime<Root>>>);
    impl ContextHost {
        fn access<T>(&self, run: impl FnOnce(&mut Runtime<Root>) -> T) -> Option<T> {
            let mut slot = self.0.try_borrow_mut().ok()?;
            let rt = slot.as_mut()?;
            let result = run(rt);
            if rt.state.errors.get() == 0 {
                return Some(result);
            }
            // A render error may have installed a fallback. Retire this host.
            let retired = slot.take();
            drop(slot);
            drop(retired);
            None
        }

        pub fn configure(&self, dark: bool, contrast: bool, motion: bool) -> bool {
            self.access(|rt| {
                rt.set_system_dark(dark);
                rt.set_system_increased_contrast(contrast);
                rt.set_system_reduced_motion(motion);
                rt.invalidate();
                rt.frame(0.);
            })
            .is_some()
        }

        pub fn click(&self, key: impl Into<String>) -> i64 {
            self.access(|rt| {
                let Some((x, y)) = rt.find(&key.into()) else {
                    return -1;
                };
                rt.state.result = 0;
                rt.pointer_down(x, y);
                rt.pointer_up(x, y);
                rt.frame(1. / 60.);
                rt.state.result
            })
            .unwrap_or(-1)
        }

        pub fn focused(&self) -> String {
            self.access(|rt| rt.presented_focus_key().unwrap_or_default().to_owned())
                .unwrap_or_default()
        }

        pub fn close(&self) -> bool {
            let Ok(mut slot) = self.0.try_borrow_mut() else {
                return false;
            };
            let retired = slot.take();
            drop(slot);
            drop(retired);
            true
        }
    }
}

pub use component_context::{ContextHost, ContextPort, Environment, InputScope, ViewScope};

#[cfg(test)]
mod context_tests {
    use super::*;
    use std::rc::Rc;

    #[test]
    fn owned_snapshots_and_revoked_requests() {
        let port = Rc::new(ContextPort::new());
        let source = port.clone();
        let scopes = Rc::new(RefCell::new(Vec::<ViewScope>::new()));
        let saved = scopes.clone();
        let values = Rc::new(RefCell::new(Vec::<Environment>::new()));
        let history = values.clone();
        let host = port.host(move || {
            let scope = source.view();
            assert!(scope.active() && !source.input().focus("no"));
            assert!(saved.borrow().iter().all(|s| !s.active()));
            let env = scope.snapshot().unwrap();
            let tree = Switch::new(true).build(&env.kit());
            assert!(scope.publish(tree));
            assert!(!scope.publish(el()));
            history.borrow_mut().push(env);
            saved.borrow_mut().push(scope);
            1
        });
        assert!(host.configure(true, false, false));
        assert!(host.configure(false, true, true));
        let snapshots = values.borrow();
        let last = snapshots.last().unwrap();
        assert!(snapshots[0].dark() && !last.dark());
        assert!(last.increased_contrast() && last.reduced_motion());
        assert!(scopes.borrow().iter().all(|scope| !scope.publish(el())));
        assert!(host.close() && host.close());
        assert!(!host.configure(true, false, false));
        assert!(!port.host(|| 1).configure(true, false, false));
    }

    #[test]
    fn input_is_transactional() {
        for success in [false, true] {
            let port = Rc::new(ContextPort::new());
            let source = port.clone();
            let saved = Rc::new(RefCell::new(Vec::new()));
            let handlers = saved.clone();
            let host = port.host(move || {
                let callback = source.clone();
                let input_log = handlers.clone();
                let button = source.pressable(el().size(100., 40.).key("add"), move || {
                    let input = callback.input();
                    assert!(!callback.view().active() && input.focus("target"));
                    input_log.borrow_mut().push(input);
                    if success { 1 } else { 0 }
                });
                let target = el().size(100., 40.).focusable(true).key("target");
                assert!(source.view().publish(rune::col().child(button).child(target)));
                1
            });
            assert!(host.configure(true, false, false));
            assert_eq!(host.click("add"), if success { 1 } else { -1 });
            assert_eq!(host.focused() == "target", success);
            assert!(!saved.borrow()[0].title("late"));
            assert!(host.close());
        }
    }

    #[test]
    fn failed_view_retires_host() {
        let host = ContextPort::new().host(|| 0);
        assert!(!host.configure(true, false, false));
        assert_eq!(host.click("unused"), -1);
        assert!(!host.configure(false, false, false));
        assert!(host.close());
    }
}
