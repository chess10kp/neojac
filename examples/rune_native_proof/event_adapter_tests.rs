// Append to the staged host after event_adapter.rs.
#[cfg(all(test, feature = "view-outcomes"))]
mod event_adapter_tests {
    use super::*;
    use std::rc::Rc;

    fn sensor() -> El {
        el().key("input").focusable(true).size(320., 240.)
    }

    #[test]
    fn typed_input_preserves_owned_snapshots_after_shutdown() {
        let host = ComponentHost::new(320., 240.);
        let scope = Rc::new(EventScope::new());
        let keys = Rc::new(RefCell::new(Vec::new()));
        let clicks = Rc::new(RefCell::new(Vec::new()));
        let moves = Rc::new(RefCell::new(Vec::new()));
        let pastes = Rc::new(RefCell::new(Vec::new()));
        let focus = Rc::new(RefCell::new(Vec::new()));
        let tree = scope.on_key(sensor(), {
            let scope = scope.clone();
            let keys = keys.clone();
            move || {
                keys.borrow_mut().push(scope.take_key());
                1
            }
        });
        let tree = scope.on_any_press(tree, {
            let scope = scope.clone();
            let clicks = clicks.clone();
            move || {
                clicks.borrow_mut().push(scope.take_pointer());
                1
            }
        });
        let tree = scope.on_move(tree, {
            let scope = scope.clone();
            let moves = moves.clone();
            move || {
                moves.borrow_mut().push(scope.take_pointer());
                1
            }
        });
        let tree = scope.on_paste(tree, {
            let scope = scope.clone();
            let pastes = pastes.clone();
            move || {
                pastes.borrow_mut().push(scope.take_paste());
                1
            }
        });
        let tree = scope.on_focus(tree, {
            let focus = focus.clone();
            move |value| {
                focus.borrow_mut().push(value);
                1
            }
        });
        assert!(scope.install(&host, tree, 1, |id| id));
        assert_eq!(scope.retained(), 5);
        assert!(host.move_pointer(64., 72.));
        assert!(host.focus("input"));
        assert!(host.send_text_key("日", true));
        assert!(host.paste("a\0日🎵"));
        host.click("input");
        assert!(host.close());
        assert!(!scope.active());
        assert_eq!(scope.retained(), 0);
        let keys = keys.borrow();
        assert_eq!(keys.len(), 1);
        assert_eq!(keys[0].kind(), "Text");
        assert_eq!(keys[0].text(), "日");
        assert!(keys[0].shift() && !keys[0].repeat());
        let clicks = clicks.borrow();
        assert_eq!(clicks.len(), 1);
        assert!(clicks[0].primary() && clicks[0].pressing());
        assert_eq!((clicks[0].x(), clicks[0].window_y()), (160., 120.));
        assert_eq!(moves.borrow()[0].window_x(), 64.);
        assert_eq!(pastes.borrow()[0].text(), "a\0日🎵");
        assert_eq!(pastes.borrow()[0].byte_len(), 9);
        assert!(focus.borrow()[0]);
    }

    #[test]
    fn registrations_are_scoped_to_one_installation_even_on_clones() {
        let owner = ComponentHost::new(320., 240.);
        let other = ComponentHost::new(320., 240.);
        let scope = EventScope::new();
        let hits = Rc::new(std::cell::Cell::new(0));
        let tree = scope.on_key(sensor(), {
            let hits = hits.clone();
            move || {
                hits.set(hits.get() + 1);
                1
            }
        });
        let copy = clone_event_tree(&tree);
        assert!(scope.install(&owner, tree, 1, |id| id));
        assert!(!scope.install(&other, sensor(), 1, |id| id));
        assert!(other.install(copy, 1, |id| id));
        assert!(other.focus("input") && other.send_text_key("wrong", false));
        assert_eq!(hits.get(), 0);
        assert!(owner.focus("input") && owner.send_text_key("right", false));
        assert_eq!(hits.get(), 1);
        assert!(owner.install(sensor(), 2, |id| id));
        assert!(!scope.active());
        assert_eq!(scope.retained(), 1);
        assert!(other.send_text_key("late", false));
        assert_eq!(hits.get(), 1);
        assert!(other.close());
        assert_eq!(scope.retained(), 0);
    }

