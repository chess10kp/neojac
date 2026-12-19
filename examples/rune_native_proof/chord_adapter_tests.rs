#[cfg(test)]
mod chord_adapter_tests {
    use super::*;
    use ShortcutModifier::{Ctrl, Primary, Shift};
    use ShortcutPlatform::{Linux, Mac, Windows};

    #[test]
    fn modifier_identity_order_and_bounds() {
        assert!(NativeChord::parse("ctrl+ctrl+t").is_none());
        assert!(NativeChord::parse("f25").is_none());
        let keys = NativeChord::parse(" Primary + SHIFT + T ").unwrap();
        assert_eq!(keys.spec(), "mod+shift+t");
        assert_eq!(keys.label_on(Mac), "⇧⌘T");
        assert_eq!(keys.label_on(Linux), "Ctrl+Shift+T");
        assert!(keys.has(Primary) && !keys.has(Ctrl));
        assert_eq!(keys.modifier_count(Mac), 2);
        assert!(keys.modifier_is(Mac, 0, Shift) && keys.modifier_is(Mac, 1, Primary));
        assert!(keys.modifier_is(Linux, 0, Primary) && keys.modifier_is(Linux, 1, Shift));
        assert!(!keys.modifier_is(Mac, usize::MAX, Shift));
        let control = NativeChord::parse("ctrl+t").unwrap().with_modifier(Shift);
        assert!(keys.same_keys(&control, Windows));
        assert!(!keys.same_keys(&control, Mac));
    }

    #[test]
    fn platform_override_preserves_default_and_copied_chord() {
        let typed = ShortcutEvent::text("T", true, false, true, false, false);
        let extra = ShortcutEvent::text("t", true, false, true, true, false);
        let escape = ShortcutEvent::named("Escape", false, false, false, false, false).unwrap();
        let base = NativeKeybind::parse("mod+shift+t, esc").unwrap();
        assert_eq!(base.count(Linux), 2);
        assert_eq!(base.label_on(Mac), "⇧⌘T");
        assert!(base.chord(Mac, 2).is_none());
        assert!(base.on(Mac, "unknown-key").is_none());
        let disabled = base.on(Mac, "none").unwrap();
        assert!(!disabled.matches_on(&escape, Mac) && disabled.matches_on(&escape, Linux));
        assert!(base.matches_on(&escape, Mac));
        let rebound = disabled.on(Mac, "ctrl+shift+t").unwrap();
        assert_eq!(rebound.spec_on(Mac), "ctrl+shift+t");
        assert!(rebound.matches_on(&typed, Mac) && !base.matches_on(&typed, Mac));
        assert!(!rebound.matches_on(&extra, Mac));
        let saved = base.chord(Windows, 0).unwrap();
        drop(base);
        assert!(saved.matches_on(&typed, Windows));
        assert!(!saved.matches_on(&extra, Windows));
    }

    #[test]
    fn named_events_need_a_complete_identity() {
        for missing in [
            "Function", "Command", "Modifier", "Media", "Text", "Unknown",
        ] {
            assert!(ShortcutEvent::named(missing, false, false, false, false, false).is_none());
        }
        let enter = ShortcutEvent::named("Enter", false, true, false, false, false).unwrap();
        assert!(NativeChord::parse("mod+enter").unwrap().matches(&enter));
        let back = ShortcutEvent::named("Tab", true, false, false, false, false).unwrap();
        assert!(NativeKeybind::parse("shift+tab").unwrap().matches(&back));
    }
}
