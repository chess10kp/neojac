impl counter(ui: NativeRoot, token: int) -> El {
    frame = component(ui, "Counter", "main");
    count = state_cell(ui, frame, "count", 0);
    caption = str(count.read());
    if testing {
        effect(
            ui,
            frame,
            "audit",
            [caption],
            lambda -> Callable[[], None] {
                history.append("+" + caption);
                return lambda { history.append("-" + caption); };
            },
        );
    }
    increment = lambda -> int {
        write_cell(count, count.read() + 1);
        return count.read();
    };
    target = Element().size(136.0, 56.0).center().radius(12.0).fill(tok_accent(0, True));
    target = target.key(subtree_key(ui, frame, "add")).label("Increment count").focusable(True);
    button = Pressable(
        target.child(Text(caption)),
        lambda -> int {
            try {
                return dispatch(ui, token, increment);
            } except Exception as error {
                errors.append(str(error));
                return -10;
            }
        },
    );
    return Col().w_full().h_full().items_center().justify_center().child(button);
}

impl advance(handle: AsyncCell[int]) {
    try {
        for value in [1, 2] {
            await asyncio.sleep(0.1);
            if not handle.publish(value) {
                raise RuntimeError("timer update rejected");
            }
        }
        await asyncio.sleep(60.0);
    } except asyncio.CancelledError as cancelled {
        stopped = True;
        raise cancelled;
    }
}

impl timer_view(ui: NativeRoot, token: int, host: UiLoop) -> El {
    frame = component(ui, "Timer", "main");
    count = state_cell(ui, frame, "count", 0);
    value = count.read();
    async_effect(ui, frame, "timer", [], host, count, advance);
    effect(
        ui,
        frame,
        "installed",
        [str(value)],
        lambda -> Callable[[], None] {
            values.append(value);
            return lambda {};
        },
    );
    return Col().w_full().h_full().items_center().justify_center().child(Text(str(value)));
}
