impl MediaView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    build = self.build;
    return build(scene, render);
}

impl ElementView.el(render: Render) -> El {
    make = self.make;
    return make(render);
}

impl DocumentView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    build = self.build;
    return build(scene, render);
}

impl AccessibleView.mark(element: El) -> El {
    return media_accessible(
        element, self.role, self.label, self.description, self.hidden
    );
}

impl AccessibleView.el(render: Render) -> El {
    return self.mark(self.child.el(render));
}

impl AccessibleView.place(scene: ComponentScene, render: Render) -> ComponentScene {
    child = self.child;
    if isinstance(child, (TextView, ButtonView, PressableView)) {
        return scene.child(self.el(render));
    }
    return scene.branch(child.place(ComponentScene.new(self.mark(col())), render));
}

impl ignore_media_status(value: str) {}

impl ignore_media_number(value: int) {}

impl ignore_media_position(value: float) {}

impl media_path(src: MediaSrc) -> str {
    if isinstance(src, str) {
        return src;
    }
    return "";
}

impl media_data(src: MediaSrc) -> bytes {
    if isinstance(src, bytes) {
        return src;
    }
    return b"";
}

impl media_key(src: MediaSrc, id: str, kind: str) -> str {
    return id or media_path(src) or kind;
}

impl media_child_key(id: str, kind: str) -> str {
    if id == "" {
        return "";
    }
    return id + ":" + kind;
}

impl media_frame(style: Style | None, id: str, kit: Kit, height: float) -> El {
    out = col();
    if style is None or (style.height is None and style.grow is None) {
        out = out.h(f32(height));
    }
    return styled(out, style, id, kit);
}

impl report_later[A](render: Render, handler: Callable[[A], None]) -> Callable[[
    A,
], int] {
    ui = render.ui;
    return lambda (value: A) -> int {
        return dispatch_event(
            ui,
            ui.installed,
            lambda -> int {
                handler(value);
                return 1;
            },
        );
    };
}

impl playback_backend -> str {
    return str(media_backend().as_str());
}

impl Image(
    src: MediaSrc,
    label: str = "",
    id: str = "",
    style: Style | None = None,
    cover: bool = False,
    playing: bool = True,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View {
    key = media_key(src, id, "image");
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            sized = style is not None
                and (style.height is not None or style.grow is not None);
            return media_image(
                scene,
                styled(col(), style, key, render.kit),
                key,
                media_path(src),
                media_data(src),
                label,
                sized,
                cover,
                playing,
                report_later(render, on_status),
            );
        },
    );
}

impl Lottie(
    src: MediaSrc,
    label: str = "",
    id: str = "",
    style: Style | None = None,
    playing: bool = True,
    looping: bool = True,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View {
    key = media_key(src, id, "lottie");
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_lottie(
                scene,
                media_frame(style, key, render.kit, 160.0),
                key,
                media_path(src),
                media_data(src),
                label,
                playing,
                looping,
                report_later(render, on_status),
            );
        },
    );
}

impl ImagePane(
    src: MediaSrc,
    label: str = "",
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
    on_zoom: Callable[[int], None] = ignore_media_number,
) -> View {
    key = media_key(src, id, "image-pane");
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_image_pane(
                scene,
                media_frame(style, key, render.kit, 240.0),
                key,
                media_path(src),
                media_data(src),
                label,
                report_later(render, on_status),
                report_later(render, on_zoom),
            );
        },
    );
}

impl ImageStage(
    src: MediaSrc,
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
    on_zoom: Callable[[int], None] = ignore_media_number,
) -> View {
    key = media_key(src, id, "image-stage");
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_image_stage(
                scene,
                media_frame(style, key, render.kit, 240.0),
                key,
                media_path(src),
                media_data(src),
                report_later(render, on_status),
                report_later(render, on_zoom),
            );
        },
    );
}

impl Preview(
    src: MediaSrc,
    visible: bool,
    on_close: Callable[[], None],
    label: str = "",
    id: str = "",
    on_status: Callable[[str], None] = ignore_media_status,
    on_zoom: Callable[[int], None] = ignore_media_number,
) -> View {
    key = media_key(src, id, "preview");
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_preview(
                scene,
                key,
                visible,
                media_path(src),
                media_data(src),
                label,
                render.guard(on_close),
                report_later(render, on_status),
                report_later(render, on_zoom),
            );
        },
    );
}

impl PreviewFrame(
    children: Children,
    visible: bool,
    on_close: Callable[[], None],
    label: str = "",
    level: str = "",
    on_zoom_out: Callable[[], None] = nothing,
    on_fit: Callable[[], None] = nothing,
    on_zoom_in: Callable[[], None] = nothing,
) -> View {
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            if not visible {
                return scene;
            }
            content = Column(children).place(ComponentScene.new(col()), render);
            return media_preview_frame(
                scene,
                visible,
                content,
                label,
                level,
                render.guard(on_close),
                render.guard(on_zoom_out),
                render.guard(on_fit),
                render.guard(on_zoom_in),
            );
        },
    );
}

