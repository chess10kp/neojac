//! Images, documents, zoomable viewers and media playback.
//!
//! What a widget keeps between Jac renders (a decode, a player, a zoom) is found again by its
//! key. Only the scene on screen owns it, so whatever leaves the screen is freed.

use std::cell::{Cell, OnceCell, RefCell};
use std::collections::HashMap;
use std::rc::{Rc, Weak};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use rune::{
    AnimationControl, Image, ImageCache, LottieCache, LottieControl, PageImage, PdfPreview, Player,
    PlayerState, SurfaceFit, Waker,
};
use rune_kit::diff::{DiffMode, DiffState, DiffView};
use rune_kit::image_zoom::ImagePane;
use rune_kit::media_viewer::{AnnotationTool, AspectRatio, MediaViewer, MediaViewerState, ViewerMode};
use rune_kit::{AnsiLog, AnsiLogView, CodeView, ImageZoom, Markdown, Preview, PreviewFrame, Stage, StageZoom};

use super::*;
use crate::scene::ScenePass;
use crate::slots::{lens, new_state, state, state_mut, with_state};

/// A waker for work that finishes off the UI thread.
fn forward() -> Waker {
    Arc::new(crate::shell::wake)
}

thread_local! {
    static IMAGES: OnceCell<ImageCache> = const { OnceCell::new() };
    static LOTTIES: OnceCell<LottieCache> = const { OnceCell::new() };
    static MATH: OnceCell<rune_kit::math::Client> = const { OnceCell::new() };
    /// Images still decoding: the view runs again once each is done.
    static PENDING: RefCell<Vec<Image>> = const { RefCell::new(Vec::new()) };
    static LIVE: RefCell<HashMap<String, Weak<Entry>>> = RefCell::new(HashMap::new());
}

fn images<R>(call: impl FnOnce(&ImageCache) -> R) -> R {
    IMAGES.with(|cache| call(cache.get_or_init(|| ImageCache::new(forward()))))
}

fn settled(image: &Image) -> bool {
    image.error().is_some() || image.size().is_some()
}

fn watch(image: Image) -> Image {
    if !settled(&image) {
        PENDING.with(|pending| {
            let mut pending = pending.borrow_mut();
            if !pending.iter().any(|other| other.id() == image.id()) {
                pending.push(image.clone());
            }
        });
    }
    image
}

/// An image from `data`, or from the file at `path` when there are no bytes.
fn load(path: &str, data: &Arc<[u8]>) -> Image {
    watch(images(|cache| {
        if data.is_empty() {
            // The size is only what an SVG file is rasterized to; its layout size is its own.
            cache.file(path, 256.0, 2.0)
        } else {
            cache.load(data.clone())
        }
    }))
}

fn image_status(image: &Image) -> String {
    match (image.error(), image.intrinsic_size()) {
        (Some(error), _) => format!("failed: {error}"),
        (None, Some([width, height])) => format!("ready {width}x{height}"),
        (None, None) => "loading".to_string(),
    }
}

fn player_status(player: &Player) -> String {
    match player.state() {
        PlayerState::Loading => "loading".to_string(),
        PlayerState::Ready => "ready".to_string(),
        PlayerState::Playing => "playing".to_string(),
        PlayerState::Ended => "ended".to_string(),
        PlayerState::Failed(error) => format!("failed: {error}"),
        _ => "unknown".to_string(),
    }
}

// --- what a key keeps ----------------------------------------------------

enum Content {
    Image { image: Image, control: AnimationControl, playing: Cell<Option<bool>> },
    Lottie { lottie: Option<rune::Lottie>, error: String, control: OnceCell<LottieControl> },
    Pane { image: Image, zoom: StateId },
    Stage { image: Image, zoom: StateId },
    Preview { image: Image, zoom: StateId },
    Viewer { first: Image, second: Option<Image>, state: StateId, framed: Cell<bool>, mode: RefCell<String>, tool: RefCell<String> },
    Player { player: Player, playing: Cell<bool>, seek: Cell<f64>, shown: RefCell<String> },
    Diff { state: StateId, split: Cell<bool> },
    Pdf { page: i64, raster: Raster, image: OnceCell<Image> },
}

/// A PDF page and the document's page count, filled by the thread that rasterizes it.
type Raster = Arc<Mutex<Option<std::result::Result<(PageImage, usize), String>>>>;

