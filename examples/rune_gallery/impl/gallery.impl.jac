impl Tabs(names: list[str], show: Callable[[str], None]) -> View {
    return Row(
        children=[
            Button(name, on_press=lambda { show(name); }, id="tab:" + name)
            for name in names
        ],
        style=bar,
    );
}

impl Gallery(pages: dict[str, Callable[[], View]], first: str) -> View {
    with use("gallery") as me {
        shown = me.state("page", first);
        page = pages[shown.read()];
        return Column(
            children=[
                Tabs(list(pages.keys()), lambda (name: str) { shown.write(name); }),
                Column(
                    children=[
                        Column(
                            children=[page()], style=filled, id="page:" + shown.read()
                        ),
                    ],
                    style=filled,
                    id="page",
                ),
            ],
            style=frame,
        );
    }
}
