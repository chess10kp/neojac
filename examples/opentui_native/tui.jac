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
    ot_scene_destroy_node,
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

# Exactly one mounted root. Each render establishes a fresh dependency set.
obj Widget {
    has kind: int,
        content: str,
        kids: list[int];
}

obj Runtime {
    has epoch: int = 0,
        rendering: bool = False,
        dirty: bool = True,
        pending: list[Widget] = [],
        current: list[Widget] = [],
        handles: list[ot_handle] = [];
}

glob ui = Runtime();

obj:pub Signal[T] {
    has _value: T,
        _seen: int = -1;

    has value: T {
        getter {
            if ui.rendering {
                self._seen = ui.epoch;
            }
            return self._value;
        }
        setter(v: T) {
            if ui.rendering {
                raise RuntimeError("A view cannot write signals during render");
            }
            if self._value != v {
                self._value = v;
                if self._seen == ui.epoch {
                    ui.dirty = True;
                }
            }
        }
    }
}

# NeoJac combines nested children into Markup. Each widget contributes only a
# private, render-local index. OpenTUI handles never enter this string.
def remember(item: Widget) -> Markup {
    if not ui.rendering {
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

def:pub Text(children: Markup) -> Markup {
    # Undo exactly one layer of native JSX child escaping.
    raw = children.text;
    if "<" in raw {
        raise ValueError("Text only accepts scalar children");
    }
    value = raw.replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&");
    return remember(Widget(kind=int(OT_SCENE_TEXT), content=value, kids=[]));
}

def:pub Box(children: Markup) -> Markup {
    return remember(Widget(kind=int(OT_SCENE_BOX), content="", kids=slots(children)));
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

def same_shape -> bool {
    if len(ui.current) != len(ui.pending) {
        return False;
    }
    for i in range(len(ui.pending)) {
        old = ui.current[i];
        fresh = ui.pending[i];
        if old.kind != fresh.kind or old.kids != fresh.kids {
            return False;
        }
    }
    return True;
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
    for old in reversed(ui.handles) {
        check(ot_scene_destroy_node(ctx, &old));
    }
    ui.handles = [];
    for i in range(len(ui.pending)) {
        item = ui.pending[i];
        handle = make_node(item.kind, i + 2);
        ui.handles.append(handle);
        if item.kind == int(OT_SCENE_TEXT) {
            set_text(handle, item.content);
        } else {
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

def refresh(scene: ot_handle, view: Callable[[], Markup]) -> None {
    if not ui.dirty {
        return;
    }
    ui.epoch += 1;
    ui.pending = [];
    ui.rendering = True;
    try {
        roots = slots(view());
    } finally {
        ui.rendering = False;
    }
    if len(roots) != 1 or roots[0] != len(ui.pending) - 1 {
        raise ValueError("Return one root widget");
    }
    changed = False;
    if same_shape() {
        for i in range(len(ui.pending)) {
            if ui.current[i].content != ui.pending[i].content {
                set_text(ui.handles[i], ui.pending[i].content);
                changed = True;
            }
        }
    } else {
        mount(scene, roots[0]);
        changed = True;
    }
    ui.current = ui.pending;
    ui.dirty = False;
    if changed {
        paint();
    }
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
        refresh(scene, view);
        while True {
            key = os.read(0, 1);
            if key == b"" or key == b"q" or key == b"\x03" {
                break;
            }
            if key[0] < 128 {
                on_key(chr(key[0]));
                refresh(scene, view);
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
    ui.dirty = True;
    ui.current = [];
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
        check(ot_context_destroy(ctx));
        ctx = ptr[ot_context]();
        session = ot_handle();
    }
}