type Report<T> = RefCell<Option<Rc<dyn Fn(T) -> i64>>>;

struct Entry {
    path: String,
    data: Arc<[u8]>,
    content: Content,
    status: Report<String>,
    level: Report<i64>,
    told_status: RefCell<String>,
    told_level: Cell<i64>,
}

/// The entry of `key`, made anew when its source changed.
fn retain(key: String, path: &str, data: &[u8], make: impl FnOnce(&Arc<[u8]>) -> Content) -> Rc<Entry> {
    let found = LIVE.with(|live| live.borrow().get(&key).and_then(Weak::upgrade));
    if let Some(entry) = found.filter(|entry| entry.path == path && *entry.data == *data) {
        return entry;
    }
    let data: Arc<[u8]> = data.into();
    let content = make(&data);
    let entry = Rc::new(Entry {
        path: path.to_string(),
        data,
        content,
        status: RefCell::new(None),
        level: RefCell::new(None),
        told_status: RefCell::new(String::new()),
        told_level: Cell::new(100),
    });
    LIVE.with(|live| {
        let mut live = live.borrow_mut();
        live.retain(|_, entry| entry.strong_count() > 0);
        live.insert(key, Rc::downgrade(&entry));
    });
    entry
}

fn on_status(entry: &Entry, status: impl Fn(&str) -> i64 + 'static) {
    *entry.status.borrow_mut() = Some(Rc::new(move |text: String| status(&text)));
}

fn on_level(entry: &Entry, level: impl Fn(i64) -> i64 + 'static) {
    *entry.level.borrow_mut() = Some(Rc::new(level));
}

/// Called by the window's poll: tells Jac what finished or changed since the last poll, and steps
/// zoom animations. True when the view has something new to draw.
pub(crate) fn media_due(app: &mut App, tx: &mut Tx) -> bool {
    // Nothing reaches Jac before the first scene is on screen.
    if app.component_revision.get() <= 0 {
        return false;
    }
    let mut changed = PENDING.with(|pending| {
        let mut pending = pending.borrow_mut();
        let before = pending.len();
        pending.retain(|image| !settled(image));
        pending.len() != before
    });
    changed |= MATH.with(|math| math.get().is_some_and(rune_kit::math::Client::changed));
    let entries: Vec<Rc<Entry>> = LIVE.with(|live| live.borrow().values().filter_map(Weak::upgrade).collect());
    let mut sounding = false;
    for entry in entries {
        let mut status = None;
        let mut level = None;
        match &entry.content {
            Content::Image { image, .. } => status = Some(image_status(image)),
            Content::Lottie { lottie, error, .. } => {
                status = Some(match lottie {
                    None => format!("failed: {error}"),
                    Some(lottie) if lottie.error().is_some() => {
                        format!("failed: {}", lottie.error().map(ToString::to_string).unwrap_or_default())
                    }
                    Some(lottie) if lottie.is_ready() => "ready".to_string(),
                    Some(_) => "loading".to_string(),
                });
            }
            Content::Pane { image, zoom } | Content::Preview { image, zoom } => {
                status = Some(image_status(image));
                let zoom = state_mut::<ImageZoom>(app, zoom);
                if zoom.gliding() {
                    changed |= zoom.poll(tx.clock(), tx);
                }
                level = Some(i64::from(zoom.level()));
                // A fitted image reads as 100 before the first layout measures it.
                if !zoom.zoomed() {
                    level = Some(100);
                }
            }
            Content::Stage { image, zoom } => {
                status = Some(image_status(image));
                let zoom = state::<StageZoom>(app, zoom);
                level = Some(if zoom.zoomed() { i64::from(zoom.level()) } else { 100 });
            }
            Content::Viewer { first, second, state: viewer, framed, .. } => {
                status = Some(match second {
                    Some(second) if !settled(second) => "loading".to_string(),
                    _ => image_status(first),
                });
                if let (false, Some([width, height])) = (framed.get(), first.size()) {
                    framed.set(true);
                    state_mut::<MediaViewerState>(app, viewer).set_aspect(AspectRatio::from_dimensions(width, height));
                    changed = true;
                }
            }
            Content::Player { player, shown, .. } => {
                status = Some(player_status(player));
                if player.is_audio() {
                    let label = player_label(player);
                    if *shown.borrow() != label {
                        *shown.borrow_mut() = label;
                        changed = true;
                    }
                    sounding |= player.is_playing();
                }
            }
            Content::Diff { .. } => {}
            Content::Pdf { page, raster, image } => {
                let done = raster.lock().ok().and_then(|mut done| done.take());
                match done {
                    Some(Ok((raster, pages))) => {
                        let made = images(|cache| cache.rgba(raster.width, raster.height, raster.rgba));
                        image.get_or_init(|| made);
                        status = Some(format!("ready page {} of {pages}", page + 1));
                    }
                    Some(Err(error)) => status = Some(format!("failed: {error}")),
                    None => {}
                }
            }
        }
        if let Some(status) = status {
            if status != "loading" && *entry.told_status.borrow() != status {
                *entry.told_status.borrow_mut() = status.clone();
                changed = true;
                let report = entry.status.borrow().clone();
                if let Some(report) = report {
                    deliver(app, Some(tx), || report(status));
                }
            }
        }
        if let Some(level) = level {
            if entry.told_level.replace(level) != level {
                changed = true;
                let report = entry.level.borrow().clone();
                if let Some(report) = report {
                    deliver(app, Some(tx), || report(level));
                }
            }
        }
    }
    // Sound draws no frames, so its time is read on a timer.
    if sounding {
        tx.wake_after(Duration::from_millis(100));
    }
    changed
}

