import from desktop {
    NativeChord,
    NativeKeybind,
    ShortcutEvent,
    ShortcutPlatform,
    ShortcutModifier,
}

def check(ok: bool, label: str) {
    if not ok {
        raise RuntimeError(label);
    }
}

with entry {
    linux = ShortcutPlatform.Linux;
    mac = ShortcutPlatform.Mac;
    windows = ShortcutPlatform.Windows;
    check(NativeChord.parse("ctrl+ctrl+t").is_none(), "duplicate modifier");
    check(NativeChord.parse("f25").is_none(), "unknown function key");
    chord = NativeChord.parse(" Primary + SHIFT + T ").unwrap();
    check(str(chord.spec()) == "mod+shift+t", "normalized spelling");
    check(str(chord.label_on(mac)) == "⇧⌘T", "Mac glyphs");
    check(str(chord.label_on(linux)) == "Ctrl+Shift+T", "Linux label");
    check(chord.has(ShortcutModifier.Primary), "as written");
    check(not chord.has(ShortcutModifier.Ctrl), "implicit control");
    check(chord.modifier_count(linux) == 2, "modifier count");
    check(chord.modifier_is(mac, 0, ShortcutModifier.Shift), "Mac modifier order");
    check(chord.modifier_is(linux, 0, ShortcutModifier.Primary), "Linux modifier order");
    check(not chord.modifier_is(mac, 2, ShortcutModifier.Shift), "out of range");
    control = NativeChord.parse("ctrl+t").unwrap().with_modifier(ShortcutModifier.Shift);
    check(chord.same_keys(control, windows), "Windows primary");
    check(not chord.same_keys(control, mac), "Mac control");
    print("chord queries passed");

    typed = ShortcutEvent.text("T", True, False, True, False, False);
    check(chord.matches(typed), "native Linux match");
    check(chord.matches_on(typed, windows), "Windows match");
    check(not chord.matches_on(typed, mac), "Mac distinction");
    extra = ShortcutEvent.text("t", True, False, True, True, False);
    check(not chord.matches_on(extra, linux), "extra modifier");
    check(
        ShortcutEvent.named("Function", False, False, False, False, False).is_none(),
        "incomplete event",
    );
    escape = ShortcutEvent.named("Escape", False, False, False, False, False).unwrap();
    keys = NativeKeybind.parse("mod+shift+t, esc").unwrap();
    check(keys.count(linux) == 2, "alternatives");
    check(keys.chord(linux, 2).is_none(), "alternative bounds");
    check(keys.chord(linux, 0).unwrap().same_keys(chord, linux), "owned chord");
    check(str(keys.label_on(mac)) == "⇧⌘T", "first label");
    check(keys.matches(escape), "native named key");
    check(keys.matches_on(typed, linux), "first alternative");
    check(keys.matches_on(escape, mac), "second alternative");
    check(keys.on(mac, "unknown-key").is_none(), "invalid override");
    disabled = keys.on(mac, "none").unwrap();
    check(not disabled.matches_on(escape, mac), "disabled");
    check(disabled.matches_on(escape, windows), "other targets retained");
    check(keys.matches_on(escape, mac), "original retained");
    rebound = disabled.on(mac, "ctrl+shift+t").unwrap();
    check(rebound.matches_on(typed, mac), "new override");
    check(str(rebound.spec_on(mac)) == "ctrl+shift+t", "override spelling");
    print("platform bindings passed");
}
