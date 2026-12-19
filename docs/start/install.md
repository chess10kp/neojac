---
description: Installing a neojac release as the app Neojac, from a setup program on Windows, a disk image on macOS and a Debian package on Linux, or as the command line alone with the installer, the installer's options, where it puts things, checking that it works, how it follows later releases, its usage statistics, and uninstalling.
keywords: installer, install.sh, uninstall, dmg, disk image, macOS app, Applications, code signing, notarized, Gatekeeper, deb, Debian package, Ubuntu, Linux app, desktop entry, apt install, dpkg, Windows app, Windows installer, neojac setup program, Neojac.exe, Start menu, Settings, Apps, quiet install, SmartScreen
---
# Install

A release of neojac is one download for your system. It is an app, Neojac, on Windows, macOS and
Linux: `neojac code` in a window of its own, with the command line in it. Where no window is
wanted (a server, CI, an agent of your own), the installer installs the command line alone.

| System | The app | The command line alone |
|---|---|---|
| Windows (x64) | [A setup program](#the-app-on-windows) | The setup program installs it |
| macOS (Apple Silicon) | [A disk image](#the-app-on-macos) | [The installer](#the-command-line-alone) |
| Linux (x86_64, arm64) | [A Debian package](#the-app-on-linux) | [The installer](#the-command-line-alone) |

The files are those of a [release](https://github.com/jaseci-labs/neojac/releases/latest).

## The app on macOS

On macOS a release is also an app: `neojac-<version>-macos-aarch64.dmg`, among the release's
files, holds `Neojac.app`. Open the image and drag the app into Applications.

- **The app is neojac, the same file.** Opened, it is the command `neojac desktop`: `neojac
  code` in a window of its own, on the project it opened last, with the other projects you have
  open beside it ([code](../toolchain/code.md#neojac-as-an-app)). It follows the releases by
  itself ([update](../toolchain/update.md#an-app)).
- **It is the command line too,** with no second copy. Link its program somewhere on `PATH`:

  ```sh
  ln -s /Applications/Neojac.app/Contents/MacOS/Neojac ~/.local/bin/neojac
  ```

  The file is the command line by any name, that link's and its own: only a launch of the app
  itself, from the Finder, the Dock or `open`, is the app. The installer below is not needed
  beside it, and puts a second neojac in place if it is run.
- **It is signed and notarized by Apple.** macOS opens it as any app it knows: the first time, it
  says the app came from the internet and asks whether to open it, once. The app carries its
  notarization with it, so that holds on a Mac that is offline too.
- It needs macOS 14 or later, on Apple Silicon.

## The app on Linux

On Linux a release is also a Debian package, for Debian, Ubuntu and what is made from them:
`neojac-<version>-linux-x86_64.deb` and `neojac-<version>-linux-aarch64.deb`, among the release's
files. Open the one for your machine with the desktop's installer of packages, or install it from
a terminal, which also brings what it depends on:

```sh
sudo apt install ./neojac-<version>-linux-x86_64.deb
```

- **Neojac is in the desktop's menu.** Opened, it is the command `neojac desktop`: `neojac code`
  in a window of its own, on the project it opened last
  ([code](../toolchain/code.md#neojac-as-an-app)). From its first start
  the menu's entry is one the app keeps for you, with your recent projects
  ([code](../toolchain/code.md#the-app-in-the-system)).
- **It is the command line too,** with no second copy: the package installs the one file as
  `/usr/lib/neojac/neojac`, which the menu's entry starts as `neojac desktop`, and
  `/usr/bin/neojac` as a link to it.
  The installer below is not needed beside it, and puts a second neojac in place if it is run.
- **It brings what its window needs:** GTK 3 and WebKitGTK 4.1
  ([webwindow](../library/webwindow.md#each-platforms-window)), which the package depends on.
- **A newer release is a newer package.** What a package installs is root's, so this neojac
  follows no releases ([update](../toolchain/update.md#an-app)): install the newer release's
  package over it, the same way.
- It is removed as any package is: `sudo apt remove neojac`.

A Linux that does not install Debian packages has the installer, and `neojac desktop` is
the same app there: its first start puts Neojac in the desktop's menu.

## The app on Windows

On Windows a release is also a setup program, `neojac-<version>-windows-x86_64-setup.exe`, among
the release's files. Run it. It installs Neojac for you, the user who runs it, and asks for no
administrator:

| What | Where |
|---|---|
| The app's folder | `%LOCALAPPDATA%\Programs\Neojac\`: `Neojac.exe`, the app; `bin\neojac.exe`, neojac itself; and `uninstall.exe` with `uninstall.json`, which remove it |
| `neojac` on your `Path` | The folder's `bin`, added to your user's `Path`: a terminal opened after it runs `neojac` |
| Neojac in the Start menu | `Neojac.lnk`, a shortcut to `Neojac.exe` |
| Neojac in Settings > Apps | With its version and publisher; **Uninstall** there removes it |
| WebView2 | The runtime the window shows its page with, installed where Windows does not have it, as for any app ([Installing a desktop app](../apps/installing.md#on-windows-a-setup-program)) |

It shows its progress and starts Neojac when it is done.

- **`Neojac.exe` is the app:** it starts `bin\neojac.exe desktop`, which is `neojac code` in a
  window of its own, on the project it opened last
  ([code](../toolchain/code.md#neojac-as-an-app)). It opens no console.
- **`bin\neojac.exe` is neojac,** the one file, and the command line.
- **The setup program and every program it installs are signed,** and Windows names their
  publisher. It may still ask before it runs one it has seen little of, as a new release is:
  choose **More info**, then **Run anyway**, once.
- **It follows the releases from its first start,** as the app does on macOS: a newer
  `bin\neojac.exe` takes the old one's place, and Settings > Apps shows the newer version
  ([update](../toolchain/update.md#an-app)). Running a newer release's setup program over it
  replaces the whole folder, once Neojac is closed.
- **It opens projects in WSL too,** with nothing installed in the distribution: the app puts
  its own release for Linux there the first time
  ([code](../toolchain/code.md#projects-in-wsl)).
- The Windows release is built on Linux and is not tested on Windows by the build that makes it.

**Installing it with no window,** from a script:

```bat
neojac-<version>-windows-x86_64-setup.exe --quiet
```

`--quiet` shows nothing and starts nothing. It ends with status 0 when Neojac is installed; 1 when
it is not, with why on its error stream, and with nothing changed; and 2 when its command line is
not `--quiet` or nothing.

**Removing it.** Uninstall Neojac in Settings > Apps, or run `uninstall.exe` in its folder,
`--quiet` for no window. It removes the folder, the shortcut, the entry in Settings, the `Path`
entry it added and Open with Neojac from a folder's menu. A program cannot remove its own file while it runs, so Windows PowerShell removes
`uninstall.exe` once it has ended. It ends with status 0 when Neojac is removed; 1 when nothing was
removed, with why; and 3 when everything is removed but `uninstall.exe`, because Windows PowerShell
could not be started to remove it. What neojac kept as it ran is
in `%APPDATA%\neojac` and `%LOCALAPPDATA%\neojac`; delete those yourself.

## The command line alone

One command installs the latest release on Linux (x86_64 or arm64) and on macOS (Apple Silicon):

```sh
curl -fsSL https://github.com/jaseci-labs/neojac/releases/latest/download/install.sh | bash
```

Then check it:

```sh
neojac --version
echo 'with entry { print("hello from neojac"); }' > hello.jac
neojac build hello.jac -o hello
./hello
```

```text
hello from neojac
```

`neojac --version` prints `neojac <version> (<platform>, <commit>)`. A neojac that was built from a checkout instead of installed from a release prints `neojac, built from source (<platform>)`.

The documentation came with it. `neojac docs` prints the map of its pages, and `neojac docs <word>` the page that defines a word, an error code or a command; see [docs and skills](../toolchain/docs.md) (`neojac docs toolchain/docs`).

## What the installer does

1. Works out the platform from `uname`: `linux-x86_64`, `linux-aarch64` or `macos-aarch64`.
2. Asks GitHub for the latest release of `jaseci-labs/neojac`, unless `--version` names one.
3. Downloads `neojac-<version>-<platform>.gz` and its `.sha256`, and stops unless the download matches the checksum. On a terminal it shows the download's progress.
4. Unpacks it as `~/.local/bin/neojac`, in place of the neojac that was there: the file is written under another name beside it and renamed, so a neojac that is running is never a file half written.
5. Removes what an older release's installer left in `~/.neojac`, when releases were unpacked archives: each version's directory and the link `current`. What is recorded of neojac's use stays.
6. Builds and runs a one-line program with the installed compiler, started by its name as you will start it, with `NEOJAC_TELEMETRY=off`: the installer's build records nothing of its use. If that fails, the installer says so and exits with status 1; the file stays where it was put.
7. Makes the installed neojac the one that follows the releases (`neojac update on`), and says so. With `--version` it turns that off instead (`neojac update off`): a release installed by its version stays at it.
8. Says that neojac collects anonymous usage statistics, and how to turn that off.
9. If `~/.local/bin` is not on `PATH`, prints the line to add to your shell's profile.

It needs `curl`, `gzip`, and `sha256sum` or `shasum`. Nothing else is installed: a release is that one file.

neojac carries its runtime, its documentation and its toolchain inside itself ([What one download contains](index.md#what-one-download-contains)). It needs no configuration file and no environment variable, and it runs from wherever the file is put.

## Later releases

A neojac installed as the latest release follows the releases. When a build, a test run, an install or `neojac dev` starts, it asks which release is the newest, at most once a day and alongside the command, which waits for nothing. It fetches a newer release, checks it against its digest and tries it, and that release takes neojac's place when a command next starts with no other running; the command says so in one line. `neojac update` does the same at once, `neojac update <version>` takes a named release and stays at it, and `neojac update off` or `NEOJAC_UPDATE=off` leaves neojac as it is. [update](../toolchain/update.md) (`neojac docs update`) has all of it.

## Usage statistics

A release of neojac counts what it is used for (which commands run, the codes of the diagnostics they report, its version and platform) and nothing a command was given: no file names, no source, no arguments. Its first run prints a notice saying so. `NEOJAC_TELEMETRY=off` or `DO_NOT_TRACK=1` keeps it off wherever it is set. [telemetry](../toolchain/telemetry.md) (`neojac docs telemetry`) lists every field of a report.

## Options

Options go after `bash -s --`:

```sh
curl -fsSL https://github.com/jaseci-labs/neojac/releases/latest/download/install.sh | bash -s -- --version 0.1.1
curl -fsSL https://github.com/jaseci-labs/neojac/releases/latest/download/install.sh | bash -s -- --uninstall
```

| Option | What it does |
|---|---|
| `--version <V>` | Install release `V` (`0.1.1` or `v0.1.1`) instead of the latest, and stay at it: that neojac does not follow the releases until `neojac update on` |
| `--uninstall` | Remove neojac (below) |
| `--help`, `-h` | Print the installer's usage |

| Environment variable | What it changes | Default |
|---|---|---|
| `NEOJAC_BIN_DIR` | Where `neojac` goes | `~/.local/bin` |
| `NEOJAC_STORE_DIR`, `XDG_CACHE_HOME` | Read by `--uninstall` alone, as neojac reads them: where the store it removes is | `neojac/` in the per-user cache directory |
| `GITHUB_TOKEN`, `GH_TOKEN` | Sent with the request for the latest release, so the request is not held to GitHub's unauthenticated rate limit | none |

neojac itself reads the two that say where its store is, and none of the others.

## Where things are

```text
~/.local/bin/neojac
```

That file is the install. Installing another version replaces it, so one version is installed at a time; `--version` puts a named release in its place, and so does `neojac update`.

Four more places are written when neojac runs, not when it is installed:

- Its store, in your per-user cache directory (`~/Library/Caches/neojac` on macOS, `$XDG_CACHE_HOME/neojac` or `~/.cache/neojac` on Linux, `%LOCALAPPDATA%\neojac` on Windows): what builds keep, what neojac fetches, and what it writes out of itself the first time a tool has to read it as a file. What nothing holds any more is taken out when a new neojac first runs, or by `neojac store collect`, and all of it is made again when it is missing. See [The store](../toolchain/store.md).
- A `.jac/` directory in each project you build or test. See [Projects](../toolchain/projects.md).
- `~/.neojac/telemetry/`, records of neojac's use. See [telemetry](../toolchain/telemetry.md#where-it-is-kept).
- `~/.neojac/update/`, which neojac follows the releases and when it last asked for the newest; and `.neojac.next` beside neojac, a release that is ready to take its place. See [update](../toolchain/update.md#where-it-is-kept).

## Uninstalling

`--uninstall` removes `$NEOJAC_BIN_DIR/neojac` with a release that is ready beside it, neojac's store and `~/.neojac`, what is recorded of neojac's use and of its updates. Of the store it removes what neojac keeps there (`content/`, `actions/`, `holders/`, `projects/`, `kept/`, `runs/`, `carried/`, `names/`, `claims/`, `user/`, `collect.lock` and `CACHEDIR.TAG`), and the directory itself when that leaves it empty: a directory `NEOJAC_STORE_DIR` names that holds other things keeps them. It leaves your projects' `.jac/` directories; delete those yourself. The app is removed as any app is, by moving `Neojac.app` to the Trash on macOS, with `sudo apt remove neojac` on Linux and in Settings > Apps on Windows; `--uninstall` removes what it kept in the store and in `~/.neojac`.

## Platforms the installer does not cover

| Platform | What to do |
|---|---|
| Windows | Each release has [the app](#the-app-on-windows), a setup program, and `neojac-<version>-windows-x86_64.exe.gz`, which unpacks to the one file `neojac.exe`; both are built on Linux and not tested on Windows by the build that makes them. The installer refuses to run under MSYS, MinGW or Cygwin and points at that download; under WSL2 it installs the Linux release |
| macOS on Intel | No release. A neojac on another platform builds programs for it: `--target macos-x86_64` |
| Anything else | The installer stops with `Unsupported operating system` or `Unsupported architecture` |

## What goes wrong

| Message | Cause |
|---|---|
| `Required command not found: curl` (or `gzip`) | Install the command and run the installer again |
| `Failed to query GitHub for the latest release.` | No connection, or the rate limit: name a version with `--version`, or set `GITHUB_TOKEN` |
| `Failed to download ...` | The release does not exist, or has no neojac for this platform |
| `Checksum verification failed.` | The download does not match the release's `.sha256`. Nothing is installed |
| `Failed to unpack ...` | The directory neojac goes in cannot be written, or the disk is full. The neojac that was there is as it was |
| `... could not compile and run a test program on this machine.` | The release was installed but cannot build a program here |

After installing, continue with [A first program](first-program.md) (`neojac docs first-program`).