// --- shared elements -----------------------------------------------------

// Errors name a path, which has no space to wrap at.
fn message(content: impl Into<String>) -> El {
    text(content.into()).wrap().wrap_anywhere()
}

/// Takes no room in the layout: what a widget drawn in the window's layer leaves behind.
fn placeholder() -> El {
    rune::el().absolute(0.0, 0.0).size(0.0, 0.0).inert()
}

fn name_of<'a>(path: &'a str, label: &'a str) -> &'a str {
    if !label.is_empty() {
        label
    } else {
        std::path::Path::new(path).file_name().and_then(|name| name.to_str()).unwrap_or("image")
    }
}

fn natural(image: &Image) -> Option<[f32; 2]> {
    if image.error().is_some() {
        return None;
    }
    image.intrinsic_size()
}

fn pending_or_failed(image: &Image) -> El {
    match image.error() {
        Some(error) => message(format!("Could not load image: {error}")),
        None => message("Loading image..."),
    }
}

/// An image filling its parent, letterboxed.
fn filling(image: &Image) -> El {
    if image.error().is_some() || image.size().is_none() {
        return pending_or_failed(image);
    }
    rune::el().w_full().h_full().pixels_fit(image.pixels(), SurfaceFit::Fit)
}

// --- images --------------------------------------------------------------

/// An image in `frame`, from the bytes `data` or else the file at `path`. Without a set height it
/// draws at its own size, up to the frame's width; with one it fits (or, `cover`, fills) the
/// frame. `playing` pauses or resumes an animated GIF, WebP or PNG.
pub fn media_image(
    scene: ComponentScene,
    frame: El,
    key: &str,
    path: &str,
    data: &[u8],
    label: &str,
    sized: bool,
    cover: bool,
    playing: bool,
    status: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let entry = retain(format!("image:{key}"), path, data, |data| Content::Image {
        image: load(path, data),
        control: AnimationControl::new(),
        playing: Cell::new(None),
    });
    on_status(&entry, status);
    if let Content::Image { control, playing: was, .. } = &entry.content {
        if was.replace(Some(playing)) != Some(playing) {
            if playing {
                control.play();
            } else {
                control.pause();
            }
        }
    }
    let label = name_of(path, label).to_string();
    let key = key.to_string();
    scene.built(move |_| {
        let Content::Image { image, control, .. } = &entry.content else { return placeholder() };
        let shown = match natural(image) {
            None => pending_or_failed(image),
            Some([width, _]) => {
                let pixels = image.controlled(control);
                let element = rune::el().key(format!("{key}:pixels")).w_full();
                if sized {
                    let fit = if cover { SurfaceFit::Fill } else { SurfaceFit::Fit };
                    element.h_full().pixels_fit(&pixels, fit)
                } else {
                    element.max_w(width).pixels(&pixels)
                }
            }
        };
        frame.clone().role("image").label(label.clone()).child(shown)
    })
}

