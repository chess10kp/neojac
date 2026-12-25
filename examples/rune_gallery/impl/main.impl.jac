impl Tabs(show: Callable[[str], None]) -> View {
    return Row(
        children=[
            Button(name, on_press=lambda { show(name); }, id="tab:" + name)
            for name in names
        ],
        style=bar,
    );
}

impl Gallery -> View {
    with use("gallery") as me {
        shown = me.state("page", "widgets");
        if shown.read() == "events" {
            body = events_page();
        } elif shown.read() == "widgets" {
            body = widgets_page();
        } elif shown.read() == "overlays" {
            body = overlays_page();
        } elif shown.read() == "panels" {
            body = panels_page();
        } elif shown.read() == "inputs" {
            body = inputs_page();
        } elif shown.read() == "shell" {
            body = shell_page();
        } else {
            body = media_page();
        }
        return Column(
            children=[
                Tabs(lambda (name: str) { shown.write(name); }),
                Column(
                    children=[
                        Column(
                            children=[body],
                            style=Style(grow=1.0),
                            id="page:" + shown.read(),
                        ),
                    ],
                    style=Style(grow=1.0),
                    id="page",
                ),
            ],
            style=frame,
        );
    }
}
