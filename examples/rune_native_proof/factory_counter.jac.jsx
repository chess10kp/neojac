"""JSX describes a typed counter before Rune renders it.

Use verify_factory_counter.py to lower, build, and click Increment on X11.
"""

import from desktop {
    El,
    col,
    el,
    on_press,
    run_staged_window,
    stage_window,
    text,
    update_window,
    window_repaint_marker,
}

obj LabelDesc {
    has caption: str;
    has changed: bool;
}

obj ButtonDesc {
    has key: str;
    has caption: str;
    has handler: Callable[[], int];
}

obj CounterDesc {
    has value: LabelDesc;
    has increment: ButtonDesc;
}

def label_desc(caption: str, changed: bool) -> LabelDesc {
    return LabelDesc(caption=caption, changed=changed);
}

def button_desc(key: str, caption: str, handler: Callable[[], int]) -> ButtonDesc {
    return ButtonDesc(key=key, caption=caption, handler=handler);
}

def counter_desc(value: LabelDesc, increment: ButtonDesc) -> CounterDesc {
    return CounterDesc(value=value, increment=increment);
}

def describe_counter(value: int, handler: Callable[[], int]) -> CounterDesc {
    return jsx! <Counter>
        <Label caption={"Count: " + str(value)} changed={value > 0} />
        <Button key={"increment"} caption={"Increment"} handler={handler} />
    </Counter>;
}

def render_counter(desc: CounterDesc) -> El {
    value = el().size(220.0, 40.0).center().child(text(desc.value.caption));
    value = window_repaint_marker(value, desc.value.changed);
    button = el().key(desc.increment.key).label(desc.increment.caption);
    button = button.size(220.0, 40.0).center().child(text(desc.increment.caption));
    controls = col().gap(8.0).child(value).child(on_press(button, desc.increment.handler));
    return el().w_full().h_full().center().child(controls);
}

glob count: int = 0;

def increment -> int {
    count += 1;
    desc = describe_counter(count, increment);
    update_window(render_counter(desc));
    print("factory_counter_click=" + str(count));
    return count;
}

with entry {
    desc = describe_counter(count, increment);
    stage_window(render_counter(desc), 12.0);
    print("factory_counter_open " + desc.value.caption);
    wait flow run_staged_window();
    if count != 1 {
        raise RuntimeError("expected one Increment click, got " + str(count));
    }
    print("factory_counter_passed count=" + str(count));
}