/// A Lottie (Bodymovin JSON or dotLottie) animation in `frame`, from bytes or a file. An empty
/// `label` keeps the animation's own name.
pub fn media_lottie(
    scene: ComponentScene,
    frame: El,
    key: &str,
    path: &str,
    data: &[u8],
    label: &str,
    playing: bool,
    looping: bool,
    status: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let entry = retain(format!("lottie:{key}"), path, data, |data| {
        let bytes = if data.is_empty() { std::fs::read(path).map(Arc::from) } else { Ok(data.clone()) };
        let (lottie, error) = match bytes {
            Ok(bytes) => {
                let lottie = LOTTIES.with(|cache| cache.get_or_init(|| LottieCache::new(forward())).load(bytes));
                (Some(lottie), String::new())
            }
            Err(error) => (None, error.to_string()),
        };
        Content::Lottie { lottie, error, control: OnceCell::new() }
    });
    on_status(&entry, status);
    if let Content::Lottie { control, .. } = &entry.content {
        if let Some(control) = control.get() {
            control.set_looping(looping);
            if playing {
                control.play();
            } else {
                control.pause();
            }
        }
    }
    let label = label.to_string();
    scene.built(move |_| {
        let Content::Lottie { lottie, error, control } = &entry.content else { return placeholder() };
        let shown = match lottie {
            None => message(format!("Could not load animation: {error}")),
            Some(lottie) => {
                if let Some(error) = lottie.error() {
                    message(format!("Could not load animation: {error}"))
                } else if let Some(made) = lottie.control() {
                    let control = control.get_or_init(|| {
                        made.set_looping(looping);
                        if playing {
                            made.play();
                        } else {
                            made.pause();
                        }
                        made
                    });
                    let element = rune::lottie(control).w_full().h_full();
                    if label.is_empty() {
                        element
                    } else {
                        element.label(label.clone())
                    }
                } else {
                    message("Loading animation...")
                }
            }
        };
        frame.clone().child(shown)
    })
}

// --- zoom and pan --------------------------------------------------------

/// An image the user zooms and pans inside `frame`, which needs a size.
pub fn media_image_pane(
    scene: ComponentScene,
    frame: El,
    key: &str,
    path: &str,
    data: &[u8],
    label: &str,
    status: impl Fn(&str) -> i64 + 'static,
    zoomed: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let entry = retain(format!("pane:{key}"), path, data, |data| Content::Pane {
        image: load(path, data),
        zoom: new_state(ImageZoom::new()),
    });
    on_status(&entry, status);
    on_level(&entry, zoomed);
    let label = name_of(path, label).to_string();
    let key = key.to_string();
    scene.built(move |paint| {
        let Content::Pane { image, zoom } = &entry.content else { return placeholder() };
        let shown = match natural(image) {
            None => pending_or_failed(image),
            Some(size) => ImagePane::new(lens::<ImageZoom>(zoom), size, rune::el().pixels(image.pixels()))
                .key(format!("{key}:pane"))
                .label(label.clone())
                .build_auto(state::<ImageZoom>(paint.app, zoom), &paint.app.kit, false),
        };
        frame.clone().child(shown)
    })
}

/// An image on a stage with a zoom toolbar, inside `frame`, which needs a size.
pub fn media_image_stage(
    scene: ComponentScene,
    frame: El,
    key: &str,
    path: &str,
    data: &[u8],
    status: impl Fn(&str) -> i64 + 'static,
    zoomed: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let entry = retain(format!("stage:{key}"), path, data, |data| Content::Stage {
        image: load(path, data),
        zoom: new_state(StageZoom::new()),
    });
    on_status(&entry, status);
    on_level(&entry, zoomed);
    scene.built(move |paint| {
        let Content::Stage { image, zoom } = &entry.content else { return placeholder() };
        let shown = match natural(image) {
            None => pending_or_failed(image),
            Some(size) => Stage::new(lens::<StageZoom>(zoom), size, rune::el().pixels(image.pixels()))
                .build_auto(state::<StageZoom>(paint.app, zoom), &paint.app.kit),
        };
        frame.clone().child(shown)
    })
}

fn window_of(paint: &mut ScenePass) -> [f32; 2] {
    let (width, height) = paint.cx.window_size();
    [width, height]
}

