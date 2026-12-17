"""Native NeoJac JSX using OpenTUI's scene ABI. One scene per program."""
import os;
import termios;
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
    ot_scene_create_node,
    ot_scene_move_node,
    ot_scene_set_style,
    OT_STYLE_ENUM,
    OT_STYLE_ENUM_DISPLAY,
    OT_EDGE_NONE,
    OT_UNIT_UNDEFINED,
    OT_DISPLAY_NONE,
    OT_DISPLAY_FLEX,
    ot_scene_paint_options,
    ot_scene_set_paint,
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

glob ctx = ptr[ot_context](),
     session = ot_handle(),
     version = u32(OT_CONTEXT_ABI_VERSION);

def check(status: i32) -> None {
    if status != 0 {
        raise RuntimeError(f"OpenTUI returned {status}");
    }
}

def make_node(kind: int, num: int) -> ot_handle {
    handle = ot_handle();
    check(ot_scene_create_node(ctx, &session, u32(kind), u32(num), &mut handle));
    return handle;
}

def set_text(label: ot_handle, value: str) -> None {
    data = value.encode("utf-8");
    check(ot_scene_set_text(ctx, &label, data, u32(len(data))));
}

# Edges go both ways. An effect can drop old dependencies without scanning signals.
obj Source {
    has listeners: set[int] = set();
}

obj Binding {
    has read: Callable[[], str],
        owner: int = -1,
        gate: bool = False,
        sources: list[Source] = [],
        last: str = "";
}

obj Widget {
    has kind: int,
        kids: list[int] = [],
        literals: list[str] = [],
        parts: list[int] = [],
        showing: bool = True,
        content: str = "";
}

obj Runtime {
    has epoch: int = 0,
        building: bool = False,
        active: int = -1,
        pending: list[Widget] = [],
        handles: list[ot_handle] = [],
        bindings: list[Binding] = [],
        dirty: set[int] = set();
}

glob ui = Runtime();

obj:pub Signal[T] {
    has _value: T,
        _source: Source = Source();

    has value: T {
        getter {
            current = ui.active;
            if current >= 0 and current not in self._source.listeners {
                self._source.listeners.add(current);
                ui.bindings[current].sources.append(self._source);
            }
            return self._value;
        }
        setter(v: T) {
            if ui.active >= 0 or ui.building {
                raise RuntimeError("A computation cannot write signals");
            }
            if self._value != v {
                self._value = v;
                for index in self._source.listeners {
                    ui.dirty.add(index);
                }
            }
        }
    }

    has live: Markup {
        getter {
            return bind(lambda -> str { str(self.value) });
        }
    }
}

def register(read: Callable[[], str]) -> int {
    if not ui.building {
        raise RuntimeError("Register bindings while mounting");
    }
    index = len(ui.bindings);
    ui.bindings.append(Binding(read=read));
    ui.dirty.add(index);
    return index;
}

# Markup is consumed at mount only. No user value is parsed as a marker.
def:pub bind[T](read: Callable[[], T]) -> Markup {
    index = register(lambda -> str { str(read()) });
    return unsafe_html(f"<b{ui.epoch}:{index}>");
}

def detach(index: int) -> None {
    effect = ui.bindings[index];
    for source in effect.sources {
        source.listeners.discard(index);
    }
    effect.sources.clear();
}

def evaluate(index: int) -> str {
    detach(index);
    ui.active = index;
    try {
        result = ui.bindings[index].read();
        return result;
    } finally {
        ui.active = -1;
    }
}

def remember(item: Widget) -> Markup {
    if not ui.building {
        raise RuntimeError("Widgets belong inside a view");
    }
    slot = len(ui.pending);
    ui.pending.append(item);
    return unsafe_html(f"<{ui.epoch}:{slot}>");
}

def slots(children: Markup) -> list[int] {
    ids: list[int] = [];
    prefix = f"<{ui.epoch}:";
    pieces = children.text.split(">");
    if pieces[-1].strip() != "" {
        raise ValueError("Wrap plain text in Text");
    }
    for piece in pieces[:-1] {
        token = piece.strip();
        if not token.startswith(prefix) {
            raise ValueError("Invalid or stale child");
        }
        index = int(token[len(prefix):]);
        if index < 0 or index >= len(ui.pending) {
            raise ValueError("Unknown child");
        }
        ids.append(index);
    }
    return ids;
}

