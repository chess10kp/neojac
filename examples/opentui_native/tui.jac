"""Native NeoJac JSX on OpenTUI's scene ABI: retained keyed tree, per-component updates."""
import os;
import select;
import termios;
import time;
import tty;
import from jaclang.comptime { sizeof }
import from ot {
    ot_context,
    ot_context_options,
    ot_context_create,
    ot_context_destroy,
    OT_CONTEXT_ABI_VERSION,
    ot_handle,
    ot_session_options,
    ot_session_create,
    ot_session_renderer_options,
    ot_session_attach_renderer,
    ot_session_resize_renderer,
    ot_scene_create_node,
    ot_scene_move_node,
    ot_scene_destroy_node,
    ot_scene_paint_options,
    ot_scene_set_paint,
    ot_scene_set_style,
    ot_scene_text_options,
    ot_scene_set_text_options,
    ot_scene_set_text,
    ot_scene_frame_request,
    ot_scene_paint,
    ot_scene_frame_commit,
    ot_session_drain_stdout,
    ot_session_close,
    ot_session_cancel,
    OT_SCENE_ROOT,
    OT_SCENE_BOX,
    OT_SCENE_TEXT,
    OT_RENDER_PENDING,
    OT_RENDER_PRESENTED,
}

# Layout enums from opentui.h.
glob STYLE_ENUM = 0,
     STYLE_FLOAT = 1,
     STYLE_VALUE = 2,
     ENUM_FLEX_DIRECTION = 1,
     FLOAT_FLEX_GROW = 1,
     VALUE_WIDTH = 0,
     VALUE_HEIGHT = 1,
     VALUE_PADDING = 8,
     VALUE_GAP = 10,
     UNIT_UNDEFINED = 0,
     UNIT_POINT = 1,
     UNIT_AUTO = 3,
     EDGE_NONE = 0,
     EDGE_ALL = 8,
     GUTTER_ALL = 2,
     DIRECTION_COLUMN = 0,
     DIRECTION_ROW = 2;

# ---------------------------------------------------------------- state

"""Something a component can read. Remembers the live components that did."""
obj Source {
    has subs: list[Node] = [];
}

obj:pub Signal[T] {
    has _value: T,
        _source: Source = Source();

    has value: T {
        getter {
            track(self._source);
            return self._value;
        }
        setter(v: T) {
            if self._value != v {
                self._value = v;
                notify(self._source);
            }
        }
    }

    """Call after changing a list or dict in place."""
    def touch -> None {
        notify(self._source);
    }
}

obj Style {
    has direction: int = 0,
        border: bool = False,
        padding: int = 0,
        gap: int = 0,
        width: int = 0,
        height: int = 0,
        grow: int = 0,
        color: str = "";

    def key -> str {
        return f"{self.direction},{self.border},{self.padding},{self.gap},{self.width},{self.height},{self.grow},{self.color}";
    }
}

"""What one render asked for."""
obj VNode {
    has kind: str,
        key: str = "",
        text: str = "",
        style: Style = Style(),
        kids: list[VNode] = [],
        reads: list[Source] = [],
        view: Callable[[], Markup] | None = None,
        model: Signal[str] | None = None,
        on_submit: Callable[[str], None] | None = None,
        on_press: Callable[[], None] | None = None,
        on_mount: Callable[[], None] | None = None,
        on_cleanup: Callable[[], None] | None = None;
}

"""What is on screen. Lives across renders and owns a native el."""
obj Node {
    has spec: VNode,
        handle: ot_handle,
        depth: int = 0,
        kids: list[Node] = [],
        sources: list[Source] = [],
        dirty: bool = False,
        alive: bool = True,
        shown: str = "",
        cursor: int = 0;
}

obj Stats {
    has created: int = 0,
        destroyed: int = 0,
        renders: int = 0,
        frames: int = 0;
}

