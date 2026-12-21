impl pick(at: int) -> int {
    print("picked: " + lines[at]);
    return 1;
}

impl Message(at: int) -> View {
    return <Button id="row" text={lines[at]} on_press={lambda -> int { return pick(at); }} />;
}

impl Likes(id: str) -> View {
    me = use("Likes", id);
    count = me.state("count", 0);
    return <Button
        id={id}
        text={id + ": " + str(count.read())}
        on_press={lambda -> int {
            write_cell(count, count.read() + 1);
            return 1;
        }}
    />;
}

impl App -> View {
    me = use("App");
    draft = me.text_box("draft");
    sent = me.state("sent", 0);
    length = me.state("length", 0);
    shown = sent.read();
    me.on_change(
        "log",
        [str(shown)],
        lambda -> Callable[[], None] {
            print("effect: sent " + str(shown));
            return lambda {};
        },
    );

    typing = draft.clone();
    adding = draft.clone();

    typed = lambda -> int {
        text = text_of(typing);
        if len(text) == 1 and text != text.upper() {
            box_set(typing, text.upper());
        }
        write_cell(length, len(text));
        return 1;
    };
    add = lambda -> int {
        text = text_of(adding);
        if text != "" {
            lines.append(text);
            box_set(adding, "");
            write_cell(sent, sent.read() + 1);
            write_cell(length, 0);
        }
        return 1;
    };

    return <Column
        padding={16.0}
        gap={8.0}
        children={[<TextBox box={draft} label="Name" on_change={typed} />, <Button text={"Add (" + str(shown) + " sent, " + str(length.read()) + " typed)"} id="add" on_press={add} />, <Likes id="cats" />, <LazyList count={len(lines)} row_height={40.0} row_id={lambda (at: int) -> int { return at; }} row={lambda (at: int) -> View { return <Message at={at} />; }} />]}
    />;
}
