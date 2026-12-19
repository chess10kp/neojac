# Real Rune research fixture

This fixture exercises real Rune and rune-kit through neojac's Rust toolchain.
It is evidence for the implementation plan, not the implementation of native Jac
JSX. The Jac caller loads the research library through a C ABI; this does not
prove static Jac/Rust linking or broad direct binding of Rune's public API.

Status on neojac 0.6.1 (`1cf52dd988a8`): `verify.py` passes — five unit tests,
the headless layout/retained-click binary, and both Jac cases. The live X11
smoke was not rerun.

On Linux, first build libxkbcommon 1.7.0 with `neojac cc`, using Meson, Bison and
Ninja. Disable X11, Wayland tools, documentation and xkbregistry for the core
static library. The VM experiment used:

```ini
# neojac-native.ini (adjust the executable path)
[binaries]
c = ['/data/home/.local/bin/neojac', 'cc']
ar = '/usr/bin/ar'
strip = '/usr/bin/strip'
```

```sh
meson setup xkb-build xkb-source --native-file neojac-native.ini \
  --buildtype=release -Ddefault_library=static \
  -Denable-x11=false -Denable-wayland=false -Denable-tools=false \
  -Denable-docs=false -Denable-xkbregistry=false \
  -Denable-bash-completion=false
ninja -C xkb-build -j2 libxkbcommon.a
```

The fixture also builds `compat.c` through Cargo's `cc` integration. Rune's
window path references `memfd_create`, whose libc entry point appeared after
neojac's glibc 2.17 baseline. The shim invokes the Linux syscall directly. It
does not suppress unresolved-symbol checks or link a newer host libc.

Set `RUNE_PROBE_XKB_LIB_DIR` to that build directory, and choose a persistent
Cargo target directory with enough disk space. Then run:

```sh
neojac cargo run --manifest-path plans/rune-ui-engine-probe/Cargo.toml
neojac cargo build --manifest-path plans/rune-ui-engine-probe/Cargo.toml --lib
neojac build plans/rune-ui-engine-probe/main.jac -o rune-jac-probe
./rune-jac-probe /path/to/target/debug/librune_actual_probe.so
```

The first command checks real layout and a retained Rune click handler. The last
command checks that the handler calls a captured Jac closure and returns `42`
and `43` on successive clicks.
The handler captures a shared registration token. Teardown retires the token,
drops the Rune runtime and checks for exactly one release notification. The unit
test also checks that retirement disables existing clones and that dropping one
clone does not release the registration early:

```sh
neojac cargo test --manifest-path plans/rune-ui-engine-probe/Cargo.toml --lib
```

The headless Jac probe transfers its held context through `rune_session_register`
and drives frames with `rune_session_step`. Close discards queued input, drops
the runtime and drains final-drop notifications on the owning thread. The Jac
probe counts one release per context and checks that the callback exception is
caught in Jac rather than crossing the C ABI.

The headless root owns the contexts, looks up handlers by registration generation,
and releases them when draining final-drop notifications after a frame or at
shutdown. A real headless Rune test clicks the original handler, commits its
replacement, verifies the old context is released during the turn, and clicks
again to verify dispatch reaches only the replacement. A separate test verifies
that a late notification cannot remove a newer registration. Run the locked
Linux headless build and both Jac cases
with `python3 plans/rune-ui-engine-probe/verify.py` after setting the XKB path.

### Live X11 smoke

Run the same verification plus the live smoke:

```sh
python3 plans/rune-ui-engine-probe/verify.py --live --xkb-lib-dir /path/to/xkb-build
```

The live run needs `xvfb-run` (with `xauth`), `xdotool`, the XKB X11 runtime
library (`libxkbcommon-x11-0` on Debian), and a working graphics adapter (Mesa
software Vulkan works). The driver opens a private X11 display, clicks Toggle,
waits for the first release, clicks the replacement, then sends Escape and
checks orderly shutdown. Both clicks invoke held Jac closures; Jac asserts
their captured values and exactly one release per context. The replacement
closure checks that the first context has already been released and that its
own context is still held.

To run interactively on an X11 display, add `--live` after the library path
when invoking `rune-jac-probe`, then click Toggle twice and press Escape.
The live entry point, `rune_window_run_owned`, takes ownership of both contexts
for the duration of the blocking main-thread event loop. It returns `0` on
orderly exit, `-1` on a window error or `-2` on a caught Rust panic.

For an offscreen PNG, the debug executable accepts Rune's `--snap <path>` flag.
This needs a working graphics adapter, such as Mesa's software Vulkan driver in
a VM. That is a separate test from CPU layout/input.

The fixture pins the Rune revision and all eight patch entries directly. The
0.5.8 and 0.6.0 reruns used the unmodified pinned sources; the manifest here
specifies those upstream revisions, not local path overrides. Its dev profile
disables debug info and incremental compilation to limit build storage.