obj Runtime {
    has epoch: int = 0,
        pending: list[VNode] = [],
        reading: list[list[Source]] = [],
        queue: list[Node] = [],
        mounted: list[Callable[[], None]] = [],
        focus: Node | None = None,
        changed: bool = False,
        running: bool = False,
        quitting: bool = False,
        num: int = 1,
        stats: Stats = Stats();
}

glob ui = Runtime(),
     ctx = ptr[ot_context](),
     session = ot_handle();

def track(source: Source) -> None {
    if not ui.reading {
        return;
    }
    frame = ui.reading[-1];
    for seen in frame {
        if seen is source {
            return;
        }
    }
    frame.append(source);
}

def notify(source: Source) -> None {
    if ui.reading {
        raise RuntimeError("A view cannot write signals during render");
    }
    for el in source.subs {
        if not el.dirty {
            el.dirty = True;
            ui.queue.append(el);
        }
    }
}

def subscribe(el: Node, sources: list[Source]) -> None {
    for source in el.sources {
        source.subs = [s for s in source.subs if s is not el];
    }
    el.sources = sources;
    for source in sources {
        source.subs.append(el);
    }
}

# ---------------------------------------------------------------- elements

# NeoJac combines nested children into Markup. Each widget contributes only a
# private, render-local index. OpenTUI handles never enter this string.
def remember(item: VNode) -> Markup {
    if not ui.reading {
        raise RuntimeError("Widgets belong inside a view");
    }
    slot = len(ui.pending);
    ui.pending.append(item);
    return unsafe_html(f"<{ui.epoch}:{slot}>");
}

def resolve(children: Markup | None) -> list[VNode] {
    found: list[VNode] = [];
    if children is None {
        return found;
    }
    prefix = f"<{ui.epoch}:";
    pieces = children.text.split(">");
    if pieces[-1].strip() != "" {
        raise ValueError("Wrap plain text in Text");
    }
    for piece in pieces[:-1] {
        token = piece.strip();
        if not token.startswith(prefix) {
            raise ValueError("Invalid or stale child (wrap plain text in Text)");
        }
        found.append(ui.pending[int(token[len(prefix):])]);
    }
    return found;
}

def:pub Text(
    children: Markup | None = None, id: str = "", color: str = "", width: int = 0, grow: int = 0
) -> Markup {
    raw = "" if children is None else children.text;
    if "<" in raw {
        raise ValueError("Text only accepts scalar children");
    }
    # Undo exactly one layer of native JSX child escaping.
    value = raw.replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&");
    style = Style(color=color, width=width, grow=grow);
    return remember(VNode(kind="text", key=id, text=value, style=style));
}

def:pub Box(
    children: Markup | None = None,
    id: str = "",
    direction: str = "column",
    border: bool = True,
    padding: int = 0,
    gap: int = 0,
    width: int = 0,
    height: int = 0,
    grow: int = 0,
    color: str = "",
) -> Markup {
    if direction not in ["row", "column"] {
        raise ValueError("direction is 'row' or 'column'");
    }
    style = Style(
        direction=DIRECTION_ROW if direction == "row" else DIRECTION_COLUMN,
        border=border,
        padding=padding,
        gap=gap,
        width=width,
        height=height,
        grow=grow,
        color=color,
    );
    return remember(VNode(kind="box", key=id, style=style, kids=resolve(children)));
}

def:pub Row(children: Markup | None = None, id: str = "", gap: int = 1, grow: int = 0) -> Markup {
    style = Style(direction=DIRECTION_ROW, gap=gap, grow=grow);
    return remember(VNode(kind="box", key=id, style=style, kids=resolve(children)));
}

"""A text field bound to a Signal[str]. Tab moves between fields and buttons."""
def:pub Input(
    model: Signal[str],
    id: str = "",
    placeholder: str = "",
    width: int = 0,
    on_submit: Callable[[str], None] | None = None,
) -> Markup {
    style = Style(width=width);
    return remember(
        VNode(kind="input", key=id, text=placeholder, style=style, model=model, on_submit=on_submit)
    );
}

