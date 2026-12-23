impl Item(name: str) -> View {
    me = use("Item", name);
    done = me.state("done", 0);
    caption = name + ":" + str(done.read());
    if testing {
        me.effect_on(
            "audit",
            [caption],
            lambda -> Callable[[], None] {
                history.append("+" + caption);
                return lambda { history.append("-" + caption); };
            },
        );
    }
    return <Button
        text={caption}
        id={"item:" + name}
        style={wide}
        on_press={lambda { write_cell(done, 1 - done.read()); }}
    />;
}

impl Todo -> View {
    me = use("Todo");
    order = me.list_state("order", "", ["a", "b"]);
    spawned = me.state("spawned", 2);

    items: list[View] = [
        <Button
            text="Add"
            style={wide}
            on_press={lambda {
                order.append(chr(97 + spawned.read()));
                write_cell(spawned, spawned.read() + 1);
            }}
        />,
        <Button
            text="Reverse"
            style={wide}
            on_press={lambda { assign_list(order, read_list(order)[::-1]); }}
        />,
        <Button
            text="Drop first"
            style={wide}
            on_press={lambda { assign_list(order, read_list(order)[1:]); }}
        />,
    ];
    for name in read_list(order) {
        items.append(<Item name={name} />);
    }

    return <Column style={page}>{items}</Column>;
}