    #[cfg(unix)]
    #[test]
    fn spatial_input_retains_wheel_and_file_paths_after_retirement() {
        use std::{ffi::OsString, os::unix::ffi::OsStringExt, path::PathBuf};
        let host = ComponentHost::new(320., 240.);
        let scope = Rc::new(EventScope::new());
        let wheels = Rc::new(RefCell::new(Vec::new()));
        let drops = Rc::new(RefCell::new(Vec::new()));
        let tree = scope.on_wheel(sensor(), {
            let scope = scope.clone();
            let wheels = wheels.clone();
            move || {
                wheels.borrow_mut().push(scope.take_wheel());
                1
            }
        });
        let tree = scope.on_drop_files(tree, {
            let scope = scope.clone();
            let drops = drops.clone();
            move || {
                drops.borrow_mut().push(scope.take_file_drop());
                1
            }
        });
        assert!(scope.install(&host, tree, 1, |id| id));
        assert_eq!(scope.retained(), 2);
        assert!(host.send_wheel(50., 60., 3., 5., true, "Moved"));
        assert!(!host.send_wheel(50., 60., f64::NAN, 5., true, "Moved"));
        assert!(!host.send_wheel(50., 60., 3., 5., true, "unknown"));
        assert!(!host.send_drop_file(50., 60., ""));
        assert!(!host.send_drop_file(50., 60., "bad\0path"));
        {
            let mut slot = host.runtime.borrow_mut();
            let runtime = slot.as_mut().unwrap();
            let invalid = OsString::from_vec(b"non-utf8-\xff".to_vec());
            runtime.drop_files(
                vec![PathBuf::from("/tmp/日本語.txt"), invalid.into()],
                Some((50., 60.)),
            );
            runtime.frame(1. / 60.);
        }
        scope.retire();
        assert!(host.send_wheel(50., 60., 3., 5., true, "Moved"));
        assert!(host.send_drop_file(50., 60., "/tmp/late.txt"));
        assert!(host.close());
        assert_eq!(scope.retained(), 0);
        assert!(!host.send_wheel(50., 60., 3., 5., true, "Moved"));
        assert!(!host.send_drop_file(50., 60., "/tmp/closed.txt"));

        let wheels = wheels.borrow();
        assert_eq!(wheels.len(), 1);
        assert_eq!((wheels[0].x(), wheels[0].y()), (50., 60.));
        assert_eq!((wheels[0].dx(), wheels[0].dy()), (3., 5.));
        assert!(wheels[0].precise());
        assert_eq!(wheels[0].phase(), "Moved");
        let drops = drops.borrow();
        assert_eq!(drops.len(), 1);
        assert_eq!(drops[0].count(), 2);
        assert_eq!(drops[0].path(0).as_deref(), Some("/tmp/日本語.txt"));
        assert_eq!(drops[0].path(1), None);
        assert_eq!(drops[0].display_path(1).as_deref(), Some("non-utf8-�"));
        assert_eq!(drops[0].path(-1), None);
        assert_eq!(drops[0].display_path(2), None);
    }

    #[test]
    fn new_wheel_gesture_reaches_replacement_after_decline() {
        let host = ComponentHost::new(320., 240.);
        let first = Rc::new(EventScope::new());
        let next = Rc::new(EventScope::new());
        let first_hits = Rc::new(std::cell::Cell::new(0));
        let next_hits = Rc::new(std::cell::Cell::new(0));
        let tree = first.on_wheel(sensor(), {
            let first = first.clone();
            let hits = first_hits.clone();
            move || {
                let wheel = first.take_wheel();
                hits.set(hits.get() + 1);
                i64::from(wheel.dx() >= 0.)
            }
        });
        assert!(first.install(&host, tree, 1, |id| id));
        assert!(host.send_wheel(64., 72., 2., 3., true, "Moved"));
        assert!(host.send_wheel(64., 72., -2., 3., true, "Moved"));
        assert_eq!(first_hits.get(), 2);

        let tree = next.on_wheel(sensor(), {
            let next = next.clone();
            let hits = next_hits.clone();
            move || {
                assert_eq!(next.take_wheel().phase(), "Began");
                hits.set(hits.get() + 1);
                1
            }
        });
        assert!(next.install(&host, tree, 2, |id| id));
        assert!(host.send_wheel(20., 30., 5., 6., false, "Began"));
        assert_eq!(next_hits.get(), 1);
        assert!(host.close());
    }