def:pub Button(on_press: Callable[[], None], label: str, id: str = "") -> Markup {
    return remember(VNode(kind="button", key=id, text=label, on_press=on_press));
}

"""A component that updates on its own when a signal it read changes."""
def:pub Live(
    view: Callable[[], Markup],
    id: str = "",
    grow: int = 0,
    on_mount: Callable[[], None] | None = None,
    on_cleanup: Callable[[], None] | None = None,
) -> Markup {
    spec = VNode(
        kind="live",
        key=id,
        style=Style(grow=grow),
        view=view,
        on_mount=on_mount,
        on_cleanup=on_cleanup,
    );
    evaluate(spec);
    return remember(spec);
}

def evaluate(spec: VNode) -> None {
    ui.stats.renders += 1;
    frame: list[Source] = [];
    ui.reading.append(frame);
    try {
        spec.kids = resolve(spec.view());
    } finally {
        ui.reading.pop();
    }
    spec.reads = frame;
}

# ---------------------------------------------------------------- native nodes

def check(status: i32) -> None {
    if status != 0 {
        raise RuntimeError(f"OpenTUI returned {status}");
    }
}

def version -> u32 {
    return u32(OT_CONTEXT_ABI_VERSION);
}

def make_handle(kind: u32) -> ot_handle {
    handle = ot_handle();
    check(ot_scene_create_node(ctx, &session, kind, u32(ui.num), &mut handle));
    ui.num += 1;
    return handle;
}

def set_text(el: Node, value: str) -> None {
    if el.shown == value {
        return;
    }
    data = value.encode("utf-8");
    check(ot_scene_set_text(ctx, &el.handle, data, u32(len(data))));
    el.shown = value;
    ui.changed = True;
}

def set_layout(el: Node, group: int, kind: int, side: int, unit: int, value: int) -> None {
    check(
        ot_scene_set_style(
            ctx, &el.handle, u32(group), u32(kind), u32(side), u32(unit), f32(float(value)), u32(0)
        ),
    );
}

def rgb(color: str) -> tuple[int, int, int] {
    named: dict[str, tuple[int, int, int]] = {
        "": (255, 255, 255),
        "white": (255, 255, 255),
        "gray": (128, 128, 128),
        "red": (255, 85, 85),
        "green": (80, 220, 120),
        "yellow": (240, 220, 90),
        "blue": (90, 160, 255),
        "magenta": (220, 120, 220),
        "cyan": (80, 220, 230),
    };
    if color.startswith("#") and len(color) == 7 {
        return (int(color[1:3], 16), int(color[3:5], 16), int(color[5:7], 16));
    }
    if color not in named {
        raise ValueError(f"Unknown color {color}");
    }
    return named[color];
}

def apply_style(el: Node, style: Style) -> None {
    ui.changed = True;
    sized = UNIT_POINT;
    set_layout(
        el, STYLE_VALUE, VALUE_WIDTH, EDGE_NONE, sized if style.width else UNIT_AUTO, style.width
    );
    set_layout(
        el, STYLE_VALUE, VALUE_HEIGHT, EDGE_NONE, sized if style.height else UNIT_AUTO, style.height
    );
    set_layout(el, STYLE_FLOAT, FLOAT_FLEX_GROW, EDGE_NONE, UNIT_UNDEFINED, style.grow);
    (red, green, blue) = rgb(style.color);
    if el.spec.kind in ["text", "input", "button"] {
        options = ot_scene_text_options();
        options.struct_size = u32(sizeof(ot_scene_text_options));
        options.abi_version = version();
        options.foreground[0] = u16(red);
        options.foreground[1] = u16(green);
        options.foreground[2] = u16(blue);
        options.foreground[3] = u16(255);
        options.wrap_mode = u32(2);
        check(ot_scene_set_text_options(ctx, &el.handle, &options));
        return;
    }
    set_layout(el, STYLE_ENUM, ENUM_FLEX_DIRECTION, EDGE_NONE, UNIT_UNDEFINED, style.direction);
    set_layout(el, STYLE_VALUE, VALUE_PADDING, EDGE_ALL, UNIT_POINT, style.padding);
    set_layout(el, STYLE_VALUE, VALUE_GAP, GUTTER_ALL, UNIT_POINT, style.gap);
    paint = ot_scene_paint_options();
    paint.struct_size = u32(sizeof(ot_scene_paint_options));
    paint.abi_version = version();
    paint.opacity = f32(1.0);
    paint.border_sides = u32(15 if style.border else 0);
    paint.border_color[0] = u16(red);
    paint.border_color[1] = u16(green);
    paint.border_color[2] = u16(blue);
    paint.border_color[3] = u16(255);
    check(ot_scene_set_paint(ctx, &el.handle, &paint));
}

