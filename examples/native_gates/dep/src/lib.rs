//! A dependency crate: probe reexports `Color` and returns `Color` values,
//! so the program names `probe` alone and still gets dep's types.

pub struct Color {
    rgb: u32,
}

impl Color {
    /// `impl Into<String>`: the type parameter is the type of an argument.
    pub fn named(name: impl Into<String>) -> Color {
        let mut h: u32 = 2_166_136_261;
        for b in name.into().bytes() {
            h = (h ^ b as u32).wrapping_mul(16_777_619);
        }
        Color { rgb: h & 0x00ff_ffff }
    }

    /// A method generic over its own parameter, taken from the argument.
    pub fn label<S: Into<String>>(&self, s: S) -> String {
        format!("{:06x}-{}", self.rgb, s.into())
    }

    pub fn rgb(&self) -> u32 {
        self.rgb
    }
}

pub fn palette() -> Vec<Color> {
    vec![Color::named("red"), Color::named("teal")]
}
