impl events_page -> View {
    with use("events") as me {
        hovered = me.state("hovered", "no");
        focused = me.state("focused", "no");
        key = me.state("key", "none");
        outer = me.state("outer", "none");
        wheel = me.state("wheel", "none");
        drag = me.state("drag", "none");
        moves = me.state("moves", 0);
        dropped = me.state("dropped", "none");
        menu = me.state("menu", "none");
        doubles = me.state("doubles", 0);
        held = me.state("held", "none");
        mounts = me.state("mounts", 0);
        size = me.state("size", "none");
        scrolled = me.state("scrolled", "none");
        late = me.state("late", False);
        pointer = Region(
            Text("hovered: " + hovered.read()),
            "events:hover",
            style=card,
            on_hover=lambda (over: bool) { hovered.write("yes" if over else "no"); },
        );
        keys = Region(
            [
                Region(
                    [Text("key: " + key.read()), Text("focused: " + focused.read())],
                    "events:keys",
                    on_key=lambda (press: KeyPress) -> bool {
                        key.write(("shift " if press.shift else "") + press.key);
                        return press.key == "Enter";
                    },
                    on_focus=lambda (on: bool) {
                        focused.write("yes" if on else "no");
                    },
                ),
                Text("passed on: " + outer.read()),
            ],
            "events:outer",
            style=card,
            on_key=lambda (press: KeyPress) -> bool {
                outer.write(press.key);
                return False;
            },
        );
        wheeled = Region(
            Text("wheel: " + wheel.read()),
            "events:wheel",
            style=card,
            on_wheel=lambda (step: WheelStep) -> bool {
                wheel.write(f"{int(step.dx)} {int(step.dy)}");
                return True;
            },
        );
        dragged = Region(
            [Text("drag: " + drag.read()), Text("moved: " + str(moves.read() > 0))],
            "events:drag",
            style=card,
            on_drag=lambda (step: DragStep) {
                drag.write(f"{step.phase} {int(step.dx)} {int(step.dy)}");
                if step.phase == "move" {
                    moves.write(moves.read() + 1);
                }
            },
        );
        files = Region(
            Text("dropped: " + dropped.read()),
            "events:drop",
            style=card,
            on_focus=lambda (on: bool) {},
            on_drop=lambda (paths: list[str]) { dropped.write(" + ".join(paths)); },
        );
        presses = Region(
            [
                Text("menu: " + menu.read()),
                Text("double presses: " + str(doubles.read())),
                Text("held: " + held.read()),
            ],
            "events:press",
            style=card,
            on_menu=lambda (at: PointerAt) {
                inside = at.x > 0.0 and at.window_x > at.x;
                menu.write("inside" if inside else "outside");
            },
            on_double_press=lambda { doubles.write(doubles.read() + 1); },
            on_long_press=lambda (at: PointerAt) {
                held.write(
                    "inside" if at.y > 0.0 and at.window_y > at.y else "outside"
                );
            },
        );
        placed = Region(
            [Text("mounts: " + str(mounts.read())), Text("size: " + size.read())],
            "events:layout",
            style=card,
            on_mount=lambda {
                print("events: mounted");
                mounts.write(mounts.read() + 1);
            },
            on_layout=lambda (at: Bounds) {
                size.write(f"{int(at.width)}x{int(at.height)}");
            },
        );
        list_box = Column(
            [
                Text("scrolled: " + scrolled.read()),
                Region(
                    [Text(f"line {line}") for line in range(20)],
                    "events:scroll",
                    style=Style(width=284.0, height=56.0),
                    scroll=True,
                    on_scroll=lambda (at: ScrollAt) {
                        scrolled.write(
                            f"{int(at.y)} of {'more' if at.max_y > 0.0 else 'none'}"
                        );
                    },
                ),
            ],
            style=card,
        );
        toggled: list[View] = [
            Button(
                "Show late box",
                on_press=lambda { late.write(True); },
                id="events:toggle",
            ),
        ];
        if late.read() {
            toggled.append(
                Region(
                    Text("late box"),
                    "events:late",
                    on_mount=lambda { print("events: late mounted"); },
                ),
            );
        }
        return Column(
            [
                Row([pointer, keys, wheeled], style=Style(gap=12.0)),
                Row([dragged, files, presses], style=Style(gap=12.0)),
                Row(
                    [placed, list_box, Column(toggled, style=card)],
                    style=Style(gap=12.0),
                ),
            ],
            style=Style(gap=12.0),
        );
    }
}