/// A full-window modal preview of an image with zoom controls. Escape, the close button and a
/// press beside the image ask `close`. While `open` is false nothing is shown or kept.
pub fn media_preview(
    scene: ComponentScene,
    key: &str,
    open: bool,
    path: &str,
    data: &[u8],
    label: &str,
    close: impl Fn() -> i64 + 'static,
    status: impl Fn(&str) -> i64 + 'static,
    zoomed: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    if !open {
        return scene;
    }
    let entry = retain(format!("preview:{key}"), path, data, |data| Content::Preview {
        image: load(path, data),
        zoom: new_state(ImageZoom::new()),
    });
    on_status(&entry, status);
    on_level(&entry, zoomed);
    let label = name_of(path, label).to_string();
    let close = Rc::new(close);
    scene.built(move |paint| {
        let Content::Preview { image, zoom } = &entry.content else { return placeholder() };
        let close = close.clone();
        let closing = move |app: &mut App, tx: &mut Tx| {
            deliver(app, Some(tx), || close());
        };
        let preview = match natural(image) {
            None => PreviewFrame::<App>::new(pending_or_failed(image))
                .label(label.clone())
                .on_close(closing)
                .build(&paint.app.kit),
            Some(size) => {
                let window = window_of(paint);
                Preview::new(lens::<ImageZoom>(zoom), size, rune::el().pixels(image.pixels()))
                    .label(label.clone())
                    .on_close(closing)
                    .build(state::<ImageZoom>(paint.app, zoom), &paint.app.kit, window, false)
            }
        };
        paint.layer.push(preview);
        placeholder()
    })
}

/// The preview's modal frame around any Jac content. A non-empty `level` adds the zoom controls,
/// which only report the presses: the content does the zooming.
pub fn media_preview_frame(
    scene: ComponentScene,
    open: bool,
    content: ComponentScene,
    label: &str,
    level: &str,
    close: impl Fn() -> i64 + 'static,
    zoom_out: impl Fn() -> i64 + 'static,
    fit: impl Fn() -> i64 + 'static,
    zoom_in: impl Fn() -> i64 + 'static,
) -> ComponentScene {
    if !open {
        return scene;
    }
    let (label, level) = (label.to_string(), level.to_string());
    let (close, zoom_out, fit, zoom_in) = (Rc::new(close), Rc::new(zoom_out), Rc::new(fit), Rc::new(zoom_in));
    scene.built(move |paint| {
        let inside = content.render(paint);
        let close = close.clone();
        let mut frame = PreviewFrame::<App>::new(inside).label(label.clone()).on_close(move |app, tx| {
            deliver(app, Some(tx), || close());
        });
        if !level.is_empty() {
            let (zoom_out, fit, zoom_in) = (zoom_out.clone(), fit.clone(), zoom_in.clone());
            frame = frame.zoom(
                level.clone(),
                move |app: &mut App, tx: &mut Tx| {
                    deliver(app, Some(tx), || zoom_out());
                },
                move |app: &mut App, tx: &mut Tx| {
                    deliver(app, Some(tx), || fit());
                },
                move |app: &mut App, tx: &mut Tx| {
                    deliver(app, Some(tx), || zoom_in());
                },
            );
        }
        let built = frame.build(&paint.app.kit);
        paint.layer.push(built);
        placeholder()
    })
}

// --- media viewer --------------------------------------------------------

fn mode_name(mode: ViewerMode) -> &'static str {
    match mode {
        ViewerMode::Single => "single",
        ViewerMode::TwoUp => "two_up",
        ViewerMode::SplitWipe => "wipe",
    }
}

fn mode_of(name: &str) -> ViewerMode {
    match name {
        "two_up" => ViewerMode::TwoUp,
        "wipe" => ViewerMode::SplitWipe,
        _ => ViewerMode::Single,
    }
}

fn tool_of(name: &str) -> AnnotationTool {
    match name {
        "pen" => AnnotationTool::Pen,
        "eraser" => AnnotationTool::Eraser,
        "line" => AnnotationTool::Line,
        "arrow" => AnnotationTool::Arrow,
        "rect" => AnnotationTool::Rect,
        "ellipse" => AnnotationTool::Ellipse,
        _ => AnnotationTool::Navigate,
    }
}

