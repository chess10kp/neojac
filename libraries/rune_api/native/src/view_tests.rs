use super::*;
use std::rc::Rc;

fn pending(token: i64, log: &Rc<RefCell<Vec<i64>>>, tree: El) -> App {
    let log = log.clone();
    let mut app = App::default();
    WindowTree {
        scene: ComponentScene::new(tree),
        installed: (token, Box::new(move |t| { log.borrow_mut().push(t); t })),
    }
    .install(&mut app);
    app
}

#[test]
fn marker_acknowledges_once_even_when_rune_runs_the_view_again() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let mut rt = Runtime::new(pending(3, &calls, rune::el()), view_app, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [3]);
    // A forced rebuild runs the view again. The marker is gone with the pending revision.
    rt.invalidate();
    rt.frame(0.);
    rt.invalidate();
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [3], "a view run again must not acknowledge again");
}

#[test]
fn marker_changes_neither_layout_nor_picks() {
    fn tree() -> El {
        rune::col().w_full().h_full().gap(12.0)
            .child(rune::el().key("a").size(100.0, 40.0))
            .child(rune::el().key("b").size(100.0, 40.0))
    }
    let calls = Rc::new(RefCell::new(Vec::new()));
    let mut with = Runtime::new(pending(1, &calls, tree()), view_app, (320., 240.), Env::new(true, 1.));
    let plain = App { tree: Some(tree()), ..App::default() };
    let mut without = Runtime::new(plain, view_app, (320., 240.), Env::new(true, 1.));
    for _ in 0..3 {
        with.frame(0.);
        without.frame(0.);
    }
    assert_eq!(*calls.borrow(), [1]);
    for (x, y) in [(1.0, 1.0), (50.0, 20.0), (50.0, 72.0)] {
        let rects = |rt: &Runtime<App>| rt.element_at(x, y).map(|p| p.rect());
        assert!(rects(&with).is_some());
        assert_eq!(rects(&with), rects(&without), "layout differs at ({x}, {y})");
    }
}

#[test]
fn a_newer_pending_revision_replaces_an_older_one_that_never_showed() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let mut app = pending(1, &calls, rune::el());
    let log = calls.clone();
    WindowTree {
        scene: ComponentScene::new(rune::el()),
        installed: (2, Box::new(move |t| { log.borrow_mut().push(t); t })),
    }
    .install(&mut app);
    let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [2]);
}

#[test]
fn view_acknowledges_only_selected_candidate_once() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let mut app = App::default();
    for token in [1, 2] {
        let log = calls.clone();
        WindowTree {
            scene: ComponentScene::new(rune::el()),
            installed: (
                token,
                Box::new(move |t| {
                    log.borrow_mut().push(t);
                    t
                }),
            ),
        }
        .install(&mut app);
    }
    assert!(calls.borrow().is_empty());
    let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [2]);
    rt.invalidate();
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [2]);
}

#[test]
fn persistent_host_isolates_roots_and_blocks_nested_input() {
    let host = Rc::new(ComponentHost::new(320., 240.));
    let other = ComponentHost::new(320., 240.);
    let calls = Rc::new(RefCell::new(Vec::new()));
    assert!(other.install(on_press(rune::el().key("same"), || 42), 1, |t| t));
    for token in 1..=4 {
        let log = calls.clone();
        let weak = Rc::downgrade(&host);
        let button = on_press(rune::el().key("same"), move || token);
        assert!(host.install(button, token, move |t| {
            let nested = weak.upgrade().unwrap();
            assert_eq!(nested.click("same"), -1);
            assert!(!nested.close());
            log.borrow_mut().push(t);
            t
        }));
        assert_eq!(host.click("same"), token);
        assert_eq!(other.click("same"), 42);
    }
    assert_eq!(*calls.borrow(), [1, 2, 3, 4]);
    assert!(host.close());
    assert!(host.close());
    assert_eq!(host.click("same"), -1);
    assert!(!host.install(rune::el(), 5, |t| t));
    assert_eq!(other.click("same"), 42);
}

#[test]
fn persistent_rejects_replay_and_fails_closed_on_bad_ack() {
    let host = Rc::new(ComponentHost::new(320., 240.));
    let weak = Rc::downgrade(&host);
    let button = on_press(rune::el().key("ok"), move || {
        let nested = weak.upgrade().unwrap();
        assert_eq!(nested.click("ok"), -1);
        assert!(!nested.install(rune::el(), 9, |t| t));
        assert!(!nested.close());
        42
    });
    assert!(host.install(button, 2, |t| t));
    for token in [1, 2] {
        assert!(!host.install(rune::el(), token, |_| panic!("unexpected ack")));
        assert_eq!(host.click("ok"), 42);
    }
    assert!(!host.install(on_press(rune::el().key("bad"), || 3), 3, |_| -1));
    assert_eq!(host.click("bad"), -1);
    assert!(!host.install(rune::el(), 4, |t| t));
    assert!(host.close());
}

