//! The generated handler adapters, driven by real clicks.

use super::*;
use rune_kit::{Checkbox, Kit, RadioItem, SegmentedControl, Slider, Switch};
use std::cell::Cell;
use std::rc::Rc;

/// Lays `tree` out, presses the element keyed `key` twice, and returns what its handler answered
/// each time.
fn press(tree: El, key: &str) -> (i64, i64) {
    let app = App { scene: Some(ComponentScene::new(tree)), ..App::default() };
    let mut rt = Runtime::new(app, view_app, (320.0, 240.0), Env::new(true, 1.0));
    rt.frame(0.0);
    let (x, y) = rt.find(key).expect("the keyed element is laid out");
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(1.0 / 60.0);
    let first = rt.state.received;
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(2.0 / 60.0);
    (first, rt.state.received)
}

/// Presses the element twice and returns how often the handler `make` attaches to it ran.
fn runs(key: &str, make: impl FnOnce(Rc<Cell<i64>>) -> El) -> i64 {
    let count = Rc::new(Cell::new(0));
    press(make(count.clone()).key(key), key);
    count.get()
}

#[test]
fn a_generated_adapter_runs_the_handler_with_its_arguments() {
    let kit = Kit::neutral(false);
    let slider = slider_on_change_tx(Slider::new("vol", 0.2), |value, done| {
        if value.is_finite() && done { 5 } else { 4 }
    });
    assert_eq!(press(slider.build(&kit), "vol").0, 5);
}

#[test]
fn a_generated_adapter_without_arguments_runs_on_every_press() {
    let kit = Kit::neutral(true);
    let count = Rc::new(Cell::new(0));
    let seen = count.clone();
    let switch = switch_on_toggle_tx(Switch::new(false), move || {
        seen.set(seen.get() + 1);
        seen.get()
    });
    assert_eq!(press(switch.build(&kit).key("sw"), "sw"), (1, 2));
    assert_eq!(count.get(), 2);
}

#[test]
fn a_checkbox_adapter_runs_on_every_toggle() {
    let kit = Kit::neutral(false);
    let plain = runs("cb", |c| {
        checkbox_on_toggle(Checkbox::new(false), move || {
            c.set(c.get() + 1);
            c.get()
        })
        .build(&kit)
    });
    let with_tx = runs("cb", |c| {
        checkbox_on_toggle_tx(Checkbox::new(false), move || {
            c.set(c.get() + 1);
            c.get()
        })
        .build(&kit)
    });
    assert_eq!((plain, with_tx), (2, 2));
}

#[test]
fn a_radio_adapter_runs_the_handler() {
    let kit = Kit::neutral(true);
    let n = runs("radio", |c| {
        radio_item_on_select(RadioItem::new("A", false), move || {
            c.set(c.get() + 1);
            c.get()
        })
        .build(&kit)
    });
    assert!(n >= 1);
}

#[test]
fn a_segmented_adapter_passes_the_picked_index() {
    let kit = Kit::neutral(false);
    let seen = Rc::new(Cell::new(-1));
    let out = seen.clone();
    let control = segmented_control_on_pick(SegmentedControl::new(&["a", "b", "c"], Some(0)), move |i| {
        out.set(i as i64);
        1
    });
    press(control.build(&kit).key("seg"), "seg");
    assert_eq!(seen.get(), 1);
}