    #[test]
    fn pinch_and_rotation_own_phases_payloads_and_scope() {
        let host = ComponentHost::new(320., 240.);
        let other = ComponentHost::new(320., 240.);
        let scope = Rc::new(EventScope::new());
        let pinches = Rc::new(RefCell::new(Vec::new()));
        let rotations = Rc::new(RefCell::new(Vec::new()));
        let tree = scope.on_magnify(sensor(), {
            let scope = scope.clone();
            let pinches = pinches.clone();
            move || {
                pinches.borrow_mut().push(scope.take_magnify());
                1
            }
        });
        let tree = scope.on_rotate(tree, {
            let scope = scope.clone();
            let rotations = rotations.clone();
            move || {
                rotations.borrow_mut().push(scope.take_rotate());
                1
            }
        });
        let copy = clone_event_tree(&tree);
        assert!(scope.install(&host, tree, 1, |id| id));
        assert!(other.install(copy, 1, |id| id));
        assert!(other.send_magnify(64., 72., 0.125, "Began"));
        assert!(other.send_rotate(64., 72., 15., "Began"));
        assert!(pinches.borrow().is_empty() && rotations.borrow().is_empty());

        assert!(host.send_magnify(64., 72., 0.125, "Began"));
        assert!(host.send_rotate(64., 72., 15., "Began"));
        assert!(host.send_magnify(96., 60., -0.25, "Moved"));
        assert!(host.send_rotate(96., 60., -30., "Moved"));
        assert!(host.send_magnify(96., 60., 0., "Ended"));
        assert!(host.send_rotate(96., 60., 0., "Ended"));
        assert!(!host.send_magnify(96., 60., f64::INFINITY, "Moved"));
        assert!(!host.send_rotate(96., 60., 1., "unknown"));

        assert!(host.send_magnify(64., 72., 0.5, "Began"));
        assert!(host.send_rotate(64., 72., 45., "Began"));
        scope.retire();
        assert!(host.send_magnify(64., 72., 0., "Ended"));
        assert!(host.send_rotate(64., 72., 0., "Ended"));
        assert!(host.close() && other.close());
        assert_eq!(scope.retained(), 0);
        assert!(!host.send_magnify(96., 60., 0.125, "Began"));
        assert!(!host.send_rotate(96., 60., 1., "Began"));

        let pinches = pinches.borrow();
        let rotations = rotations.borrow();
        assert_eq!(pinches.iter().map(MagnifySnapshot::phase).collect::<Vec<_>>(),
                   ["Began", "Moved", "Ended", "Began"]);
        assert_eq!(rotations.iter().map(RotateSnapshot::phase).collect::<Vec<_>>(),
                   ["Began", "Moved", "Ended", "Began"]);
        assert_eq!((pinches[1].delta(), pinches[1].x(), pinches[1].y()), (-0.25, 96., 60.));
        assert_eq!((rotations[1].degrees(), rotations[1].x(), rotations[1].y()), (-30., 96., 60.));
        assert!(!pinches[0].wheel());
    }

    #[test]
    fn revocation_during_ack_fails_closed() {
        let host = ComponentHost::new(320., 240.);
        let scope = Rc::new(EventScope::new());
        let binding = scope.clone();
        let tree = scope.on_key(sensor(), || panic!("revoked handler"));
        assert!(!scope.install(&host, tree, 1, move |id| {
            binding.retire();
            id
        }));
        assert!(!host.move_pointer(1., 1.));
        assert!(!scope.active());
        assert_eq!(scope.retained(), 0);
        assert!(host.close() && host.close());
    }
}