/// Rune Kit's media viewer over one image, or two to compare: `mode` is "single", "two_up" or
/// "wipe"; `tool` is "navigate", "pen", "eraser", "line", "arrow", "rect" or "ellipse". An empty
/// `second_path` and `second_data` mean one image. The user's own keys change mode, wipe and
/// frame; a new `mode` or `tool` from Jac changes them back.
pub fn media_viewer(
    scene: ComponentScene,
    frame: El,
    key: &str,
    path: &str,
    data: &[u8],
    second_path: &str,
    second_data: &[u8],
    label: &str,
    mode: &str,
    tool: &str,
    width: f64,
    height: f64,
    read_only: bool,
    status: impl Fn(&str) -> i64 + 'static,
    mode_changed: impl Fn(&str) -> i64 + 'static,
    wipe_changed: impl Fn(f64) -> i64 + 'static,
    frame_changed: impl Fn(i64) -> i64 + 'static,
    annotated: impl Fn(i64) -> i64 + 'static,
) -> ComponentScene {
    let second: Option<Image> =
        (!second_path.is_empty() || !second_data.is_empty()).then(|| load(second_path, &second_data.into()));
    let second_id = second.as_ref().map(Image::id);
    let entry = retain(format!("viewer:{key}:{second_id:?}"), path, data, |data| Content::Viewer {
        first: load(path, data),
        second,
        state: new_state(MediaViewerState::new()),
        framed: Cell::new(false),
        mode: RefCell::new(String::new()),
        tool: RefCell::new(String::new()),
    });
    on_status(&entry, status);
    if let Content::Viewer { state: viewer, mode: was_mode, tool: was_tool, .. } = &entry.content {
        if *was_mode.borrow() != mode {
            *was_mode.borrow_mut() = mode.to_string();
            with_state::<MediaViewerState, _>(viewer, |state| state.set_mode(mode_of(mode)));
        }
        if *was_tool.borrow() != tool {
            *was_tool.borrow_mut() = tool.to_string();
            with_state::<MediaViewerState, _>(viewer, |state| state.set_tool(tool_of(tool)));
        }
    }
    let label = name_of(path, label).to_string();
    let key = key.to_string();
    let size = [width as f32, height as f32];
    let mode_changed = Rc::new(mode_changed);
    let wipe_changed = Rc::new(wipe_changed);
    let frame_changed = Rc::new(frame_changed);
    let annotated = Rc::new(annotated);
    scene.built(move |paint| {
        let Content::Viewer { first, second, state: viewer, .. } = &entry.content else { return placeholder() };
        let (mode_changed, wipe_changed) = (mode_changed.clone(), wipe_changed.clone());
        let (frame_changed, annotated) = (frame_changed.clone(), annotated.clone());
        let strokes = viewer.clone();
        let mut built = MediaViewer::new(lens::<MediaViewerState>(viewer), filling(first))
            .key(format!("{key}:viewer"))
            .label(label.clone())
            .read_only(read_only)
            .on_mode_change(move |app: &mut App, mode, tx: &mut Tx| {
                deliver(app, Some(tx), || mode_changed(mode_name(mode)));
            })
            .on_wipe_change(move |app: &mut App, at, tx: &mut Tx| {
                deliver(app, Some(tx), || wipe_changed(f64::from(at)));
            })
            .on_playhead(move |app: &mut App, at, tx: &mut Tx| {
                deliver(app, Some(tx), || frame_changed(at));
            })
            .on_annotation_change(move |app: &mut App, tx: &mut Tx| {
                let count = state::<MediaViewerState>(app, &strokes).annotations().len() as i64;
                deliver(app, Some(tx), || annotated(count));
            });
        if let Some(second) = second {
            built = built.secondary(filling(second));
        }
        let built = built.build(state::<MediaViewerState>(paint.app, viewer), size, &paint.app.kit);
        frame.clone().child(built)
    })
}

// --- documents -----------------------------------------------------------

/// A Markdown document: CommonMark and GFM with highlighted code, mermaid diagrams and TeX math.
/// Relative image sources are files under `base`. A pressed link goes to `link`, or, with
/// `open_links`, to the system's browser.
pub fn media_markdown(
    source: &str,
    key: &str,
    base: &str,
    selectable: bool,
    open_links: bool,
    kit: &Kit,
    link: impl Fn(&str) -> i64 + 'static,
) -> El {
    MATH.with(|math| {
        math.get_or_init(|| {
            let client = rune_kit::math::Client::default();
            client.set_waker(forward());
            client
        });
    });
    let base = std::path::PathBuf::from(base);
    let mut document = Markdown::new(source)
        .selectable(selectable)
        .images(move |src| {
            if src.contains("://") || src.starts_with("data:") {
                return None;
            }
            Some(load(&base.join(src).to_string_lossy(), &Arc::from([])))
        })
        .on_link_tx(move |app: &mut App, href: &str, tx: &mut Tx| {
            if open_links {
                tx.open_url(href).ok();
            } else {
                deliver(app, Some(tx), || link(href));
            }
        });
    if !key.is_empty() {
        document = document.key(key);
    }
    document.build(kit)
}

