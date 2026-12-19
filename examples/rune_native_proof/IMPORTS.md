# Testing the generated Rune bindings

Use the same patched checkout, Rustdoc JSON, XKB archive and native linker
paths as the [release component test](README.md). Run from this directory.
Set `RUNE_SOURCE` to the upstream checkout and `RUSTDOC` to the directory
containing both public JSON files. Leave `CARGO_TARGET_DIR` unset for
neojac builds.

```sh
python3 generate_exports.py "$RUSTDOC" --check
./bounded_build.sh python3 verify_deref.py
./bounded_build.sh python3 verify_imports.py --exclude Chord --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC"
./bounded_build.sh python3 verify_exports.py --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC"
./bounded_build.sh python3 verify_kit.py --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC"
./bounded_build.sh python3 verify_async_host.py --rune-source "$RUNE_SOURCE" --rustdoc "$RUSTDOC"
```

The optional Linux wrapper uses a systemd user service with a 4.5 GiB
memory limit, a single allowed CPU and a lock shared across invocations.
It reports peak memory on stderr. Set `RUNE_BUILD_MEMORY` to change the
limit. Build tools run in the user service environment with the cache,
Cargo and linker variables listed in [the script](bounded_build.sh).
Without systemd, run the Python commands directly and serialize builds.

## What the tests establish

The [inventory](generated_exports/inventory.json) maps public Rust paths to
Jac names. The generator preserves existing exports and assigns names to
avoid collisions. The verifier regenerates the source, appends the checked
[exports](generated_exports/exports.rs) to a temporary host and checks its
Cargo lock before and after compilation. A prepared tree must already have
the generated imports, Rust host and any test-specific Jac files.

The [Linux debug run](imports-evidence.json) imported 354 of the 355
generated names in one program, printed `Rune imports loaded` and exited
successfully. It records the hash of the neojac shared library reported by
Linux `ldd`. Omit `--exclude Chord` to retry the complete set on a newer
compiler. The failure on 0.6.7 is described below.
The release import test stripes all 355 names across ten release programs to limit
compiler memory. The ten batches remain unverified. The batch containing
`Chord` can encounter the same binding failure. Change the split with `--batches N`. Each program imports
its subset from the same host and writes a sentinel. These imports alone
give no direct method coverage. The Kit verifier exercises builders,
state transitions and finite keyed layouts. The async verifier uses one
headless Rune runtime with Jac asyncio and a retained pointer handler.
It does not exercise a platform window event loop.

The [small Deref probe](deref_probe) isolates a compiler failure found
while importing `MemoryClipboard`. The generated binding tried to move a
string out of a borrowed wrapper. The control replaces the wrapped return
value with a plain string. [Recorded diagnostics](deref-evidence.json)
identify the failing methods. The type stays in the Rust-only list while
that compiler limitation persists.

## Vector of unit enum values

The 355-name debug import on Linux with neojac 0.6.7 stopped at E1030.
Rune's `Chord::mods_on` returns `Vec<ChordMod>`. The generated
`NonNull_ChordMod.from_mut` tries to read `r.__neojac_at` on an enum
represented by a value. Even an import that never calls the method can
cause the compiler to check this generated conversion.

The [standalone example](enum_vec_probe/chords/src/lib.rs) needs no Rune
dependencies. From this directory run `python3 verify_enum_vec.py`.
The [saved result](enum-vec-evidence.json) records the enum failure and a
passing control. Both runs use the [same Jac source](enum_vec_probe/main.jac)
and a `Vec<ChordMod>` return. The control replaces the enum with a small
struct and associated constants. The verifier also accepts success in both
runs so a compiler fix can be detected on a later release.

## Owned keyboard shortcuts

The [shortcut adapter](chord_adapter.rs) wraps Rune chords and platform
bindings. It exposes modifier order through a count and a bounds-checked
predicate. Rust retains modifier vectors and borrowed slices. Reading a
binding's chord returns an owned copy, and a failed platform override
leaves the original binding intact.

```jac
import from desktop { NativeKeybind, ShortcutEvent, ShortcutPlatform }

with entry {
    keys = NativeKeybind.parse("mod+s, ctrl+shift+s").unwrap();
    typed = ShortcutEvent.text("s", False, False, True, False, False);
    print(keys.matches_on(typed, ShortcutPlatform.Linux));
}
```

For user settings, use `.is_none()` to handle invalid input before
calling `.unwrap()`. To build an event from a text snapshot, supply its
`text()`, `shift()`, `primary()`, `ctrl()`, `alt()` and `logo()` in that
order. For named keys such as Escape, pass `kind()` and the same flags to
`ShortcutEvent.named`. It returns an empty option for incomplete identities
such as a function key without a number. Matching uses the logical key and
physical modifier flags. The snapshot does not contain Rune's transient
transaction or layout-specific key base.

Run `./bounded_build.sh python3 verify_shortcuts.py --rune-source "$RUNE_SOURCE"`
to stage the adapter and run the [Linux Jac fixture](shortcuts.jac).
The [native tests](chord_adapter_tests.rs) cover copied values after the
binding is dropped, platform overrides, invalid specifications and matching.
These are adapter checks. They do not establish direct Jac imports of
`rune::Chord` or `rune::Keybind`.

The [saved Linux release](shortcuts-evidence.json) passed all 31 Jac
assertions, including malformed inputs, modifier order, extra modifiers,
case folding, named keys, platform defaults and disabled overrides.
