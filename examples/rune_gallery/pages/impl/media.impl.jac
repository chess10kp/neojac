impl media_files -> str {
    dir = os.path.join(tempfile.gettempdir(), "rune-gallery-media");
    os.makedirs(dir, exist_ok=True);
    files: dict[str, bytes] = {"photo.png": PHOTO, "clip.webm": CLIP, "tone.wav": TONE};
    for name in files {
        with open(os.path.join(dir, name), "wb") as out {
            out.write(files[name]);
        }
    }
    return dir;
}

impl media_ready(seen: dict[str, any], section: str, names: list[str]) -> View {
    for name in names {
        if name not in seen {
            return Text("waiting");
        }
    }
    return Column([Text("ready")], id=f"media-{section}-ready");
}

impl media_images(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View {
    playing = me.state("gif", True);
    small = Style(width=48.0, height=48.0);
    return Column(
        [
            Row(
                [
                    Image(
                        PNG,
                        label="png",
                        id="img-png",
                        style=small,
                        on_status=note("png"),
                    ),
                    Image(
                        JPG,
                        label="jpg",
                        id="img-jpg",
                        style=small,
                        on_status=note("jpg"),
                    ),
                    Image(
                        GIF,
                        label="gif",
                        id="img-gif",
                        style=small,
                        playing=playing.read(),
                        on_status=note("gif"),
                    ),
                    Image(
                        WEBP,
                        label="webp",
                        id="img-webp",
                        style=small,
                        on_status=note("webp"),
                    ),
                    Image(
                        BMP,
                        label="bmp",
                        id="img-bmp",
                        style=small,
                        on_status=note("bmp"),
                    ),
                    Image(
                        ICO,
                        label="ico",
                        id="img-ico",
                        style=small,
                        on_status=note("ico"),
                    ),
                    Image(
                        SVG,
                        label="svg",
                        id="img-svg",
                        style=small,
                        on_status=note("svg"),
                    ),
                ],
                style=Style(gap=8.0),
            ),
            Row(
                [
                    Image(
                        os.path.join(dir, "photo.png"),
                        id="img-file",
                        style=Style(width=160.0),
                        on_status=note("file"),
                    ),
                    Image(
                        b"not an image",
                        label="broken",
                        id="img-broken",
                        style=Style(width=160.0),
                        on_status=note("broken"),
                    ),
                    Image(
                        os.path.join(dir, "absent.png"),
                        id="img-missing",
                        style=Style(width=160.0),
                        on_status=note("missing"),
                    ),
                    Lottie(
                        SQUARE,
                        id="lottie",
                        style=Style(width=96.0, height=96.0),
                        on_status=note("lottie"),
                    ),
                ],
                style=Style(gap=8.0),
            ),
            Button(
                "Pause animation" if playing.read() else "Play animation",
                lambda { playing.write(not playing.read()); },
                id="gif-toggle",
            ),
            media_ready(
                seen,
                "images",
                [
                    "png",
                    "jpg",
                    "gif",
                    "webp",
                    "bmp",
                    "ico",
                    "svg",
                    "file",
                    "broken",
                    "missing",
                    "lottie",
                ],
            ),
        ],
        style=Style(gap=8.0),
    );
}

impl media_documents(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View {
    split = me.state("split", False);
    return Row(
        [
            Column(
                Markdown(
                    NOTES,
                    id="notes",
                    base=dir,
                    on_link=lambda (href: str) { print(f"media link: {href}"); },
                ),
                style=Style(width=480.0),
                scroll=True,
                id="notes-scroll",
            ),
            Column(
                [
                    Button(
                        "Unified" if split.read() else "Split",
                        lambda { split.write(not split.read()); },
                        id="diff-split",
                    ),
                    Diff(
                        PATCH, id="diff", split=split.read(), style=Style(height=180.0)
                    ),
                    CodeBlock(
                        "fn main() {\n    println!(\"hi\");\n}",
                        language="rust",
                        id="code",
                    ),
                    AnsiText(TERMINAL, id="log"),
                    PdfPage(
                        DOC, id="pdf", style=Style(height=120.0), on_status=note("pdf")
                    ),
                ],
                style=Style(grow=1.0, gap=8.0),
            ),
        ],
        style=Style(grow=1.0, gap=10.0),
    );
}

impl media_viewers(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View {
    photo = os.path.join(dir, "photo.png");
    preview = me.state("preview", False);
    framed = me.state("framed", False);
    mode = me.state("mode", "single");
    half = Style(width=360.0, height=200.0);
    return Column(
        [
            Row(
                [
                    ImagePane(
                        photo,
                        label="pane photo",
                        id="pane",
                        style=half,
                        on_status=note("pane"),
                        on_zoom=lambda (level: int) {
                            print(f"media pane zoom: {level}");
                        },
                    ),
                    ImageStage(PHOTO, id="stage", style=half, on_status=note("stage")),
                ],
                style=Style(gap=10.0),
            ),
            Row(
                [
                    Button(
                        "Open preview",
                        lambda { preview.write(True); },
                        id="open-preview",
                    ),
                    Button(
                        "Open frame", lambda { framed.write(True); }, id="open-frame"
                    ),
                    Button(
                        "Compare wipe", lambda { mode.write("wipe"); }, id="viewer-wipe"
                    ),
                ],
                style=Style(gap=8.0),
            ),
            MediaViewer(
                PHOTO,
                compare=PNG,
                label="compare",
                id="viewer",
                mode=mode.read(),
                width=480.0,
                height=270.0,
                on_status=note("viewer"),
                on_mode=lambda (value: str) {
                    mode.write(value);
                    print(f"media mode: {value}");
                },
            ),
            Preview(
                photo,
                preview.read(),
                lambda {
                    preview.write(False);
                    print("media preview closed");
                },
                label="photo preview",
                id="preview",
            ),
            PreviewFrame(
                [Text("framed content")],
                framed.read(),
                lambda {
                    framed.write(False);
                    print("media frame closed");
                },
                label="framed preview",
                level="100%",
            ),
            media_ready(seen, "viewers", ["pane", "stage", "viewer"]),
        ],
        style=Style(gap=8.0),
    );
}

impl media_playback(
    me: WindowHooks,
    dir: str,
    note: Callable[[str], Callable[[str], None]],
    seen: dict[str, any],
) -> View {
    playing = me.state("playing", False);
    return Column(
        [
            Row(
                [
                    Video(
                        os.path.join(dir, "clip.webm"),
                        playing=playing.read(),
                        looping=True,
                        muted=True,
                        id="clip",
                        style=Style(width=320.0, height=240.0),
                        on_status=note("clip"),
                    ),
                    Audio(
                        os.path.join(dir, "tone.wav"),
                        playing=playing.read(),
                        muted=True,
                        id="tone",
                        style=Style(width=240.0),
                        on_status=note("tone"),
                    ),
                ],
                style=Style(gap=10.0),
            ),
            Accessible(
                Row([
                    Button(
                        "Pause" if playing.read() else "Play",
                        lambda { playing.write(not playing.read()); },
                        id="media-play",
                    ),
                ]),
                role="toolbar",
                label="Playback controls",
            ),
            Accessible(
                Text(f"playback backend: {playback_backend()}"),
                role="status",
                label="Media status",
                description="The system's media backend",
            ),
            Accessible(Text("decoration"), hidden=True),
            media_ready(seen, "playback", ["tone"]),
        ],
        style=Style(gap=8.0),
    );
}

impl media_page -> View {
    with use("media_page") as me {
        dir = me.lazy("dir", media_files).read();
        section = me.state("section", "images");
        statuses = me.map_state("status", "", {});
        done = statuses.read();
        note = lambda (name: str) -> Callable[[str], None] {
            return lambda (value: str) {
                print(f"media {name}: {value}");
                statuses.put(name, value);
            };
        };
        now = section.read();
        body = media_images(me, dir, note, done);
        if now == "documents" {
            body = Column(
                [
                    media_ready(done, "documents", ["pdf"]),
                    media_documents(me, dir, note, done),
                ],
                style=Style(grow=1.0, gap=8.0),
            );
        } elif now == "viewers" {
            body = media_viewers(me, dir, note, done);
        } elif now == "playback" {
            body = media_playback(me, dir, note, done);
        }
        return Column(
            [
                Row(
                    [
                        Button(
                            "Images",
                            lambda { section.write("images"); },
                            id="media:images",
                        ),
                        Button(
                            "Documents",
                            lambda { section.write("documents"); },
                            id="media:documents",
                        ),
                        Button(
                            "Viewers",
                            lambda { section.write("viewers"); },
                            id="media:viewers",
                        ),
                        Button(
                            "Playback",
                            lambda { section.write("playback"); },
                            id="media:playback",
                        ),
                    ],
                    style=Style(gap=8.0),
                ),
                Column([body], style=Style(grow=1.0), id="shown:" + now),
            ],
            style=Style(grow=1.0, gap=10.0),
        );
    }
}