/// [`media_markdown`] built at each view pass in `frame`, so its images and math appear as they
/// finish.
pub fn media_document(
    scene: ComponentScene,
    frame: El,
    source: &str,
    key: &str,
    base: &str,
    selectable: bool,
    open_links: bool,
    link: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let (source, key, base) = (source.to_string(), key.to_string(), base.to_string());
    let link = Rc::new(link);
    scene.built(move |paint| {
        let link = link.clone();
        let document = media_markdown(&source, &key, &base, selectable, open_links, &paint.app.kit, move |href: &str| link(href));
        frame.clone().child(document)
    })
}

/// A read-only, syntax-highlighted block of code. An unknown or empty `language` is guessed.
/// `active` highlights a line, counted from 1; 0 highlights none.
pub fn media_code_block(code: &str, key: &str, language: &str, line_numbers: bool, wrap: bool, active: i64, kit: &Kit) -> El {
    let mut view = CodeView::new(code)
        .language_opt((!language.is_empty()).then(|| language.to_string()))
        .active_line((active > 0).then(|| active as usize - 1))
        .line_numbers(line_numbers)
        .wrap(wrap);
    if !key.is_empty() {
        view = view.key(key.to_string());
    }
    view.build(kit)
}

/// Terminal output with its ANSI colours and styles.
pub fn media_ansi_log(output: &str, key: &str, line_numbers: bool, wrap: bool, kit: &Kit) -> El {
    let log = AnsiLog::parse(output);
    let view = AnsiLogView::new(&log).line_numbers(line_numbers).wrap(wrap).build(kit);
    if key.is_empty() {
        view
    } else {
        view.key(key.to_string())
    }
}

/// A unified diff (`git diff` output) with file headers and highlighted lines, side by side
/// when `split`.
pub fn media_diff(scene: ComponentScene, frame: El, key: &str, patch: &str, split: bool) -> ComponentScene {
    let entry = retain(format!("diff:{key}"), patch, &[], |_| Content::Diff {
        state: new_state(DiffState::new(rune_kit::diff::parse(patch))),
        split: Cell::new(false),
    });
    if let Content::Diff { state: diff, split: was } = &entry.content {
        if was.replace(split) != split {
            let mode = if split { DiffMode::Split } else { DiffMode::Unified };
            with_state::<DiffState, _>(diff, |state| state.set_mode(mode));
        }
    }
    let key = key.to_string();
    scene.built(move |paint| {
        let Content::Diff { state: diff, .. } = &entry.content else { return placeholder() };
        let (read, write) = (diff.clone(), diff.clone());
        let view = DiffView::new(
            move |app: &App| state::<DiffState>(app, &read),
            move |app: &mut App| state_mut::<DiffState>(app, &write),
        )
        .key(format!("{key}:diff"))
        .build(paint.app, &paint.app.kit);
        frame.clone().child(view)
    })
}

/// Page `page` (from 0) of a PDF, from bytes or a file, in `frame`. Only macOS can draw PDF
/// pages; elsewhere the status says it is unsupported.
pub fn media_pdf(
    scene: ComponentScene,
    frame: El,
    key: &str,
    path: &str,
    data: &[u8],
    page: i64,
    status: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let entry = retain(format!("pdf:{key}:{page}"), path, data, |data| {
        let raster = Raster::default();
        let (done, data, path, wake) = (raster.clone(), data.clone(), path.to_string(), forward());
        std::thread::spawn(move || {
            let result = rasterize(&path, data, page);
            if let Ok(mut done) = done.lock() {
                *done = Some(result);
            }
            wake();
        });
        Content::Pdf { page, raster, image: OnceCell::new() }
    });
    on_status(&entry, status);
    let key = key.to_string();
    scene.built(move |_| {
        let Content::Pdf { image, .. } = &entry.content else { return placeholder() };
        let told = entry.told_status.borrow();
        let shown = match image.get() {
            Some(image) => filling(image).key(format!("{key}:page")),
            None if told.is_empty() => message("Loading page..."),
            None => message(format!("Could not show PDF: {}", told.trim_start_matches("failed: "))),
        };
        frame.clone().child(shown)
    })
}

