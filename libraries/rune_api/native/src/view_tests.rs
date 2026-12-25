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
    let plain = App { scene: Some(ComponentScene::new(tree())), ..App::default() };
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
fn editor_retained_by_cloned_element_then_swept() {
    let id = text_box("abc");
    let mut app = App::default();
    adopt(&mut app);
    let input = BoxSpec::plain(&id, "field", "Name", FieldKind::Line).render(&app.store, &app.kit);
    let clone = input.clone();
    drop(input);
    drop(id);
    app.store.drafts.sweep();
    assert_eq!(app.store.drafts.len(), 1);
    drop(clone);
    app.store.drafts.sweep();
    assert_eq!(app.store.drafts.len(), 0);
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

#[test]
fn the_window_paints_with_its_theme() {
    let painted = |dark| {
        let id = text_box("typed");
        let scene = scene_text_box(ComponentScene::new(rune::col().w_full().h_full()), &id, "in", "Name", "", false, false, false, || 1, || 1)
            .child(rune::text("unstyled"));
        let mut app = App { scene: Some(scene), kit: Kit::neutral(dark), ..App::default() };
        adopt(&mut app);
        let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
        rt.frame(0.);
        rt.instances.iter().map(|i| i.fill).collect::<Vec<_>>()
    };
    assert_ne!(painted(true), painted(false));
}

#[test]
fn the_window_draws_the_menu_bar_where_the_system_shows_none() {
    shell_menu_item("File", "file.open", "Open", "");
    let page_at = |native: bool| {
        let page = rune::col().w_full().h_full().child(rune::el().key("page").size(10.0, 10.0));
        let app = App { scene: Some(ComponentScene::new(page)), ..App::default() };
        let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
        rt.set_has_native_menubar(native);
        rt.frame(0.);
        rt.find("page").unwrap().1
    };
    assert_eq!(page_at(true), 5.0);
    assert!(page_at(false) > 5.0);
    shell_menu_clear();
}

#[test]
fn a_hover_after_a_revision_showed_finds_the_view_unchanged() {
    let calls = Rc::new(RefCell::new(Vec::new()));
    let hot = rune::el().key("hot").size(100.0, 40.0).on_hover_change::<App>(|_, _, tx| tx.live_only());
    let mut rt = Runtime::new(pending(1, &calls, hot), view_app, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    assert_eq!(*calls.borrow(), [1]);
    rt.pointer_move(10., 10.);
    rt.frame(1.);
    assert!(rt.live_only_warnings().is_empty(), "{:?}", rt.live_only_warnings());
}
