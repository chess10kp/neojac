impl item(ui: NativeRoot, top: Frame, name: str, table: dict[str, Callable[[], int]]) -> Markup {
    row = component(ui, "Row", name, top.identity);
    done = state_cell(ui, row, "done", 0);
    caption = name + ":" + str(done.read());
    if testing {
        effect(
            ui,
            row,
            "audit",
            [caption],
            lambda -> Callable[[], None] {
                history.append("+" + caption);
                return lambda { history.append("-" + caption); };
            },
        );
    }
    toggle = lambda -> int {
        write_cell(done, 1 - done.read());
        return done.read();
    };
    table["toggle:" + name] = toggle;
    return <button width="160" data-key={subtree_key(ui, row, "toggle")} data-on={"toggle:" + name}>
        {caption}
    </button>;
}

impl todo(ui: NativeRoot, token: int) -> El {
    top = component(ui, "Todo", "main");
    order = state_cell(ui, top, "order", "a,b");
    spawned = state_cell(ui, top, "spawned", 2);

    add = lambda -> int {
        write_cell(order, order.read() + "," + chr(97 + spawned.read()));
        write_cell(spawned, spawned.read() + 1);
        return spawned.read();
    };
    flip = lambda -> int {
        write_cell(order, ",".join(reversed(order.read().split(","))));
        return 0;
    };
    drop = lambda -> int {
        write_cell(order, ",".join(order.read().split(",")[1:]));
        return 0;
    };

    table: dict[str, Callable[[], int]] = {"add": add, "reverse": flip, "drop": drop};
    names = [n for n in order.read().split(",") if n != ""];
    rows = [item(ui, top, n, table) for n in names];
    view = <div gap="12">
        <button width="160" data-key={subtree_key(ui, top, "add")} data-on="add">Add</button>
        <button
            width="160"
            data-key={subtree_key(ui, top, "reverse")}
            data-on="reverse"
        >Reverse</button>
        <button
            width="160"
            data-key={subtree_key(ui, top, "drop")}
            data-on="drop"
        >Drop first</button>
        {rows}
    </div>;
    return render_markup(ui, token, str(view), table, errors);
}
