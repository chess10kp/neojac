// Appended in the temporary benchmark crate. Each invocation uses a fresh root.
pub fn rust_counter_sample(turns: i64, rows: i64) -> String {
    use std::{cell::Cell, rc::Rc, time::Instant};

    assert!((1..=5000).contains(&turns) && (0..=1000).contains(&rows));
    let started = Instant::now();
    let host = ComponentHost::new(320., 240.);
    let count = Rc::new(Cell::new(0_i64));
    let mut samples = Vec::new();
    for token in 1..=turns + 1 {
        let start = Instant::now();
        let value = count.get();
        let shown = count.clone();
        let button = el()
            .size(100., 40.)
            .key("add")
            .child(text(value.to_string()));
        let mut panel = col().w_full().child(on_press(button, move || {
            shown.set(shown.get() + 1);
            shown.get()
        }));
        for i in 0..rows {
            let key = if value % 2 == 0 { i } else { rows - i - 1 };
            panel = panel.child(text(key.to_string()).key(format!("row-{key}")));
        }
        let built = Instant::now();
        assert!(host.install(panel, token, |revision| revision));
        let committed = Instant::now();
        if token <= turns {
            assert_eq!(host.click("add"), token);
        }
        let clicked = Instant::now();
        samples.push((
            (built - start).as_nanos(),
            (committed - built).as_nanos(),
            (clicked - committed).as_nanos(),
            (committed - started).as_nanos(),
        ));
    }
    assert!(host.close() && count.get() == turns);
    samples
        .iter()
        .map(|(a, b, c, d)| format!("{a} {b} {c} {d}"))
        .collect::<Vec<_>>()
        .join("\n")
}
