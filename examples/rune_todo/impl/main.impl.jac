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
    order = me.state("order", "a,b");
    spawned = me.state("spawned", 2);

    items: list[View] = [
        <Button
            text="Add"
            style={wide}
            on_press={lambda {
                write_cell(order, order.read() + "," + chr(97 + spawned.read()));
                write_cell(spawned, spawned.read() + 1);
            }}
        />,
        <Button
            text="Reverse"
            style={wide}
            on_press={lambda { write_cell(order, ",".join(reversed(order.read().split(",")))); }}
        />,
        <Button
            text="Drop first"
            style={wide}
            on_press={lambda { write_cell(order, ",".join(order.read().split(",")[1:])); }}
        />,
    ];
    for name in order.read().split(",") {
        if name != "" {
            items.append(<Item name={name} />);
        }
    }
    return <Column style={page} children={items} />;
}