def shown_text(el: Node) -> str {
    spec = el.spec;
    focused = ui.focus is el;
    if spec.kind == "text" {
        return spec.text;
    }
    if spec.kind == "button" {
        return f"> [{spec.text}]" if focused else f"  [{spec.text}]";
    }
    value = spec.model._value;
    el.cursor = min(el.cursor, len(value));
    if focused {
        return "> " + value[:el.cursor] + "|" + value[el.cursor:];
    }
    return "  " + (value if value else spec.text);
}

# ---------------------------------------------------------------- reconciliation

def create(spec: VNode, depth: int) -> Node {
    native = OT_SCENE_BOX if spec.kind in ["box", "live"] else OT_SCENE_TEXT;
    el = Node(spec=spec, handle=make_handle(u32(native)), depth=depth);
    ui.stats.created += 1;
    ui.changed = True;
    apply_style(el, spec.style);
    if spec.kind == "input" {
        el.cursor = len(spec.model._value);
    }
    if spec.kind in ["box", "live"] {
        reconcile(el, spec.kids);
    } else {
        set_text(el, shown_text(el));
    }
    # An input watches its own signal, so typing re-runs no component.
    if spec.kind == "input" {
        subscribe(el, [spec.model._source]);
    }
    if spec.kind == "live" {
        subscribe(el, spec.reads);
        if spec.on_mount is not None {
            ui.mounted.append(spec.on_mount);
        }
    }
    return el;
}

def destroy(el: Node) -> None {
    for child in el.kids {
        destroy(child);
    }
    el.kids = [];
    subscribe(el, []);
    if el.spec.kind == "live" {
        if el.spec.on_cleanup is not None {
            el.spec.on_cleanup();
        }
    }
    el.alive = False;
    if ui.focus is el {
        ui.focus = None;
    }
    check(ot_scene_destroy_node(ctx, &el.handle));
    ui.stats.destroyed += 1;
    ui.changed = True;
}

def patch(el: Node, spec: VNode) -> None {
    before = el.spec.style.key();
    el.spec = spec;
    if before != spec.style.key() {
        apply_style(el, spec.style);
    }
    if spec.kind in ["box", "live"] {
        reconcile(el, spec.kids);
    } else {
        set_text(el, shown_text(el));
    }
    if spec.kind == "input" {
        subscribe(el, [spec.model._source]);
    } elif spec.kind == "live" {
        subscribe(el, spec.reads);
    }
    el.dirty = False;
}

# Match by id first, then identical content, then order among the same kind.
def match_old(old: list[Node], specs: list[VNode]) -> list[Node | None] {
    found: list[Node | None] = [None for s in specs];
    used: list[bool] = [False for n in old];
    keys: set[str] = set();
    for spec in specs {
        if spec.key {
            if spec.key in keys {
                raise ValueError(f"Duplicate id {spec.key}");
            }
            keys.add(spec.key);
        }
    }
    for exact in [True, False] {
        for i in range(len(specs)) {
            if found[i] is not None {
                continue;
            }
            spec = specs[i];
            for j in range(len(old)) {
                was = old[j].spec;
                if used[j] or was.kind != spec.kind or was.key != spec.key {
                    continue;
                }
                if exact and not spec.key and was.text != spec.text {
                    continue;
                }
                found[i] = old[j];
                used[j] = True;
                break;
            }
        }
    }
    return found;
}