def literal(raw: str) -> str {
    return raw.replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&");
}

def:pub Text(children: Markup, visible: Callable[[], bool] | None = None) -> Markup {
    item = Widget(kind=int(OT_SCENE_TEXT));
    slot = len(ui.pending);
    prefix = f"b{ui.epoch}:";
    pieces = children.text.split("<");
    item.literals.append(literal(pieces[0]));
    for piece in pieces[1:] {
        end = piece.find(">");
        if end < 0 or not piece.startswith(prefix) {
            raise ValueError("Expected a text binding");
        }
        index = int(piece[len(prefix):end]);
        if index < 0 or index >= len(ui.bindings) or ui.bindings[index].owner != -1 {
            raise ValueError("Invalid or reused binding");
        }
        ui.bindings[index].owner = slot;
        item.parts.append(index);
        item.literals.append(literal(piece[end + 1:]));
    }
    if visible is not None {
        predicate = visible;
        gate = register(lambda -> str { "yes" if predicate() else "no" });
        ui.bindings[gate].owner = slot;
        ui.bindings[gate].gate = True;
    }
    return remember(item);
}

def:pub Box(children: Markup) -> Markup {
    return remember(Widget(kind=int(OT_SCENE_BOX), kids=slots(children)));
}

def border(panel: ot_handle) -> None {
    style = ot_scene_paint_options();
    style.struct_size = u32(sizeof(ot_scene_paint_options));
    style.abi_version = version;
    style.opacity = f32(1.0);
    style.border_sides = u32(15);
    for i in range(4) {
        style.border_color[i] = u16(255);
    }
    check(ot_scene_set_paint(ctx, &panel, &style));
}

def mount(scene: ot_handle, top: int) -> None {
    # Validate before changing the live scene. Children precede their parents.
    used: set[int] = {top};
    for item in ui.pending {
        for index in item.kids {
            if index in used {
                raise ValueError("Widget used twice");
            }
            used.add(index);
        }
    }
    if len(used) != len(ui.pending) {
        raise ValueError("Unattached widget");
    }
    if len(used) > 60 {
        raise ValueError("Demo limited to 60 widgets");
    }
    ui.handles = [];
    for i in range(len(ui.pending)) {
        item = ui.pending[i];
        handle = make_node(item.kind, i + 2);
        ui.handles.append(handle);
        if item.kind == int(OT_SCENE_BOX) {
            border(handle);
            for j in range(len(item.kids)) {
                child = ui.handles[item.kids[j]];
                check(ot_scene_move_node(ctx, &child, &handle, u32(j)));
            }
        }
    }
    panel = ui.handles[top];
    check(ot_scene_move_node(ctx, &panel, &scene, u32(0)));
}

def flush(initial: bool) -> None {
    if not initial and not ui.dirty {
        return;
    }
    changed = initial;
    targets: set[int] = set();
    if initial {
        for i in range(len(ui.pending)) {
            if ui.pending[i].kind == int(OT_SCENE_TEXT) {
                targets.add(i);
            }
        }
    }
    # Visibility runs first. A hidden label retains its handle but stops
    # listening to its text sources until it becomes visible again.
    for i in list(ui.dirty) {
        effect = ui.bindings[i];
        if effect.gate {
            ui.dirty.discard(i);
            shown = evaluate(i) == "yes";
            slot = effect.owner;
            item = ui.pending[slot];
            if shown != item.showing {
                item.showing = shown;
                handle = ui.handles[slot];
                mode = OT_DISPLAY_FLEX if shown else OT_DISPLAY_NONE;
                check(
                    ot_scene_set_style(
                        ctx,
                        &handle,
                        u32(OT_STYLE_ENUM),
                        u32(OT_STYLE_ENUM_DISPLAY),
                        u32(OT_EDGE_NONE),
                        u32(OT_UNIT_UNDEFINED),
                        f32(mode),
                        u32(0),
                    ),
                );
                changed = True;
                if shown {
                    targets.add(slot);
                    for part in item.parts {
                        ui.dirty.add(part);
                    }
                } else {
                    for part in item.parts {
                        ui.dirty.discard(part);
                        detach(part);
                    }
                }
            }
        }
    }
    for i in ui.dirty {
        effect = ui.bindings[i];
        value = evaluate(i);
        if effect.last != value {
            effect.last = value;
            targets.add(effect.owner);
        }
    }
    ui.dirty.clear();
    # Multiple bindings may share a single OpenTUI label. Write it once.
    for slot in targets {
        item = ui.pending[slot];
        if item.showing {
            next_text = item.literals[0];
            for j in range(len(item.parts)) {
                next_text += ui.bindings[item.parts[j]].last + item.literals[j + 1];
            }
            if next_text != item.content {
                set_text(ui.handles[slot], next_text);
                item.content = next_text;
                changed = True;
            }
        }
    }
    if changed {
        paint();
    }
}

