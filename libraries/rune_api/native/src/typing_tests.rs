use super::*;
use std::rc::Rc;

// Raw Rune: is on_change immediate, and can it rewrite the text safely?
struct Form { edit: rune::TextEdit, seen: Vec<String>, caret: bool }

fn form_view(s: &Form, _: &mut Cx<Form>) -> El {
    let kit = rune_kit::Kit::neutral(true);
    rune::col().w_full().h_full().child(
        rune_kit::TextInput::new(&s.edit)
            .label("name")
            .on_edit::<Form>(|s| &mut s.edit)
            .on_change::<Form>(|s, _| {
                s.seen.push(s.edit.text.clone());
                if s.edit.text == "h" {
                    s.edit.replace_text("H");
                    if s.caret { s.edit.set_caret(1); }
                }
            })
            .build(&kit)
            .key("in"),
    )
}

fn typed(caret: bool) -> (Vec<String>, String) {
    let form = Form { edit: rune::TextEdit::new(""), seen: Vec::new(), caret };
    let mut rt = Runtime::new(form, form_view, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    let (x, y) = rt.find("in").expect("input laid out");
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(0.);
    // No frame between the two keys: the worst case for a slow reply.
    rt.ime(rune::Ime::Commit("h".into()));
    rt.ime(rune::Ime::Commit("i".into()));
    rt.frame(1. / 60.);
    (rt.state.seen.clone(), rt.state.edit.text.clone())
}

#[test]
fn handler_runs_before_the_next_key_and_may_rewrite_the_text() {
    let (seen, text) = typed(true);
    println!("seen={seen:?} text={text:?}");
    assert_eq!(seen, ["h", "Hi"]);
    assert_eq!(text, "Hi");
}

#[test]
fn rewriting_keeps_the_cursor_without_extra_code() {
    let (seen, text) = typed(false);
    println!("seen={seen:?} text={text:?}");
    assert_eq!(text, "Hi");
}

#[test]
fn generated_edit_lenses_share_the_draft_with_jac_handlers() {
    for optional in [false, true] {
        let id = text_box("");
        let scene = ComponentScene::new(rune::col().w_full().h_full()).built(move |paint| {
            let edit = paint.app.store.drafts.get(&id.0).unwrap();
            let input = rune_kit::TextInput::new(edit).label("Name").width(None);
            let input = if optional {
                text_input_on_edit_opt(input, Some(id.clone()))
            } else {
                text_input_on_edit(input, id.clone())
            };
            let draft = id.clone();
            text_input_on_change(input, move || i64::from(box_text(&draft) == "hi"))
                .build(&paint.app.kit).key("name-field")
        });
        let mut app = App { scene: Some(scene), ..App::default() };
        adopt(&mut app);
        let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
        rt.frame(0.);
        let (x, y) = rt.find("name-field").unwrap();
        rt.pointer_down(x, y);
        rt.pointer_up(x, y);
        rt.frame(1. / 60.);
        rt.ime(rune::Ime::Commit("hi".into()));
        rt.frame(2. / 60.);
        assert_eq!(rt.state.received, 1);
    }
}

// The window path: a handler reads and changes the box while Rune is dispatching.
#[test]
fn window_handler_can_use_the_box() {
    let id = text_box("hello");
    let got = Rc::new(RefCell::new(None));
    let (i, g) = (id.clone(), got.clone());
    let button = on_press(rune::el().key("b").size(100., 40.), move || {
        *g.borrow_mut() = Some((box_text(&i), box_set(&i, "new")));
        1
    });
    let mut app = App { scene: Some(ComponentScene::new(rune::col()).child(button)), ..App::default() };
    adopt(&mut app);
    let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    let (x, y) = rt.find("b").expect("button laid out");
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(1. / 60.);
    println!("inside handler: {:?}", got.borrow());
    assert_eq!(*got.borrow(), Some(("hello".to_string(), true)));
    assert_eq!(rt.state.store.drafts.get(&id.0).unwrap().text, "new");
}

#[test]
fn long_list_builds_only_visible_rows() {
    let built = Rc::new(RefCell::new(std::collections::HashSet::new()));
    let seen = built.clone();
    let scene = scene_list(
        ComponentScene::new(rune::col().w_full().h_full()),
        "list",
        10_000,
        20.0,
        true,
        |i| i,
        move |i| {
            seen.borrow_mut().insert(i);
            rune::el().h(20.)
        },
    );
    let mut app = App { scene: Some(scene), ..App::default() };
    adopt(&mut app);
    let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
    for n in 0..10 {
        rt.frame(n as f64 / 60.);
    }
    let rows = built.borrow();
    println!("rows built: {} of 10000, lowest {:?}, highest {:?}", rows.len(), rows.iter().min(), rows.iter().max());
    assert!(rows.len() < 200);
    assert!(rows.contains(&9999), "starts at the newest row");
}

// Enter runs the submit handler; Shift+Enter does not.
#[test]
fn enter_submits_a_text_box() {
    let id = text_box("hi");
    let sent = Rc::new(RefCell::new(Vec::new()));
    let (box_id, log) = (id.clone(), sent.clone());
    let scene = scene_text_box(
        ComponentScene::new(rune::col()),
        &id,
        "in",
        "Message",
        "",
        false,
        false,
        false,
        || 1,
        move || {
            log.borrow_mut().push(box_text(&box_id));
            1
        },
    );
    let mut app = App { scene: Some(scene), ..App::default() };
    adopt(&mut app);
    let mut rt = Runtime::new(app, view_app, (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    let (x, y) = rt.find("in").expect("input laid out");
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(1. / 60.);
    rt.key(rune::KeyEvent { key: rune::Key::Enter, mods: rune::Mods { shift: true, ..Default::default() } });
    rt.frame(2. / 60.);
    assert!(sent.borrow().is_empty(), "Shift+Enter must not submit");
    rt.key(rune::KeyEvent { key: rune::Key::Enter, mods: rune::Mods::default() });
    rt.frame(3. / 60.);
    assert_eq!(*sent.borrow(), ["hi"]);
}

#[test]
fn dropped_boxes_are_freed() {
    let kept = text_box("kept");
    for _ in 0..100 {
        drop(text_box("gone"));
    }
    let last = text_box("last");
    let mut app = App::default();
    adopt(&mut app);
    assert_eq!(app.store.drafts.len(), 2);
    assert!(app.store.drafts.get(&kept.0).is_some() && app.store.drafts.get(&last.0).is_some());
}