def reconcile(parent: Node, specs: list[VNode]) -> None {
    found = match_old(parent.kids, specs);
    order: list[Node] = [];
    for old in parent.kids {
        kept = False;
        for el in found {
            if el is old {
                kept = True;
                break;
            }
        }
        if kept {
            order.append(old);
        } else {
            destroy(old);
        }
    }
    fresh: list[Node] = [];
    for i in range(len(specs)) {
        el = found[i];
        if el is None {
            el = create(specs[i], parent.depth + 1);
        } else {
            patch(el, specs[i]);
        }
        fresh.append(el);
        if i >= len(order) or order[i] is not el {
            order = [n for n in order if n is not el];
            order.insert(i, el);
            check(ot_scene_move_node(ctx, &el.handle, &parent.handle, u32(i)));
            ui.changed = True;
        }
    }
    parent.kids = fresh;
}

"""Re-run dirty components, outermost first."""
def flush(top: Node) -> None {
    while ui.queue {
        best = 0;
        for i in range(1, len(ui.queue)) {
            if ui.queue[i].depth < ui.queue[best].depth {
                best = i;
            }
        }
        el = ui.queue.pop(best);
        if not el.alive or not el.dirty {
            continue;
        }
        el.dirty = False;
        if el.spec.kind == "input" {
            set_text(el, shown_text(el));
        } elif el.spec.kind == "live" {
            ui.epoch += 1;
            ui.pending = [];
            spec = el.spec;
            evaluate(spec);
            patch(el, spec);
        }
    }
}

# ---------------------------------------------------------------- focus and input

def focusables(el: Node, into: list[Node]) -> None {
    if el.spec.kind in ["input", "button"] {
        into.append(el);
    }
    for child in el.kids {
        focusables(child, into);
    }
}

def set_focus(el: Node | None) -> None {
    old = ui.focus;
    ui.focus = el;
    if old is not None and old.alive {
        set_text(old, shown_text(old));
    }
    if el is not None {
        set_text(el, shown_text(el));
    }
}

def keep_focus(top: Node, step: int) -> None {
    order: list[Node] = [];
    focusables(top, order);
    if not order {
        ui.focus = None;
        return;
    }
    at = -1;
    for i in range(len(order)) {
        if order[i] is ui.focus {
            at = i;
        }
    }
    if at < 0 {
        set_focus(order[0]);
    } elif step {
        set_focus(order[(at + step + len(order)) % len(order)]);
    }
}

"""True when the focused widget used the key."""
def widget_key(key: str) -> bool {
    el = ui.focus;
    if el is None {
        return False;
    }
    spec = el.spec;
    if spec.kind == "button" {
        if key in ["enter", " "] {
            spec.on_press();
            return True;
        }
        return False;
    }
    value = spec.model._value;
    at = el.cursor;
    if key == "left" {
        el.cursor = max(0, at - 1);
    } elif key == "right" {
        el.cursor = min(len(value), at + 1);
    } elif key == "home" {
        el.cursor = 0;
    } elif key == "end" {
        el.cursor = len(value);
    } elif key == "backspace" {
        if at > 0 {
            el.cursor = at - 1;
            spec.model.value = value[:at - 1] + value[at:];
        }
    } elif key == "delete" {
        spec.model.value = value[:at] + value[at + 1:];
    } elif key == "enter" {
        if spec.on_submit is None {
            return False;
        }
        spec.on_submit(value);
    } elif len(key) == 1 and ord(key) >= 32 {
        el.cursor = at + 1;
        spec.model.value = value[:at] + key + value[at:];
    } else {
        return False;
    }
    if el.alive {
        set_text(el, shown_text(el));
    }
    return True;
}

