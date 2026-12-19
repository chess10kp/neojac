use super::*;
use rune::runtime::ViewOutcome::{Applied, Committed, Discarded};
use std::rc::Rc;

#[test]
fn view_retries_and_mount_feedback() {
    type Trace = Rc<RefCell<Vec<(rune::runtime::ViewPassId, rune::runtime::ViewOutcome)>>>;
    fn render(trace: &Trace, cx: &mut Cx<Trace>) -> El {
        let id = cx.view_pass_id();
        let log = trace.clone();
        assert!(cx.on_view_outcome(move |pass, outcome| {
            assert_eq!(id, pass);
            log.borrow_mut().push((pass, outcome));
        }));
        cx.zoom(1.25);
        rune::el().key("root").on_mount::<Trace>(|trace, _| {
            assert!(
                trace.borrow().is_empty(),
                "observer ran before mount feedback"
            );
        })
    }
    let trace = Trace::default();
    let mut rt = Runtime::new(trace.clone(), render, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    let events = trace.take();
    println!("frame outcomes: {events:?}");
    assert!(events.iter().any(|e| e.1 == Discarded));
    assert!(events.iter().any(|e| e.1 == Applied));
    assert_eq!(events.last().unwrap().1, Committed);
    assert_eq!(events.iter().filter(|e| e.1 == Committed).count(), 1);
    assert_eq!(
        events
            .iter()
            .map(|e| e.0)
            .collect::<std::collections::HashSet<_>>()
            .len(),
        events.len()
    );
}

#[test]
fn view_acknowledges_only_selected_candidate_once() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let mut app = App::default();
    for token in [1, 2] {
        let log = calls.clone();
        WindowTree {
            tree: rune::el(),
            installed: Some((
                token,
                Box::new(move |t| {
                    log.borrow_mut().push(t);
                    t
                }),
            )),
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
fn view_hidden_poll_commits_without_input_or_presentation() {
    #[derive(Default)]
    struct Hidden {
        polls: usize,
        events: Rc<RefCell<Vec<rune::runtime::ViewOutcome>>>,
    }
    fn render(s: &Hidden, cx: &mut Cx<Hidden>) -> El {
        let log = s.events.clone();
        assert!(cx.on_view_outcome(move |_, outcome| log.borrow_mut().push(outcome)));
        rune::el()
    }
    let mut rt = Runtime::new(Hidden::default(), render, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    rt.state.events.borrow_mut().clear();
    rt.poll = Some(|state, _, tx| {
        state.polls += 1;
        if state.polls == 2 {
            tx.commit_while_hidden();
        }
        true
    });
    rt.hidden_wake();
    assert!(rt.state.events.borrow().is_empty());
    rt.hidden_wake();
    assert_eq!(rt.state.polls, 2);
    assert_eq!(*rt.state.events.borrow(), [Committed]);
}

#[test]
fn view_initial_hidden_installation() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let log = calls.clone();
    let mut app = App {
        quit_after: 60.,
        ..App::default()
    };
    WindowTree {
        tree: rune::el(),
        installed: Some((
            7,
            Box::new(move |t| {
                log.borrow_mut().push(t);
                t
            }),
        )),
    }
    .install(&mut app);
    let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
    rt.poll = Some(window_poll);
    rt.hidden_wake();
    assert_eq!(*calls.borrow(), [7]);
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [7]);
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
fn component_poll_drives_updates_and_hidden_commit() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let initial = calls.clone();
    let next = calls.clone();
    let polls = Rc::new(std::cell::Cell::new(0));
    let count = polls.clone();
    stage_component_window(rune::el(), 1, move |t| {
        initial.borrow_mut().push(t);
        t
    }, move || {
        count.set(count.get() + 1);
        if count.get() != 1 { return 0; }
        let log = next.clone();
        update_window_revision(rune::el().key("second"), 2, move |t| {
            log.borrow_mut().push(t);
            t
        });
        2
    });
    let mut rt = Runtime::new(window_init(), view_app, (320., 240.), Env::new(true, 1.));
    rt.poll = Some(window_poll);
    rt.hidden_wake();
    assert_eq!(*calls.borrow(), [1]);
    rt.hidden_wake();
    assert_eq!(*calls.borrow(), [1, 2]);
    rt.hidden_wake();
    assert_eq!(polls.get(), 2);
    assert!(rt.find("second").is_some());
}

#[test]
fn component_window_rejects_replayed_revision_and_bad_ack() {
    assert!(!stage_component_window(rune::el(), 0, |t| t, || 0));
    for valid in [false, true] {
        assert!(stage_component_window(
            rune::el().key("initial"), 2, move |t| if valid { t } else { -1 },
            || {
                update_window_revision(rune::el().key("stale"), 2, |_| panic!("replayed"));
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
