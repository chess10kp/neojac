use rune_kit::{Kit, PaletteFocus, PaletteSeed};

/// A Rune `Kit` that Jac can hold. The neojac compiler fails on any struct with 64 or more public
/// fields (jaseci-labs/neojac#348) and `Kit` holds a `Palette` of 68, so `Kit` itself cannot be
/// bound. This type keeps it in a private field, which is not built by keyword, and hands out
/// `&Kit` for the widget builders: `Button.new("Save").build(theme.kit())`. Jac never names `Kit`.
pub struct KitHandle {
    kit: Kit,
}

impl KitHandle {
    pub fn neutral(dark: bool) -> KitHandle {
        KitHandle { kit: Kit::neutral(dark) }
    }

    pub fn from_palette(seed: PaletteSeed) -> KitHandle {
        KitHandle { kit: Kit::from_palette(seed) }
    }

    pub fn from_palette_focus(seed: PaletteSeed, focus: PaletteFocus) -> KitHandle {
        KitHandle { kit: Kit::from_palette_focus(seed, focus) }
    }

    pub fn kit(&self) -> &Kit {
        &self.kit
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{layout_finite, press, slider_on_change_tx, switch_on_toggle_tx};
    use rune_kit::{Badge, Button, Slider, Switch};

    #[test]
    fn a_theme_builds_widgets_in_both_modes() {
        for dark in [false, true] {
            let theme = KitHandle::neutral(dark);
            assert!(layout_finite(Button::new("Save").build(theme.kit()).key("switch")));
            assert!(layout_finite(Badge::new("New").build(theme.kit()).key("switch")));
        }
    }

    #[test]
    fn a_palette_theme_differs_from_the_neutral_one() {
        let seed = PaletteSeed { bg: rune::oklch(0.2, 0.01, 250.0), fg: rune::oklch(0.95, 0.01, 250.0), accent: rune::oklch(0.7, 0.15, 30.0) };
        assert_ne!(
            format!("{:?}", KitHandle::from_palette(seed).kit().c.page),
            format!("{:?}", KitHandle::neutral(true).kit().c.page)
        );
    }

    #[test]
    fn a_generated_adapter_runs_the_handler_with_its_arguments() {
        let handle = KitHandle::neutral(false);
        let slider = slider_on_change_tx(Slider::new("vol", 0.2), |value, done| if value.is_finite() && done { 5 } else { 4 });
        let report = press(slider.build(handle.kit()), "vol");
        assert!(report.contains("first=5"), "{report}");
    }

    #[test]
    fn a_generated_adapter_without_arguments_runs_on_every_press() {
        let handle = KitHandle::neutral(true);
        let count = std::rc::Rc::new(std::cell::Cell::new(0));
        let seen = count.clone();
        let switch = switch_on_toggle_tx(Switch::new(false), move || { seen.set(seen.get() + 1); seen.get() });
        let report = press(switch.build(handle.kit()).key("sw"), "sw");
        assert!(report.ends_with("first=1 second=2"), "{report}");
        assert_eq!(count.get(), 2);
    }
}
