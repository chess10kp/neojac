
// Owned inputs for El builders. Keep borrowed static slices in the host and
// leave direct method invocation and combinations to Jac.
pub fn el_center() -> rune::Align { rune::Align::Center }
pub fn el_direction() -> rune::Direction { rune::Direction::Ltr }
pub fn el_cursor() -> rune::Cursor { rune::Cursor::Pointer }
pub fn el_duration() -> std::time::Duration { std::time::Duration::from_millis(80) }
pub fn el_inset() -> Option<f32> { Some(3.) }
pub fn el_order() -> Option<bool> { Some(true) }
pub fn el_ink() -> Option<rune::Color> { Some(rune::tok::accent(1, true)) }
pub fn el_range() -> std::ops::Range<usize> { 0..3 }
pub fn el_run() -> rune::text::Run { rune::text::Run::new("one two") }
pub fn el_font() -> rune::TextStyle { rune::TextStyle::new(14., 450.) }
pub fn el_case() -> rune::TextCase { rune::TextCase::Uppercase }
pub fn el_box() -> rune::SpanBox { rune::SpanBox::new().radius(2.) }
pub fn el_highlight() -> rune::TextHighlight {
    rune::TextHighlight::new(0..3, rune::tok::accent(1, true))
}
pub fn el_link() -> rune::Link { rune::Link::new(0..3, "one") }
pub fn el_slot() -> rune::InlineBox { rune::InlineBox::new(18., 18.) }
pub fn el_rich() -> rune::RichStyle { rune::RichStyle::default() }
pub fn el_live() -> rune::LiveText { rune::LiveText::new("one") }
pub fn el_spring() -> rune::Spring { rune::Spring::new(0.25, 0.) }
pub fn el_transition() -> rune::Transition { rune::Transition::opacity() }
pub fn el_growth() -> rune::GrowthSpec { rune::GrowthSpec::default() }
pub fn el_loop() -> rune::LoopSpec { rune::LoopSpec::rotation(2.) }
pub fn el_cycle() -> rune::Cycle {
    rune::Cycle { period: 1., phase: 0., stops: &[(0., 1.), (1., 0.5)], still: 1., fps: 30. }
}
pub fn el_sequence() -> rune::Sequence {
    static FRAMES: [rune::Beat; 2] = [rune::Beat::new(0.), rune::Beat::new(0.2).scale(1.05)];
    rune::Sequence::new(&FRAMES)
}
pub fn el_filter() -> rune::ImageFilter { rune::ImageFilter::Nearest }
pub fn el_pixels() -> rune::Pixels {
    let source = rune::Pixels::new();
    source.set(1, 1, vec![32, 96, 160, 255]);
    source
}
pub fn el_fit() -> rune::SurfaceFit { rune::SurfaceFit::Fit }
pub fn el_surface() -> rune::NativeSurface { rune::NativeSurface::new() }
pub fn el_shape() -> rune::Shape { rune::Shape::new() }

// These concrete wrappers expose standard trait implementations to the Rust
// binding generator. The element methods still run directly from Jac.
pub struct ElGradientStops(Vec<(f32, rune::Color)>);
impl AsRef<[(f32, rune::Color)]> for ElGradientStops {
    fn as_ref(&self) -> &[(f32, rune::Color)] { &self.0 }
}
pub fn el_gradient_stops() -> ElGradientStops {
    ElGradientStops(vec![(0., rune::tok::accent(1, true)), (1., rune::tok::accent(2, true))])
}

pub struct ElLiveNumber(rune::Live<f32>);
impl From<ElLiveNumber> for rune::live::Binding<f32> {
    fn from(value: ElLiveNumber) -> Self { (&value.0).into() }
}
pub fn el_live_number() -> ElLiveNumber { ElLiveNumber(rune::Live::new(0.75)) }

pub struct ElLiveColor(rune::Live<rune::Color>);
impl From<ElLiveColor> for rune::live::Binding<rune::Color> {
    fn from(value: ElLiveColor) -> Self { (&value.0).into() }
}
pub fn el_live_color() -> ElLiveColor {
    ElLiveColor(rune::Live::new(rune::tok::accent(2, true)))
}

pub fn el_anchor_position(overlay: El, above: bool) -> bool {
    let tree = rune::col()
        .child(rune::el().h(80.))
        .child(rune::el().key("anchor").size(40., 20.))
        .child(overlay.key("overlay").size(30., 10.));
    let mut rt = Runtime::new(TreeApp { tree: Some(tree) }, view_stored,
        (320., 240.), Env::new(true, 1.));
    rt.frame(0.);
    match (rt.presented("anchor"), rt.presented("overlay")) {
        (Some((anchor, _)), Some((overlay, _))) if above => overlay[1] + overlay[3] < anchor[1],
        (Some((anchor, _)), Some((overlay, _))) => overlay[1] > anchor[1] + anchor[3],
        _ => false,
    }
}

pub fn el_bottom() -> rune::Side { rune::Side::Bottom }

pub struct ElChildren(Vec<El>);

impl IntoIterator for ElChildren {
    type Item = El;
    type IntoIter = std::vec::IntoIter<El>;

    fn into_iter(self) -> Self::IntoIter {
        self.0.into_iter()
    }
}

pub fn el_children(first: El, second: El) -> ElChildren {
    ElChildren(vec![first, second])
}

pub fn el_children_in_order(tree: El) -> bool {
    let mut runtime = Runtime::new(
        TreeApp { tree: Some(tree) },
        view_stored,
        (320., 240.),
        Env::new(true, 1.),
    );
    runtime.frame(0.);
    match (runtime.presented("first"), runtime.presented("second")) {
        (Some((first, _)), Some((second, _))) => {
            first[2] == 40. && first[3] == 20. && second[2] == 30. && second[3] == 15.
                && first[1] + first[3] <= second[1]
        }
        _ => false,
    }
}
