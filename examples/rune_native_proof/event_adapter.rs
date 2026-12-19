// Append to the staged Rune host. All event arguments are owned values.
// Rune's App and Tx borrows stay inside these handlers.
#[cfg(feature = "view-outcomes")]
mod typed_events {
    use super::{App, ComponentHost, El, Installation, Tx};
    use rune::{GesturePhase, Key, KeyEvent, MagnifyEvent, PointerButton, PointerEvent, RotateEvent, WheelEvent};
    use std::cell::{Cell, RefCell};
    use std::path::PathBuf;
    use std::rc::{Rc, Weak};

    pub struct KeySnapshot {
        event: KeyEvent,
        repeat: bool,
    }

    impl KeySnapshot {
        pub fn kind(&self) -> &'static str {
            match &self.event.key {
                Key::Text(_) => "Text",
                Key::Command(_) => "Command",
                Key::Function(_) => "Function",
                Key::Modifier { .. } => "Modifier",
                Key::Media(_) => "Media",
                Key::Enter => "Enter",
                Key::Backspace => "Backspace",
                Key::Delete => "Delete",
                Key::Left => "Left",
                Key::Right => "Right",
                Key::Up => "Up",
                Key::Down => "Down",
                Key::Home => "Home",
                Key::End => "End",
                Key::PageUp => "PageUp",
                Key::PageDown => "PageDown",
                Key::Insert => "Insert",
                Key::PrintScreen => "PrintScreen",
                Key::ScrollLock => "ScrollLock",
                Key::Pause => "Pause",
                Key::Escape => "Escape",
                Key::Tab => "Tab",
                Key::ContextMenu => "ContextMenu",
                _ => "Unknown",
            }
        }

        pub fn text(&self) -> &str {
            match &self.event.key {
                Key::Text(text) => text,
                _ => "",
            }
        }