def start(scene: ot_handle, view: Callable[[], Markup]) -> None {
    ui.epoch += 1;
    ui.building = True;
    try {
        roots = slots(view());
    } finally {
        ui.building = False;
    }
    if len(roots) != 1 or roots[0] != len(ui.pending) - 1 {
        raise ValueError("Return one root widget");
    }
    for effect in ui.bindings {
        if effect.owner < 0 {
            raise ValueError("Unattached text binding");
        }
    }
    mount(scene, roots[0]);
    flush(True);
}

def paint -> None {
    frame = ot_scene_frame_request();
    frame.struct_size = u32(sizeof(ot_scene_frame_request));
    frame.abi_version = version;
    bg = array[u16, 4]();
    bg[3] = u16(255);
    check(ot_scene_paint(ctx, &session, addressof(bg[0]), u32(0), u32(0), &mut frame));
    outcome = u32(0);
    check(ot_scene_frame_commit(ctx, &session, &frame, u32(0), &mut outcome));
    if outcome != OT_RENDER_PENDING and outcome != OT_RENDER_PRESENTED {
        raise RuntimeError(f"Frame rejected: {outcome}");
    }
    written = u32(1);
    while written != 0 {
        check(ot_session_drain_stdout(ctx, &session, u32(65536), &mut written));
    }
}

def show(view: Callable[[], Markup], on_key: Callable[[str], None]) -> None {
    display = ot_session_renderer_options();
    display.struct_size = u32(sizeof(ot_session_renderer_options));
    display.abi_version = version;
    display.width = u32(46);
    display.height = u32(5);
    display.remote = u32(1);
    check(ot_session_attach_renderer(ctx, &session, &display));
    scene = make_node(int(OT_SCENE_ROOT), 1);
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
        start(scene, view);
        while True {
            key = os.read(0, 1);
            if key == b"" or key == b"q" or key == b"\x03" {
                break;
            }
            if key[0] < 128 {
                on_key(chr(key[0]));
                flush(False);
            }
        }
    } finally {
        if interactive {
            termios.tcsetattr(0, termios.TCSANOW, saved);
            os.write(1, b"\x1b[0m\x1b[?1049l\x1b[?25h");
        }
    }
}

def:pub run(view: Callable[[], Markup], on_key: Callable[[str], None]) -> None {
    if not ctx.is_null() {
        raise RuntimeError("Only one active terminal root is supported");
    }
    ui.dirty.clear();
    ui.pending = [];
    ui.handles = [];
    options = ot_context_options();
    options.struct_size = u32(sizeof(ot_context_options));
    options.abi_version = version;
    options.object_capacity = u32(64);
    options.render_cells_max = u32(512);
    output = ot_session_options();
    output.struct_size = u32(sizeof(ot_session_options));
    output.abi_version = version;
    output.chunk_size = u32(4096);
    output.span_capacity = u32(4);
    output.max_bytes = u64(16384);
    check(ot_context_create(&options, &mut ctx));
    try {
        check(ot_session_create(ctx, &output, &mut session));
        try {
            show(view, on_key);
            check(ot_session_close(ctx, &session));
        } except Exception {
            ot_session_cancel(ctx, &session);
            raise;
        }
    } finally {
        for index in range(len(ui.bindings)) {
            detach(index);
        }
        ui.bindings.clear();
        ui.dirty.clear();
        ui.pending.clear();
        ui.handles.clear();
        check(ot_context_destroy(ctx));
        ctx = ptr[ot_context]();
        session = ot_handle();
    }
}
