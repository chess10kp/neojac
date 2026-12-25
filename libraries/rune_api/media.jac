"""Images, documents, zoomable viewers, video, audio and accessibility views."""

type MediaSrc = str | bytes;

obj MediaView(View) {
    has build: Callable[[ComponentScene, Render], ComponentScene];

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj ElementView(View) {
    has make: Callable[[Render], El];

    override def el(render: Render) -> El;
}

obj DocumentView(ElementView) {
    has build: Callable[[ComponentScene, Render], ComponentScene];

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

obj AccessibleView(View) {
    has child: View,
        role: str,
        label: str,
        description: str,
        hidden: bool;

    def mark(element: El) -> El;

    override def el(render: Render) -> El;

    override def place(scene: ComponentScene, render: Render) -> ComponentScene;
}

def:priv ignore_media_status(value: str);

def:priv ignore_media_number(value: int);

def:priv ignore_media_position(value: float);

def:priv media_path(src: MediaSrc) -> str;

def:priv media_data(src: MediaSrc) -> bytes;

def:priv media_key(src: MediaSrc, id: str, kind: str) -> str;

def:priv media_child_key(id: str, kind: str) -> str;

def:priv media_frame(style: Style | None, id: str, kit: Kit, height: float) -> El;

def:priv report_later[A](render: Render, handler: Callable[[A], None]) -> Callable[[
    A,
], int];

def playback_backend -> str;

def Image(
    src: MediaSrc,
    label: str = "",
    id: str = "",
    style: Style | None = None,
    cover: bool = False,
    playing: bool = True,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View;

def Lottie(
    src: MediaSrc,
    label: str = "",
    id: str = "",
    style: Style | None = None,
    playing: bool = True,
    looping: bool = True,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View;

def ImagePane(
    src: MediaSrc,
    label: str = "",
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
    on_zoom: Callable[[int], None] = ignore_media_number,
) -> View;

def ImageStage(
    src: MediaSrc,
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
    on_zoom: Callable[[int], None] = ignore_media_number,
) -> View;

def Preview(
    src: MediaSrc,
    visible: bool,
    on_close: Callable[[], None],
    label: str = "",
    id: str = "",
    on_status: Callable[[str], None] = ignore_media_status,
    on_zoom: Callable[[int], None] = ignore_media_number,
) -> View;

def PreviewFrame(
    children: Children,
    visible: bool,
    on_close: Callable[[], None],
    label: str = "",
    level: str = "",
    on_zoom_out: Callable[[], None] = nothing,
    on_fit: Callable[[], None] = nothing,
    on_zoom_in: Callable[[], None] = nothing,
) -> View;

def MediaViewer(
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
) -> View;

def Markdown(
    source: str,
    id: str = "",
    base: str = ".",
    selectable: bool = True,
    on_link: Callable[[str], None] | None = None,
    style: Style | None = None,
) -> View;

def CodeBlock(
    code: str,
    language: str = "",
    id: str = "",
    line_numbers: bool = True,
    wrap: bool = False,
    style: Style | None = None,
    active_line: int = 0,
) -> View;

def AnsiText(
    output: str,
    id: str = "",
    line_numbers: bool = False,
    wrap: bool = False,
    style: Style | None = None,
) -> View;

def Diff(
    patch: str, id: str = "diff", split: bool = False, style: Style | None = None
) -> View;

def Video(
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
) -> View;

def Audio(
    source: str,
    playing: bool = False,
    looping: bool = False,
    muted: bool = False,
    volume: float = 1.0,
    seek: float = -1.0,
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View;

def Accessible(
    child: View,
    role: str = "",
    label: str = "",
    description: str = "",
    hidden: bool = False,
) -> View;

def PdfPage(
    src: MediaSrc,
    page: int = 0,
    id: str = "",
    style: Style | None = None,
    on_status: Callable[[str], None] = ignore_media_status,
) -> View;