"""Split terminal bytes into key names. Returns the keys and any partial tail."""
def decode(data: bytes) -> tuple[list[str], bytes] {
    keys: list[str] = [];
    escapes: dict[str, str] = {
        "[A": "up",
        "[B": "down",
        "[C": "right",
        "[D": "left",
        "OA": "up",
        "OB": "down",
        "OC": "right",
        "OD": "left",
        "[H": "home",
        "[F": "end",
        "OH": "home",
        "OF": "end",
        "[1~": "home",
        "[4~": "end",
        "[3~": "delete",
        "[5~": "pageup",
        "[6~": "pagedown",
        "[Z": "shift+tab",
    };
    i = 0;
    size = len(data);
    while i < size {
        byte = data[i];
        if byte == 27 {
            if i + 1 < size and data[i + 1] in [91, 79] {
                end = i + 2;
                while end < size and not (64 <= data[end] <= 126) {
                    end += 1;
                }
                if end >= size {
                    return (keys, data[i:]);
                }
                name = data[i + 1:end + 1].decode("utf-8");
                if name in escapes {
                    keys.append(escapes[name]);
                }
                i = end + 1;
                continue;
            }
            keys.append("esc");
        } elif byte == 13 or byte == 10 {
            keys.append("enter");
        } elif byte == 9 {
            keys.append("tab");
        } elif byte == 127 or byte == 8 {
            keys.append("backspace");
        } elif byte >= 1 and byte <= 26 {
            keys.append("ctrl+" + chr(96 + byte));
        } elif byte < 128 {
            keys.append(chr(byte));
        } else {
            width = 4 if byte >= 240 else (3 if byte >= 224 else 2);
            if i + width > size {
                return (keys, data[i:]);
            }
            keys.append(data[i:i + width].decode("utf-8", "replace"));
            i += width;
            continue;
        }
        i += 1;
    }
    return (keys, b"");
}

# ---------------------------------------------------------------- loop

def paint -> None {
    frame = ot_scene_frame_request();
    frame.struct_size = u32(sizeof(ot_scene_frame_request));
    frame.abi_version = version();
    bg = array[u16, 4]();
    bg[3] = u16(255);
    check(ot_scene_paint(ctx, &session, addressof(bg[0]), u32(0), u32(0), &mut frame));
    outcome = u32(0);
    check(ot_scene_frame_commit(ctx, &session, &frame, u32(0), &mut outcome));
    if outcome != OT_RENDER_PENDING and outcome != OT_RENDER_PRESENTED {
        raise RuntimeError(f"Frame rejected: {outcome}");
    }
    drain();
    ui.stats.frames += 1;
}

def drain -> None {
    written = u32(1);
    while written != 0 {
        check(ot_session_drain_stdout(ctx, &session, u32(65536), &mut written));
    }
}

def update(top: Node) -> None {
    flush(top);
    keep_focus(top, 0);
    while ui.mounted {
        ui.mounted.pop(0)();
        flush(top);
    }
    if ui.changed {
        ui.changed = False;
        paint();
    }
}

def screen_size -> tuple[int, int] {
    try {
        size = os.get_terminal_size(1);
        if size.columns > 0 and size.lines > 0 {
            return (min(size.columns, 500), min(size.lines, 200));
        }
    } except OSError {}
    return (80, 24);
}