fn rasterize(path: &str, data: Arc<[u8]>, page: i64) -> std::result::Result<(PageImage, usize), String> {
    let data = if data.is_empty() { std::fs::read(path).map_err(|error| error.to_string())?.into() } else { data };
    let document = PdfPreview::open(data).map_err(|error| error.to_string())?;
    let raster = document.rasterize(page.max(0) as usize, 2048).map_err(|error| error.to_string())?;
    Ok((raster, document.page_count()))
}

// --- video and audio -----------------------------------------------------

fn player_label(player: &Player) -> String {
    let status = player_status(player);
    match player.duration() {
        Some(duration) => format!("{status} {:.1} / {duration:.1} s", player.time()),
        None => status,
    }
}

/// Video in `frame`, or sound with a line of state and time, from a file path or URL. `seek` jumps
/// when it changes to a time of zero or more, in seconds. Linux decodes with the GStreamer
/// installed on the machine, macOS with AVFoundation (no Ogg or WebM sound), Windows with Media
/// Foundation; a missing decoder shows as a "failed: ..." status.
pub fn media_player(
    scene: ComponentScene,
    frame: El,
    key: &str,
    source: &str,
    audio: bool,
    playing: bool,
    looping: bool,
    muted: bool,
    volume: f64,
    seek: f64,
    cover: bool,
    status: impl Fn(&str) -> i64 + 'static,
) -> ComponentScene {
    let kind = if audio { "audio" } else { "video" };
    let entry = retain(format!("{kind}:{key}"), source, &[], |_| {
        let player = if audio {
            Player::audio(source.to_string())
        } else if source.contains("://") {
            Player::url(source)
        } else {
            Player::file(source)
        };
        player.set_waker(forward());
        Content::Player { player, playing: Cell::new(false), seek: Cell::new(-1.0), shown: RefCell::new(String::new()) }
    });
    on_status(&entry, status);
    if let Content::Player { player, playing: was, seek: sought, .. } = &entry.content {
        player.set_looping(looping);
        player.set_muted(muted);
        player.set_volume(volume as f32);
        if sought.replace(seek) != seek && seek >= 0.0 {
            player.seek(seek);
        }
        if was.replace(playing) != playing {
            if playing {
                player.play();
            } else {
                player.pause();
            }
        }
    }
    let kind_key = format!("{key}:{kind}");
    scene.built(move |_| {
        let Content::Player { player, .. } = &entry.content else { return placeholder() };
        let shown = if audio {
            message(player_label(player)).key(kind_key.clone())
        } else if let PlayerState::Failed(error) = player.state() {
            message(format!("Could not play video: {error}"))
        } else {
            let fit = if cover { SurfaceFit::Fill } else { SurfaceFit::Fit };
            rune::el().key(kind_key.clone()).w_full().h_full().label("video").video(player, fit)
        };
        frame.clone().child(shown)
    })
}

/// The video and audio backend of this build's system.
pub fn media_backend() -> String {
    let backend = if cfg!(target_os = "linux") {
        "GStreamer"
    } else if cfg!(target_os = "macos") {
        "AVFoundation"
    } else if cfg!(target_os = "windows") {
        "Media Foundation"
    } else {
        "none"
    };
    backend.to_string()
}

// --- accessibility -------------------------------------------------------

/// What a screen reader is told about `element`: its ARIA role, name and longer description.
/// Empty strings leave the element's own. `hidden` leaves it and its content out altogether. A
/// role outside ARIA's is read as the description of what kind of group this is.
pub fn media_accessible(element: El, role: &str, label: &str, description: &str, hidden: bool) -> El {
    let mut out = element;
    if !role.is_empty() {
        out = match rune::a11y::intern_role(role) {
            Some(known) => out.role(known),
            None => out.role("group").role_description(role.to_string()),
        };
    }
    if !label.is_empty() {
        out = out.label(label.to_string());
    }
    if !description.is_empty() {
        out = out.description(description.to_string());
    }
    if hidden {
        out = out.a11y_hidden();
    }
    out
}