#[test]
fn editor_store_preserves_unicode_and_owns_notifications() {
    let host = ComponentHost::new(320., 240.);
    let other = ComponentHost::new(320., 240.);
    let id = host.editor("a🎵z");
    assert!(!other.editor_valid(&id));
    assert!(!other.editor_insert(&id, "wrong"));
    assert!(!host.editor_select(&id, 1, 2));
    assert!(host.editor_select(&id, 1, 5));
    assert_eq!(host.editor_selected(&id), "🎵");
    assert!(host.editor_insert(&id, "ø"));
    assert_eq!(host.take_editor_change(&id), "aøz");
    assert!(!host.editor_changed(&id));
    assert!(host.editor_replace(&id, ""));
    assert!(host.editor_changed(&id));
    assert_eq!(host.take_editor_change(&id), "");
    let input = || ComponentScene::new(rune::col()).input(&id, "field", "Name", &Kit::neutral(true));
    assert!(host.install_scene(input(), 1, |t| t));
    assert!(host.focus("field"));
    assert!(host.paste("abc"));
    assert_eq!(host.take_editor_change(&id), "abc");
    assert!(host.install_scene(input(), 2, |t| t));
    assert!(host.preedit("に"));
    assert!(host.editor_composing(&id));
    assert_eq!(host.editor_text(&id), "abc");
    assert!(host.commit_text("日"));
    assert_eq!(host.take_editor_change(&id), "abc日");
    assert!(!host.editor_composing(&id));
    assert!(host.editor_replace(&id, "mounted-edit"));
    assert!(host.runtime.borrow().as_ref().unwrap().accessibility_json().to_string().contains("mounted-edit"));
    assert!(host.close());
    assert!(!host.editor_valid(&id));
    assert!(!host.paste("x"));
}

#[test]
fn editor_retained_by_cloned_element_then_swept() {
    let host = ComponentHost::new(320., 240.);
    let id = host.editor("abc");
    let input = ComponentScene::new(rune::col()).input(&id, "field", "Name", &Kit::neutral(true)).render(&host.runtime.borrow().as_ref().unwrap().state.editors);
    let clone = input.clone();
    drop(input);
    drop(id);
    let count = || {
        let mut slot = host.runtime.borrow_mut();
        let editors = &mut slot.as_mut().unwrap().state.editors;
        editors.sweep();
        editors.drafts.len()
    };
    assert_eq!(count(), 1);
    drop(clone);
    assert_eq!(count(), 0);
}

#[test]
fn editor_scene_checks_nested_ownership_and_multiline_input() {
    let host = ComponentHost::new(320., 240.);
    let other = ComponentHost::new(320., 240.);
    let id = host.editor("");
    let scene = |id| ComponentScene::new(rune::col()).branch(
        ComponentScene::new(rune::col()).area(id, "notes", "Notes", &Kit::neutral(true)),
    );
    assert!(host.install_scene(scene(&id), 1, |t| t));
    assert!(!host.install_scene(scene(&other.editor("")), 2, |t| t));
    assert!(!host.focus("missing"));
    assert!(host.focus("notes"));
    assert!(host.paste("line 1\nline 2"));
    assert_eq!(host.take_editor_change(&id), "line 1\nline 2");
}

#[test]
fn component_poll_drives_updates_after_each_marker() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let initial = calls.clone();
    let next = calls.clone();
    let polls = Rc::new(std::cell::Cell::new(0));
    let count = polls.clone();
    stage_component_window(ComponentScene::new(rune::el()), 1, move |t| {
        initial.borrow_mut().push(t);
        t
    }, move || {
        count.set(count.get() + 1);
        if count.get() != 1 { return 0; }
        let log = next.clone();
        update_window_revision(ComponentScene::new(rune::el().key("second")), 2, move |t| {
            log.borrow_mut().push(t);
            t
        });
        2
    });
    let mut rt = Runtime::new(window_init(), view_app, (320., 240.), Env::new(true, 1.));
    rt.poll = Some(window_poll);
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [1]);
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [1, 2]);
    rt.frame(0.);
    assert_eq!(polls.get(), 2);
    assert!(rt.find("second").is_some());
}

#[test]
fn component_window_rejects_replayed_revision_and_bad_ack() {
    assert!(!stage_component_window(ComponentScene::new(rune::el()), 0, |t| t, || 0));
    for valid in [false, true] {
        assert!(stage_component_window(
            ComponentScene::new(rune::el().key("initial")), 2, move |t| if valid { t } else { -1 },
            || {
                update_window_revision(ComponentScene::new(rune::el().key("stale")), 2, |_| panic!("replayed"));
                2
            }
        ));
        let mut rt = Runtime::new(window_init(), view_app, (320., 240.), Env::new(true, 1.));
        rt.poll = Some(window_poll);
        rt.frame(0.);
        assert_eq!(rt.state.component_revision.get(), if valid { 2 } else { -1 });
        rt.frame(0.);
        assert_eq!(rt.state.component_revision.get(), -1);
        assert!(rt.find("stale").is_none());
    }
}
