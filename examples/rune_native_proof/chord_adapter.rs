// The compiler's Vec<unit enum> shim is broken in 0.6.7. Keep the vector
// and borrowed chord slices in Rust, and expose owned values to Jac.
pub use rune::{ChordMod as ShortcutModifier, KeyPlatform as ShortcutPlatform};

pub struct NativeChord(rune::Chord);
pub struct NativeKeybind(rune::Keybind);
pub struct ShortcutEvent(rune::KeyEvent);

impl ShortcutEvent {
    /// Use the text and all five modifier flags from a Rune key snapshot.
    pub fn text(
        value: &str,
        shift: bool,
        primary: bool,
        ctrl: bool,
        alt: bool,
        logo: bool,
    ) -> Self {
        Self(rune::KeyEvent {
            key: rune::Key::Text(value.to_owned()),
            mods: rune::Mods {
                shift,
                cmd: primary,
                ctrl,
                alt,
                logo,
            },
        })
    }

    /// The non-text keys whose identity is preserved by KeySnapshot.kind().
    pub fn named(
        kind: &str,
        shift: bool,
        primary: bool,
        ctrl: bool,
        alt: bool,
        logo: bool,
    ) -> Option<Self> {
        use rune::Key;
        let key = match kind {
            "Enter" => Key::Enter,
            "Backspace" => Key::Backspace,
            "Delete" => Key::Delete,
            "Left" => Key::Left,
            "Right" => Key::Right,
            "Up" => Key::Up,
            "Down" => Key::Down,
            "Home" => Key::Home,
            "End" => Key::End,
            "PageUp" => Key::PageUp,
            "PageDown" => Key::PageDown,
            "Insert" => Key::Insert,
            "PrintScreen" => Key::PrintScreen,
            "ScrollLock" => Key::ScrollLock,
            "Pause" => Key::Pause,
            "Escape" => Key::Escape,
            "Tab" => Key::Tab,
            "ContextMenu" => Key::ContextMenu,
            _ => return None,
        };
        Some(Self(rune::KeyEvent {
            key,
            mods: rune::Mods {
                shift,
                cmd: primary,
                ctrl,
                alt,
                logo,
            },
        }))
    }
}

impl NativeChord {
    pub fn parse(spec: &str) -> Option<Self> {
        rune::Chord::parse(spec).ok().map(Self)
    }
    pub fn spec(&self) -> String {
        self.0.to_string()
    }
    pub fn label_on(&self, platform: ShortcutPlatform) -> String {
        self.0.label_on(platform)
    }
    pub fn has(&self, modifier: ShortcutModifier) -> bool {
        self.0.has(modifier)
    }
    pub fn with_modifier(&self, modifier: ShortcutModifier) -> Self {
        Self(self.0.with(modifier))
    }
    pub fn modifier_count(&self, platform: ShortcutPlatform) -> usize {
        self.0.mods_on(platform).len()
    }
    pub fn modifier_is(
        &self,
        platform: ShortcutPlatform,
        index: usize,
        modifier: ShortcutModifier,
    ) -> bool {
        self.0.mods_on(platform).get(index) == Some(&modifier)
    }
    pub fn same_keys(&self, other: &Self, platform: ShortcutPlatform) -> bool {
        self.0.same_keys(&other.0, platform)
    }
    pub fn matches(&self, event: &ShortcutEvent) -> bool {
        self.0.matches(&event.0)
    }
    pub fn matches_on(&self, event: &ShortcutEvent, platform: ShortcutPlatform) -> bool {
        self.0.matches_on(&event.0, platform)
    }
}

impl NativeKeybind {
    pub fn parse(spec: &str) -> Option<Self> {
        spec.parse().ok().map(Self)
    }
    /// Preserve the original value even if a user's replacement fails to parse.
    pub fn on(&self, platform: ShortcutPlatform, spec: &str) -> Option<Self> {
        let replacement = spec.parse::<rune::Keybind>().ok()?;
        Some(Self(
            self.0
                .clone()
                .on_chords(platform, replacement.chords_on(platform)),
        ))
    }
    pub fn count(&self, platform: ShortcutPlatform) -> usize {
        self.0.chords_on(platform).len()
    }
    pub fn chord(&self, platform: ShortcutPlatform, index: usize) -> Option<NativeChord> {
        self.0
            .chords_on(platform)
            .get(index)
            .copied()
            .map(NativeChord)
    }
    pub fn label_on(&self, platform: ShortcutPlatform) -> String {
        self.0.label_on(platform)
    }
    pub fn spec_on(&self, platform: ShortcutPlatform) -> String {
        self.0.spec_on(platform)
    }
    pub fn matches(&self, event: &ShortcutEvent) -> bool {
        self.0.matches(&event.0)
    }
    pub fn matches_on(&self, event: &ShortcutEvent, platform: ShortcutPlatform) -> bool {
        self.0.matches_on(&event.0, platform)
    }
}