        pub fn command(&self, key: char) -> bool {
            self.event.is_command(key)
        }
        pub fn shift(&self) -> bool {
            self.event.mods.shift
        }
        pub fn primary(&self) -> bool {
            self.event.mods.cmd
        }
        pub fn ctrl(&self) -> bool {
            self.event.mods.ctrl
        }
        pub fn alt(&self) -> bool {
            self.event.mods.alt
        }
        pub fn logo(&self) -> bool {
            self.event.mods.logo
        }
        pub fn repeat(&self) -> bool {
            self.repeat
        }
    }

    pub struct PointerSnapshot {
        point: PointerEvent,
        button: Option<PointerButton>,
    }

    impl PointerSnapshot {
        pub fn x(&self) -> f64 {
            self.point.x.into()
        }
        pub fn y(&self) -> f64 {
            self.point.y.into()
        }
        pub fn window_x(&self) -> f64 {
            self.point.window_x.into()
        }
        pub fn window_y(&self) -> f64 {
            self.point.window_y.into()
        }
        pub fn pressing(&self) -> bool {
            self.point.pressing
        }
        pub fn primary(&self) -> bool {
            self.button == Some(PointerButton::Primary)
        }
        pub fn secondary(&self) -> bool {
            self.button == Some(PointerButton::Secondary)
        }
    }

    pub struct PasteSnapshot(String);

    impl PasteSnapshot {
        pub fn text(&self) -> &str {
            &self.0
        }
        pub fn byte_len(&self) -> i64 {
            self.0.len() as i64
        }
    }

    fn phase_name(phase: GesturePhase) -> &'static str {
        match phase {
            GesturePhase::Began => "Began",
            GesturePhase::Moved => "Moved",
            GesturePhase::Ended => "Ended",
        }
    }

    fn parse_phase(phase: &str) -> Option<GesturePhase> {
        match phase {
            "Began" => Some(GesturePhase::Began),
            "Moved" => Some(GesturePhase::Moved),
            "Ended" => Some(GesturePhase::Ended),
            _ => None,
        }
    }

    pub struct WheelSnapshot(WheelEvent);

    impl WheelSnapshot {
        pub fn dx(&self) -> f64 { self.0.dx.into() }
        pub fn dy(&self) -> f64 { self.0.dy.into() }
        pub fn x(&self) -> f64 { self.0.x.into() }
        pub fn y(&self) -> f64 { self.0.y.into() }
        pub fn shift(&self) -> bool { self.0.mods.shift }
        pub fn primary(&self) -> bool { self.0.mods.cmd }
        pub fn ctrl(&self) -> bool { self.0.mods.ctrl }
        pub fn alt(&self) -> bool { self.0.mods.alt }
        pub fn logo(&self) -> bool { self.0.mods.logo }
        pub fn phase(&self) -> &'static str { phase_name(self.0.phase) }
        pub fn precise(&self) -> bool { self.0.precise }
        pub fn momentum(&self) -> bool { self.0.momentum }
        pub fn notch(&self) -> bool { self.0.notch }
        pub fn touch(&self) -> bool { self.0.touch }
    }

    pub struct MagnifySnapshot(MagnifyEvent);

    impl MagnifySnapshot {
        pub fn delta(&self) -> f64 { self.0.delta.into() }
        pub fn x(&self) -> f64 { self.0.x.into() }
        pub fn y(&self) -> f64 { self.0.y.into() }
        pub fn phase(&self) -> &'static str { phase_name(self.0.phase) }
        pub fn wheel(&self) -> bool { self.0.wheel }
    }

    pub struct RotateSnapshot(RotateEvent);

    impl RotateSnapshot {
        pub fn degrees(&self) -> f64 { self.0.degrees.into() }
        pub fn x(&self) -> f64 { self.0.x.into() }
        pub fn y(&self) -> f64 { self.0.y.into() }
        pub fn phase(&self) -> &'static str { phase_name(self.0.phase) }
    }

    pub struct FileDropSnapshot(Vec<PathBuf>);

    impl FileDropSnapshot {
        pub fn count(&self) -> i64 { self.0.len() as i64 }

        /// Returns None for an invalid index or a path that cannot round-trip through UTF-8.
        pub fn path(&self, index: i64) -> Option<String> {
            self.0.get(usize::try_from(index).ok()?)?.to_str().map(str::to_owned)
        }

        /// Display only. Invalid Unicode is shown with a replacement character.
        pub fn display_path(&self, index: i64) -> Option<String> {
            Some(self.0.get(usize::try_from(index).ok()?)?.to_string_lossy().into_owned())
        }
    }

    // One identity per installed scene. The host replaces its installation Rc
    // on every install. Weak ownership avoids retaining the tree or live host.
    #[derive(Default)]
    struct Binding {
        owner: RefCell<Weak<RefCell<Option<Installation>>>>,
        used: Cell<bool>,
        retired: Cell<bool>,
        handlers: Cell<i64>,
        payload: RefCell<Option<Payload>>,
    }

    #[derive(Default)]
    pub struct EventScope(Rc<Binding>);

    struct Registration(Rc<Binding>);

    // Keep the foreign callback ABI scalar. A Jac adapter takes the owned
    // value before dispatching to a typed user callback.
    enum Payload {
        Key(KeySnapshot),
        Pointer(PointerSnapshot),
        Paste(PasteSnapshot),
        Wheel(WheelSnapshot),
        Magnify(MagnifySnapshot),
        Rotate(RotateSnapshot),
        FileDrop(FileDropSnapshot),
        Focus,
    }

    struct ClearPayload<'a>(&'a Binding);
    impl Drop for ClearPayload<'_> {
        fn drop(&mut self) {
            self.0.payload.borrow_mut().take();
        }
    }

    impl Drop for Registration {
        fn drop(&mut self) {
            self.0.handlers.set(self.0.handlers.get() - 1);
        }
    }

    impl Registration {
        fn deliver(
            &self,
            app: &mut App,
            tx: &mut Tx,
            payload: Payload,
            call: impl FnOnce() -> i64,
        ) -> bool {
            let Some(owner) = self.0.owner.borrow().upgrade() else {
                return false;
            };
            if !Rc::ptr_eq(&owner, &app.installation) || owner.borrow().is_some() {
                return false;
            }
            if self.0.payload.borrow().is_some() {
                return false;
            }
            *self.0.payload.borrow_mut() = Some(payload);
            let _clear = ClearPayload(&self.0);
            // No internal mutable borrow spans an application callback.
            app.received = call();
            if app.component_poll.is_some() {
                tx.wake_after(std::time::Duration::ZERO);
            }
            app.received == 1
        }
    }

    impl EventScope {
        pub fn new() -> Self {
            Self::default()
        }

        fn register(&self) -> Registration {
            self.0.handlers.set(self.0.handlers.get() + 1);
            Registration(self.0.clone())
        }

        pub fn retained(&self) -> i64 {
            self.0.handlers.get()
        }

        pub fn active(&self) -> bool {
            self.0.owner.borrow().strong_count() != 0
        }

        pub fn retire(&self) {
            self.0.used.set(true);
            self.0.retired.set(true);
            *self.0.owner.borrow_mut() = Weak::new();
        }

        // A scope cannot be rebound, even after a failed acknowledgement.
        pub fn install(
            &self,
            host: &ComponentHost,
            tree: El,
            revision: i64,
            ack: impl Fn(i64) -> i64 + 'static,
        ) -> bool {
            if self.0.used.replace(true) {
                return false;
            }
            let binding = self.0.clone();
            if !host.install(tree, revision, move |id| {
                let result = ack(id);
                if binding.retired.get() { -1 } else { result }
            }) {
                return false;
            }
            let slot = host.runtime.borrow();
            let Some(runtime) = slot.as_ref() else {
                return false;
            };
            *self.0.owner.borrow_mut() = Rc::downgrade(&runtime.state.installation);
            true
        }

        pub fn take_key(&self) -> KeySnapshot {
            let Some(Payload::Key(value)) = self.0.payload.borrow_mut().take() else {
                panic!("no pending key event");
            };
            value
        }

        pub fn take_pointer(&self) -> PointerSnapshot {
            let Some(Payload::Pointer(value)) = self.0.payload.borrow_mut().take() else {
                panic!("no pending pointer event");
            };
            value
        }

        pub fn take_paste(&self) -> PasteSnapshot {
            let Some(Payload::Paste(value)) = self.0.payload.borrow_mut().take() else {
                panic!("no pending paste event");
            };
            value
        }

        pub fn take_wheel(&self) -> WheelSnapshot {
            let Some(Payload::Wheel(value)) = self.0.payload.borrow_mut().take() else {
                panic!("no pending wheel event");
            };
            value
        }

        pub fn take_magnify(&self) -> MagnifySnapshot {
            let Some(Payload::Magnify(value)) = self.0.payload.borrow_mut().take() else {
                panic!("no pending magnify event");
            };
            value
        }

        pub fn take_rotate(&self) -> RotateSnapshot {
            let Some(Payload::Rotate(value)) = self.0.payload.borrow_mut().take() else {
                panic!("no pending rotate event");
            };
            value
        }

        pub fn take_file_drop(&self) -> FileDropSnapshot {
            let Some(Payload::FileDrop(value)) = self.0.payload.borrow_mut().take() else {
                panic!("no pending file drop event");
            };
            value
        }

        pub fn on_key(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_key::<App>(move |app, ev, tx| {
                let key = KeySnapshot {
                    event: ev.clone(),
                    repeat: tx.key_repeat(),
                };
                reg.deliver(app, tx, Payload::Key(key), &f)
            })
        }

        pub fn on_any_press(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_any_press::<App>(move |app, button, point, tx| {
                reg.deliver(
                    app,
                    tx,
                    Payload::Pointer(PointerSnapshot {
                        point,
                        button: Some(button),
                    }),
                    &f,
                );
            })
        }

        pub fn on_move(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_pointer_move_local::<App>(move |app, point, tx| {
                reg.deliver(
                    app,
                    tx,
                    Payload::Pointer(PointerSnapshot {
                        point,
                        button: None,
                    }),
                    &f,
                );
            })
        }

        pub fn on_paste(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_paste::<App>(move |app, text, tx| {
                reg.deliver(app, tx, Payload::Paste(PasteSnapshot(text.to_owned())), &f);
            })
        }

        pub fn on_wheel(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_wheel::<App>(move |app, event, tx| {
                reg.deliver(app, tx, Payload::Wheel(WheelSnapshot(event)), &f)
            })
        }

        pub fn on_magnify(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_magnify::<App>(move |app, event, tx| {
                reg.deliver(app, tx, Payload::Magnify(MagnifySnapshot(event)), &f)
            })
        }

        pub fn on_rotate(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_rotate::<App>(move |app, event, tx| {
                reg.deliver(app, tx, Payload::Rotate(RotateSnapshot(event)), &f)
            })
        }

        pub fn on_drop_files(&self, tree: El, f: impl Fn() -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_drop_files::<App>(move |app, paths, tx| {
                reg.deliver(app, tx, Payload::FileDrop(FileDropSnapshot(paths.to_vec())), &f);
            })
        }

        pub fn on_focus(&self, tree: El, f: impl Fn(bool) -> i64 + 'static) -> El {
            let reg = self.register();
            tree.on_focus_change::<App>(move |app, focused, tx| {
                reg.deliver(app, tx, Payload::Focus, || f(focused));
            })
        }
    }

    impl ComponentHost {
        pub fn send_text_key(&self, text: impl Into<String>, shift: bool) -> bool {
            self.input_event(|rt| {
                rt.key(KeyEvent {
                    key: Key::Text(text.into()),
                    mods: rune::Mods {
                        shift,
                        ..rune::Mods::default()
                    },
                })
            })
        }

        // Spatial input works before keyboard focus is acquired.
        fn spatial_input(&self, event: impl FnOnce(&mut super::Runtime<App>)) -> bool {
            let Ok(mut slot) = self.runtime.try_borrow_mut() else {
                return false;
            };
            let Some(mut runtime) = slot.take() else {
                return false;
            };
            event(&mut runtime);
            runtime.frame(1.0 / 60.0);
            *slot = Some(runtime);
            true
        }

        pub fn move_pointer(&self, x: f64, y: f64) -> bool {
            let (x, y) = (x as f32, y as f32);
            x.is_finite() && y.is_finite() && self.spatial_input(|rt| rt.pointer_move(x, y))
        }

        pub fn send_wheel(
            &self, x: f64, y: f64, dx: f64, dy: f64, precise: bool, phase: &str,
        ) -> bool {
            let Some(phase) = parse_phase(phase) else {
                return false;
            };
            let (x, y, dx, dy) = (x as f32, y as f32, dx as f32, dy as f32);
            [x, y, dx, dy].into_iter().all(f32::is_finite)
                && self.spatial_input(|rt| {
                    rt.wheel_event(WheelEvent::new(dx, dy).at(x, y).precise(precise).phase(phase))
                })
        }

        pub fn send_magnify(&self, x: f64, y: f64, delta: f64, phase: &str) -> bool {
            let Some(phase) = parse_phase(phase) else {
                return false;
            };
            let (x, y, delta) = (x as f32, y as f32, delta as f32);
            [x, y, delta].into_iter().all(f32::is_finite)
                && self.spatial_input(|rt| {
                    rt.magnify_event(MagnifyEvent::new(delta).at(x, y).phase(phase))
                })
        }

        pub fn send_rotate(&self, x: f64, y: f64, degrees: f64, phase: &str) -> bool {
            let Some(phase) = parse_phase(phase) else {
                return false;
            };
            let (x, y, degrees) = (x as f32, y as f32, degrees as f32);
            [x, y, degrees].into_iter().all(f32::is_finite)
                && self.spatial_input(|rt| {
                    rt.rotate_event(RotateEvent::new(degrees).at(x, y).phase(phase))
                })
        }

        pub fn send_drop_file(&self, x: f64, y: f64, path: impl Into<String>) -> bool {
            let (x, y) = (x as f32, y as f32);
            let path = path.into();
            x.is_finite() && y.is_finite() && !path.is_empty() && !path.contains('\0')
                && self.spatial_input(|rt| rt.drop_files(vec![PathBuf::from(path)], Some((x, y))))
        }
    }

    pub fn clone_event_tree(tree: &El) -> El {
        tree.clone()
    }
}

#[cfg(feature = "view-outcomes")]
pub use typed_events::{
    EventScope, FileDropSnapshot, KeySnapshot, MagnifySnapshot, PasteSnapshot, PointerSnapshot,
    RotateSnapshot, WheelSnapshot,
    clone_event_tree,
};