def show(
    view: Callable[[], Markup],
    on_key: Callable[[str], None] | None,
    tick: float,
    on_tick: Callable[[], None] | None,
) -> None {
    (cols, rows) = screen_size();
    display = ot_session_renderer_options();
    display.struct_size = u32(sizeof(ot_session_renderer_options));
    display.abi_version = version();
    display.width = u32(cols);
    display.height = u32(rows);
    display.remote = u32(1);
    check(ot_session_attach_renderer(ctx, &session, &display));
    scene = Node(spec=VNode(kind="root"), handle=make_handle(u32(OT_SCENE_ROOT)));
    interactive = os.isatty(0) and os.isatty(1);
    if not interactive and os.isatty(1) {
        raise RuntimeError("Use an interactive terminal or redirect output to a file");
    }
    if interactive {
        saved = termios.tcgetattr(0);
    }
    try {
        if interactive {
            tty.setraw(0);
            os.write(1, b"\x1b[?1049h\x1b[2J");
        }
        ui.epoch += 1;
        ui.pending = [];
        spec = VNode(kind="live", view=view);
        evaluate(spec);
        reconcile(scene, [spec]);
        top = scene.kids[0];
        update(top);
        tail = b"";
        due = time.monotonic() + tick;
        while not ui.quitting {
            pause = 0.2;
            if on_tick is not None {
                pause = min(pause, max(0.0, due - time.monotonic()));
            }
            if select.select([0], [], [], pause)[0] {
                chunk = os.read(0, 1024);
                if chunk == b"" {
                    break;
                }
                (keys, tail) = decode(tail + chunk);
                for key in keys {
                    if key == "ctrl+c" {
                        ui.quitting = True;
                    } elif key in ["tab", "shift+tab"] {
                        keep_focus(top, 1 if key == "tab" else -1);
                    } elif not widget_key(key) and on_key is not None {
                        on_key(key);
                    }
                    if ui.quitting {
                        break;
                    }
                    update(top);
                }
            }
            if on_tick is not None and time.monotonic() >= due {
                due = time.monotonic() + tick;
                on_tick();
                update(top);
            }
            size = screen_size();
            if interactive and size != (cols, rows) {
                (cols, rows) = size;
                check(ot_session_resize_renderer(ctx, &session, u32(cols), u32(rows)));
                drain();
                os.write(1, b"\x1b[2J");
                paint();
            }
        }
        destroy(top);
    } finally {
        ui.queue = [];
        ui.mounted = [];
        ui.focus = None;
        if interactive {
            termios.tcsetattr(0, termios.TCSANOW, saved);
            os.write(1, b"\x1b[0m\x1b[?1049l\x1b[?25h");
        }
    }
}

"""Leave run() after the current key or tick."""
def:pub quit -> None {
    ui.quitting = True;
}

def:pub stats -> Stats {
    return ui.stats;
}

"""Show a view until quit() or Ctrl+C. Keys no widget used go to on_key."""
def:pub run(
    view: Callable[[], Markup],
    on_key: Callable[[str], None] | None = None,
    tick: float = 0.0,
    on_tick: Callable[[], None] | None = None,
) -> None {
    if ui.running {
        raise RuntimeError("Only one active terminal root is supported");
    }
    if on_tick is not None and tick <= 0.0 {
        raise ValueError("on_tick needs tick > 0 seconds");
    }
    ui.running = True;
    ui.quitting = False;
    ui.num = 1;
    ui.stats = Stats();
    options = ot_context_options();
    options.struct_size = u32(sizeof(ot_context_options));
    options.abi_version = version();
    options.object_capacity = u32(16384);
    options.render_cells_max = u32(100000);
    output = ot_session_options();
    output.struct_size = u32(sizeof(ot_session_options));
    output.abi_version = version();
    output.chunk_size = u32(65536);
    output.span_capacity = u32(64);
    output.max_bytes = u64(4194304);
    check(ot_context_create(&options, &mut ctx));
    try {
        check(ot_session_create(ctx, &output, &mut session));
        try {
            show(view, on_key, tick, on_tick);
            check(ot_session_close(ctx, &session));
        } except Exception {
            ot_session_cancel(ctx, &session);
            raise;
        }
    } finally {
        check(ot_context_destroy(ctx));
        ctx = ptr[ot_context]();
        session = ot_handle();
        ui.running = False;
    }
}
