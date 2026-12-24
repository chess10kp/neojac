impl Item(name: str) -> View {
    with use("Item", name) as me {
        done = me.state("done", 0);
        caption = name + ":" + str(done.read());
        if testing {
            me.effect(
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
            on_press={lambda { done.write(1 - done.read()); }}
        />;
    }
}

impl Todo -> View {
    with use("Todo") as me {
        order = me.list_state("order", "", ["a", "b"]);
        spawned = me.state("spawned", 2);

        items: list[View] = [
            <Button
                text="Add"
                style={wide}
                on_press={lambda {
                    order.append(chr(97 + spawned.read()));
                    spawned.write(spawned.read() + 1);
                }}
            />,
            <Button
                text="Reverse"
                style={wide}
                on_press={lambda { order.write(order.read()[::-1]); }}
            />,
            <Button
                text="Drop first"
                style={wide}
                on_press={lambda { order.write(order.read()[1:]); }}
            />,
        ];
        for name in order.read() {
            items.append(<Item name={name} />);
        }

        return <Column style={page}>{items}</Column>;
    }
}
