glob TEXT_TAGS: list[str] = ["p", "span", "h1", "h2"];

impl plain(tree: Node) -> str {
    if tree.tag == "#text" {
        return tree.text;
    }
    return " ".join([plain(kid) for kid in tree.kids]);
}

impl number(tree: Node, name: str, fallback: f32) -> f32 {
    if name not in tree.attrs {
        return fallback;
    }
    try {
        return f32(float(tree.attrs[name]));
    } except ValueError {
        raise ValueError("markup: " + name + " is not a number in <" + tree.tag + ">");
    }
}

impl press(
    ui: NativeRoot, token: int, act: Callable[[], int], errors: list[str]
) -> Callable[[], int] {
    return lambda -> int {
        try {
            return dispatch(ui, token, act);
        } except Exception as error {
            errors.append(str(error));
            return -10;
        }
    };
}

impl build(
    ui: NativeRoot, token: int, tree: Node, table: dict[str, Callable[[], int]], errors: list[str]
) -> El {
    if tree.tag == "#text" or tree.tag in TEXT_TAGS {
        return text(plain(tree));
    }
    if tree.tag == "div" {
        column = col().w_full().h_full().items_center().justify_center().gap(
            number(tree, "gap", 8.0)
        );
        for kid in tree.kids {
            column = column.child(build(ui, token, kid, table, errors));
        }
        return column;
    }
    if tree.tag == "button" {
        box = el().size(number(tree, "width", 136.0), number(tree, "height", 40.0)).center().radius(
            8.0
        );
        box = box.fill(tok_accent(0, True)).key(tree.attrs.get("data-key", "")).label(
            plain(tree)
        ).focusable(True);
        for kid in tree.kids {
            box = box.child(build(ui, token, kid, table, errors));
        }
        if "data-on" not in tree.attrs {
            return box;
        }
        name = tree.attrs["data-on"];
        if name not in table {
            raise ValueError("markup: no handler named " + name);
        }
        return on_press(box, press(ui, token, table[name], errors));
    }
    raise ValueError("markup: <" + tree.tag + "> is not supported");
}

impl render_markup(
    ui: NativeRoot, token: int, src: str, table: dict[str, Callable[[], int]], errors: list[str]
) -> El {
    return build(ui, token, parse_markup(src), table, errors);
}