impl MediaViewer(
    src: MediaSrc,
    compare: MediaSrc = "",
    label: str = "",
    id: str = "",
    mode: str = "single",
    tool: str = "navigate",
    width: float = 640.0,
    height: float = 360.0,
    read_only: bool = False,
    on_status: Callable[[str], None] = ignore_media_status,
    on_mode: Callable[[str], None] = ignore_media_status,
    on_wipe: Callable[[float], None] = ignore_media_position,
    on_frame: Callable[[int], None] = ignore_media_number,
    on_annotate: Callable[[int], None] = ignore_media_number,
) -> View {
    key = media_key(src, id, "media-viewer");
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_viewer(
                scene,
                styled(col(), Style(width=width, height=height), key, render.kit),
                key,
                media_path(src),
                media_data(src),
                media_path(compare),
                media_data(compare),
                label,
                mode,
                tool,
                width,
                height,
                read_only,
                report_later(render, on_status),
                render.guard1(on_mode),
                render.guard1(on_wipe),
                render.guard1(on_frame),
                render.guard1(on_annotate),
            );
        },
    );
}

impl Markdown(
    source: str,
    id: str = "",
    base: str = ".",
    selectable: bool = True,
    on_link: Callable[[str], None] | None = None,
    style: Style | None = None,
) -> View {
    handler = ignore_media_status if on_link is None else on_link;
    return DocumentView(
        make=lambda (render: Render) -> El {
            return styled(col(), style, id, render.kit).child(
                media_markdown(
                    source,
                    media_child_key(id, "markdown"),
                    base,
                    selectable,
                    on_link is None,
                    render.kit,
                    render.guard1(handler),
                ),
            );
        },
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_document(
                scene,
                styled(col(), style, id, render.kit),
                source,
                media_child_key(id, "markdown"),
                base,
                selectable,
                on_link is None,
                render.guard1(handler),
            );
        },
    );
}

impl CodeBlock(
    code: str,
    language: str = "",
    id: str = "",
    line_numbers: bool = True,
    wrap: bool = False,
    style: Style | None = None,
    active_line: int = 0,
) -> View {
    return ElementView(
        make=lambda (render: Render) -> El {
            return styled(col(), style, id, render.kit).child(
                media_code_block(
                    code,
                    media_child_key(id, "code"),
                    language,
                    line_numbers,
                    wrap,
                    active_line,
                    render.kit,
                ),
            );
        },
    );
}

impl AnsiText(
    output: str,
    id: str = "",
    line_numbers: bool = False,
    wrap: bool = False,
    style: Style | None = None,
) -> View {
    return ElementView(
        make=lambda (render: Render) -> El {
            return styled(col(), style, id, render.kit).child(
                media_ansi_log(
                    output, media_child_key(id, "ansi"), line_numbers, wrap, render.kit
                ),
            );
        },
    );
}

impl Diff(
    patch: str, id: str = "diff", split: bool = False, style: Style | None = None
) -> View {
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_diff(
                scene, media_frame(style, id, render.kit, 240.0), id, patch, split
            );
        },
    );
}

impl Video(
    source: str,
    playing: bool = False,
    looping: bool = False,
    muted: bool = False,
    volume: float = 1.0,
    seek: float = -1.0,
    cover: bool = False,
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View {
    key = id or source;
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_player(
                scene,
                media_frame(style, key, render.kit, 240.0),
                key,
                source,
                False,
                playing,
                looping,
                muted,
                volume,
                seek,
                cover,
                report_later(render, on_status),
            );
        },
    );
}

impl Audio(
    source: str,
    playing: bool = False,
    looping: bool = False,
    muted: bool = False,
    volume: float = 1.0,
    seek: float = -1.0,
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View {
    key = id or source;
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_player(
                scene,
                styled(col(), style, key, render.kit),
                key,
                source,
                True,
                playing,
                looping,
                muted,
                volume,
                seek,
                False,
                report_later(render, on_status),
            );
        },
    );
}

impl Accessible(
    child: View,
    role: str = "",
    label: str = "",
    description: str = "",
    hidden: bool = False,
) -> View {
    return AccessibleView(
        child=child, role=role, label=label, description=description, hidden=hidden
    );
}

impl PdfPage(
    src: MediaSrc,
    page: int = 0,
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View {
    key = media_key(src, id, "pdf");
    return MediaView(
        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {
            return media_pdf(
                scene,
                media_frame(style, key, render.kit, 240.0),
                key,
                media_path(src),
                media_data(src),
                page,
                report_later(render, on_status),
            );
        },
    );
}
