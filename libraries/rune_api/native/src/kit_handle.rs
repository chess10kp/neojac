use super::*;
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
    use rune_kit::{Badge, Button};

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
}

