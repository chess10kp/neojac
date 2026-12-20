---
description: neojac code, a project worked on in a browser, or in a window of its own and as the app Neojac on macOS, Linux and Windows - its architecture as a picture that follows the project as it is edited, a module's code read by the language server, sessions of work with coding agents, the project's history, its repository with the pull requests, issues and workflow runs its host holds, its apps run where they can be seen, and neojac's documentation beside them, dark or light; a directory with no archwire.jac, opened as it is; the page served by another program, for someone else's browser, to one who drives and any number who watch; and a project recorded as files a page reads with no server.
keywords: code, engine, Game Studio, Perihelion, Vulkan, FrameGraph, gameview, Playtest, Greywake, workbench, viewer, desktop, neojac desktop, open projects, close a project, switch project, sidebar, welcome, --welcome, first start, no project, clone a repository, open a folder, install progress, adding an agent, docs reader, dark theme, light theme, neojac_theme, --window, Neojac.app, app.log, NEOJAC_CODE_FOR, WSL, Windows Subsystem for Linux, WSL project, Open in WSL, wsl.localhost, NEOJAC_WSL_NEOJAC, coding agent, agent session, history slider, running app, empty project, blank project, new project, make this a repository, git init, Repo view, repository view, changes, branches, pull request, review, issues, Actions, workflow run, GitHub, sign in to GitHub, device code, oauthClientId, single sign-on, SSO, publish to GitHub, hosted, token, secret, origin, CORS, watcher, driver, gateway, recording, where.json
---
# code

`neojac code` opens a project in a browser, to be worked on there: its architecture as
[`neojac arch`](arch.md) draws it, the code of what is opened, sessions of work with coding
agents, the project's history, [its repository](#the-repository) and what its host holds of it,
its apps as they run, and neojac's [documentation](#the-docs).

```sh
neojac code                          # open the project, or a directory that is to become one
neojac code platform                 # open it on one layer
neojac code --window                 # show it in a window of the app Neojac
neojac code --listen 9090            # serve it at another port
neojac code --record shop-recording  # write what the page shows as files
```

It serves a page and prints where:

```text
shop is open at http://127.0.0.1:8090/?key=5f0c2a9e41b7d3c86a1e0f9b2d4c7a35
```

The address carries the page's key, made anew each time `neojac code` starts. The page sends it
with everything it asks, and the server answers nothing a page asks without it: the page can start
an agent and run an app, so only a browser that was given its address may ask it to. The page's own
files, which say nothing of the project, are sent to whoever asks.

It serves until it is interrupted. It opens no browser: open the address in one, or have
[`neojac browse`](browse.md) do it. With `--window` the app Neojac shows the page, in
[a window of its own](#in-a-window-of-its-own): a release of neojac is
[an app](#neojac-as-an-app) too, on macOS, Linux and Windows.

## What it opens

`neojac code` is run from anywhere inside a project, or in a directory that is not one yet.

| Where it is run | What is opened |
|---|---|
| At or under a directory with an `archwire.jac` | That project, from the directory that holds the `archwire.jac` |
| Under a `jac.toml` with no `archwire.jac` | The directory that holds the `jac.toml`, with nothing drawn |
| Anywhere else | The directory it is run in, with nothing drawn |
| [Hosted](#hosted-for-someone-elses-browser), with `--secret` | The directory it is run in, and never one above it: its host says where the workspace is. With no `archwire.jac` there, nothing is drawn |

**A directory with no `archwire.jac` is opened as it is.** Nothing is written: no `jac.toml`, no
`archwire.jac`, no module. The page says there is no architecture yet, and everything else of it
works: a session with an agent, the code of a file an agent names, the history of a git
repository. `neojac code` prints so as it starts:

```text
shelf is open at http://127.0.0.1:8090/?key=5f0c2a9e41b7d3c86a1e0f9b2d4c7a35
It has no archwire.jac yet: its architecture is drawn once one is written.
```

The picture is drawn as soon as there is an `archwire.jac`, written by hand
([Projects](projects.md)) or by an agent asked for the project. An agent in such a directory is
told that it has no `archwire.jac`, and how a project is started. A repository in another
language is taken into a project by [`neojac absorb`](packages.md#taking-in-a-repository-neojac-absorb).

**A project whose wiring has errors is opened too,** with each error drawn where it is, where
[`neojac arch`](arch.md#the-whole-project-is-checked) refuses it.

**The page goes from one project to another.** The pane of sessions lists the projects that are
open, in the order they were opened: the one the page shows, with its sessions under it, and
each other as a row.

- **A project is open from when it is opened,** from a page or in
  [the app](#neojac-as-an-app), with the one the page showed then, **until it is closed** from
  its row. Which are open is kept, so the next `neojac code` and the next start of the app list
  them too.
- **A click on a row shows that project.** The arrow at its left unfolds the sessions it kept,
  and a click on one of them shows the project on that conversation, opening the session again
  if it was put away. A project some `neojac code` is serving is gone to at once. For one that
  none serves, this `neojac code` starts another there, as you would by running it in that
  directory, and the page goes to it when it is up. What it started ends with it, however it
  ends.
- **A row says what its project is doing:** `2 working` while its agents have turns running,
  `needs you` when one of them waits for your answer, and otherwise when the project was opened
  last. Unfolded, a session that is working or waiting is marked so. The page asks every four
  seconds while it is visible, and its server asks each other open project's own `neojac code`.
- **Open projects of one name say where each is,** under the name.
- **A row's button closes its project,** shown when the pointer is on the row. The project
  leaves the list, and what it kept, its sessions and its files, stays with it. Where its agents
  are at work or its app is running, the button asks first and closes at a second click.
  Closing ends the `neojac code` that was started for the project, by a page or by the app, and
  with it those agents and that app. One you started in a terminal goes on serving. The project
  the page shows is closed from another project's page.
- **Projects, at the head of the pane, opens the others:** the projects `neojac code` has opened
  on this machine that are not open, the newest first, each with where it is and the sessions it
  last kept. A click on one opens it, and a click on one of its sessions opens it on that
  conversation.
- **A directory is opened by its full path,** typed at the foot of that list: a project, or a
  directory that is none yet.
- **New project makes one,** as [`neojac create`](projects.md#making-a-project-neojac-create)
  does: you give its name and the directory it is made in, which starts as the one that holds
  this project. It is a directory of that name with one module that runs, a git repository with
  its first commit, and the page goes to it. What `neojac create` refuses is refused here in
  the same words, with nothing made: a name its app could not be run by, a directory that is a
  project already or that holds source.
- **Where git has no name and email for you on the machine, New project asks for them,** as
  the command does on a terminal. They are kept in git's settings for your account, and asked
  for once. Nothing is made until both are answered.
- **The list is neojac's own,** `projects.json` in its configuration directory: each project
  with when it was opened last and, where it is open, since when. Beside it is the address of
  each `neojac code` that is running (`code/`), which only you can read: an address carries its
  page's key. A hosted workspace is one project, and lists none, and makes none.

**A project in no git repository is said so,** at the foot of the pane of sessions: a session's
checkpoints, and Undo with them, are kept in the project's repository
([W2083](../reference/diagnostics/w00-w20.md#w2083)). **Make this a repository** there runs
`neojac git init` in the project and adds what a build writes (`.jac/`, `dist/`) to its
`.gitignore`. It makes no commit: what the first commit holds is yours to say. Opening a
directory still writes nothing; this is written when you ask for it.

## The welcome: no project

`neojac code --welcome` opens no project. Its page is the welcome: where a project is made,
opened or cloned, with the projects opened before, the agents and the documentation. It is what
[the app](#neojac-as-an-app) shows when it has no project to open.

```sh
neojac code --welcome                # the welcome, in a browser
neojac code --welcome --window       # in a window of the app's
```

- **It reads no directory and writes nothing where it is run.** It is served from a directory of
  neojac's own, `welcome/` in its configuration directory, which is where an agent it checks is
  started. It prints `The welcome is open at <address>`.
- **Recent lists the projects opened before,** the newest first, each with where it is and the
  sessions it last kept. A click on a project opens it, and a click on a session opens it on that
  conversation, as [the page's list of projects](#what-it-opens) does.
- **New project makes one,** by the same dialog, which starts in the directory that holds the
  project opened last, or in your home directory where there is none.
- **A directory a field asks for is chosen with the desktop's own chooser** in a window of the
  app's: **Browse...** beside the field, in the dialog that makes a project and beside the
  directory a repository is cloned into. The chooser opens in the directory the field names, or
  the nearest above it that exists, and what is chosen is written in the field. In a browser
  there is no chooser, and the directory is typed.
- **A folder is opened** by the desktop's own chooser in a window of the app's (**Open a
  folder**), and by its full path in a browser. A folder that is no project yet is opened as one
  that is to become one.
- **Clone a repository takes its address and the directory it is cloned into.** It is cloned by
  the git inside neojac, as `neojac git clone <address>` run in that directory does, under the
  name git gives it, and what was cloned is opened. While it is cloned the welcome says how far
  it is, as git does (`Receiving objects: 45% (450/1000)`). What git refuses is said in git's
  words, and nothing is asked for on a terminal: a repository that needs a password is one git
  cannot read here.
- **Agents lists installed agents and their sign-in status.** The agent in use is checked when
  the welcome opens. **Agents...** opens the same sheet a project's page has
  ([Working with an agent](#working-with-an-agent)): it adds an agent, Claude, Codex and
  Antigravity first and the registry's others below, signs one in, and sets its variables, with
  no project open.
- **Documentation opens [the docs](#the-docs)** over the welcome, which is there again when the
  reader is closed.
- **On Windows it offers the projects in each WSL distribution,** in a window of the app's:
  **Projects in Ubuntu (WSL)...** shows that distribution's own welcome
  ([Projects in WSL](#projects-in-wsl)).
- **It answers nothing of a project.** The picture, the code, the sessions, the language server
  and the App card are a project's, and the welcome's server refuses each in one sentence: `No
  project is open here: the welcome lists the projects, makes and opens them, reads the
  documentation and answers for the agents.` Of the [turns protocol](turns.md) it answers
  `initialize`, whose `project` is `null`, and the `agents/` methods.
- **`--welcome` goes with `--listen` and `--window` alone.** With a layer or a module, a view, a
  revision, `--diff`, `--record`, `--page`, `--secret` or `--address` it is refused: `--welcome
  opens no project: it goes with --listen and --window alone`.

A project opened from the welcome takes the welcome's place: in the tab of a browser, and in
the window of the app's.

## In a window of its own

`neojac code --window` asks the app Neojac to show the project in a window of the desktop's own
web view ([`webwindow`](../library/webwindow.md)) in place of a browser, and ends. The window is
the app's: it stays when the terminal is closed.

```sh
neojac code --window                 # the project, in a window
neojac code --window core.clock      # on one module
neojac code --window --diff          # on what the branch changed
```

- **It starts the app where none is running,** as itself by its command
  [`neojac desktop`](#neojac-as-an-app), and hands it the project. It prints what was opened,
  `<project> is open at <address>`, with `A window of Neojac's shows it.`, and ends with status
  0. A browser given the address shows the same page.
- **The app shows the project in its window in front,** which goes to it from the project it
  showed; that one stays open, in [the pane of sessions](#what-it-opens). The app makes a window
  where it has none.
- **A project the app shows already is brought forward:** `The window of Neojac's that shows it
  is brought forward.` No second window and no second server is made for it.
- **A project that is served already is shown as it is.** Where a `neojac code` in a terminal
  serves the project and nothing but `--window` is asked for, the window opens on that one's
  page, and the command says `A neojac code serves this project already, at <address>: the
  window shows that one.` Closing the window then leaves that server serving.
- **It takes what says where the page opens** (a layer or a module, `--view`, `--profile`,
  `--diff`, `--base`, `--at`) and `--listen`: a server of its own for what was asked, shown in
  the app's window. With `--secret`, `--address`, `--record` or `--page` it is refused: `--window
  shows the page on this machine: it goes with no --secret, --address, --record or --page`.
- **What cannot be shown is said in the terminal,** as `neojac code` says it, with status 1: a
  word that names no layer and no module, and `code: the window cannot be shown:` with the
  reason where there is no display.

### neojac as an app

A release is also an app: `Neojac.app` on macOS
([Install](../start/install.md#the-app-on-macos)), Neojac in the desktop's menu on Linux,
which a Debian package installs ([Install](../start/install.md#the-app-on-linux)), and
`Neojac.exe` on Windows, which a setup program installs
([Install](../start/install.md#the-app-on-windows)). The app is
neojac itself, the same file, run as its command `neojac desktop`.

```text
neojac desktop [<directory>]...
```

- **What a desktop starts for the app runs that command.** The menu's entry on Linux runs
  `neojac desktop`, and `Neojac.exe` on Windows starts `bin\neojac.exe desktop`. macOS starts a
  bundle's program with no arguments, so `Neojac.app` says it in its `Info.plist`
  (`LSEnvironment`, [`NEOJAC_DESKTOP`](../reference/environment.md#set-by-neojac-for-what-it-runs)),
  and neojac takes the variable out of its environment as it starts. A terminal runs the
  command as it runs any other.
- **A file's name says nothing of what neojac is.** The program in `Neojac.app` is named
  `Neojac`, and is the command line by that name as by any other: run in a terminal, through a
  link, or by a part of neojac that starts its own file again, as Clang's driver does to
  assemble, it does what its arguments say.
- **With no directory it opens the project opened last,** by the app or by `neojac code`. Where
  none has been opened yet, and where the one opened last is no longer there, it shows
  [the welcome](#the-welcome-no-project). A project that cannot be opened is said at the top of
  the welcome.
- **A directory it is given is opened** as a project, and a file names the directory it is in:
  a folder opened with Neojac from a file manager, and one dropped on the app's icon. An option
  is refused, as a command refuses one it has not.
- **A window shows one of the open projects at a time.** [The pane of
  sessions](#what-it-opens) lists them, and a click there takes the window from one to another.
  A project that is opened, from a page, from a menu, by a folder dropped on a window, by
  `neojac code --window` or by a second start, is shown in the window that asked for it, or in
  the window in front where none did. The window goes to it, and the project it showed stays
  open. A window is made where the app has none, and by **File > New Window**. A file that is
  dropped opens the folder it is in.
- **Each open project has a `neojac code` of its own,** which the app starts when the project
  is opened, or first shown after the app starts, and ends when the project is closed and no
  window shows it. It runs whether a window shows the project or not: an agent goes on working
  in a project you are not looking at, and the project's row says so.
- **A project whose `neojac code` stops takes no window with it.** The window goes to another
  open project, or to the welcome, which says `neojac code stopped in <project>.`
- **One Neojac runs for a user.** A second start, and `neojac code --window`, find the one that
  is running, hand it what they were asked to open and end; the one that is running shows it in
  its window in front, or brings forward the window that shows it already. A start with nothing
  to open brings the app forward.
- **A Neojac whose windows a tool shows is one of its own.** Started where `JAC_DEV_FRAMED`
  names a tool ([A program's windows](#a-programs-windows)), as the App card starts it, it
  neither finds the Neojac that runs for you nor is found by it: its windows are that tool's
  to draw, and it ends when the tool does.
- **The welcome is shown where a window has no project to show,** on a `neojac code --welcome`
  the app starts for it. A project opened from it takes its place in the window, and **File >
  Welcome** shows it there again.
- **Closing the last window** ends the app unless you choose **Keep running** during a turn.
  The app remembers open projects for the next launch.
- **It takes the environment of your shell.** An app the Finder or a desktop's menu starts has
  none of what a terminal's shell sets: `PATH` for one, by which an agent finds `git`, `node` and its own tools.
  The app starts your shell as a terminal does (a login, interactive one), takes the environment
  it ends up with, and runs its servers, its agents, its builds and its apps with that.
- **`neojac` is on that `PATH`.** Where your shell finds no `neojac`, the app adds its own to the
  end of `PATH`, by a link in neojac's store, so that an agent that runs `neojac check` or
  `neojac build` runs the app's program. A `neojac` your shell does find is left the one it finds.
- **What it and its servers say is kept** in `app.log` in neojac's configuration directory,
  written anew each time the app starts. A project that cannot be opened is said in the window
  it was asked from.
- **On Windows `Neojac.exe` is a program of its own,** which starts `bin\neojac.exe desktop`,
  the one file, with no console window: Windows opens a console for a console program, which a command
  line must be. Its shortcut in the Start menu is the one setup writes. The `PATH` the app adds
  is its `bin`.
- **The command line is the same file.** A link to the app's program, somewhere on `PATH`, is
  the command line with no second copy of neojac
  ([Install](../start/install.md#the-app-on-macos)); the Linux package installs that link, as
  `/usr/bin/neojac`, and on Windows it is `bin\neojac.exe`.

### The app's bar and menus

A window of the app's has no title bar of the platform's: the page's own bar is the window's,
in the page's theme, dark or light ([webwindow](../library/webwindow.md#a-bar-the-page-draws)).

- **On Windows and Linux the bar holds the menus,** after the app's mark, and at its right the
  buttons that minimize, maximize and close the window. The window is moved by the bar, and a
  double click on it maximizes the window or puts it back.
- **In a narrow window the search box lies under the bar's row,** across the window, so the
  menus, the workspace buttons, and the window's buttons stay where they are
  pressed.
- **The menus are opened by a click, by Alt with a menu's first letter, and by F10;** on
  Windows by Alt alone too. The arrow keys go from one menu and one item to the next, Enter
  chooses, and Escape closes.
- **On macOS the menus are at the top of the screen,** and the window's close, minimize and
  zoom buttons stay where they are, over the left of the bar.

`Ctrl` below is `Cmd` on macOS.

| Menu | Item | What it does |
|---|---|---|
| File | New Project... (`Ctrl+N`) | The page's dialog that makes a project ([above](#what-it-opens)), which this window then shows |
| | Open... (`Ctrl+O`) | The desktop's folder chooser; this window shows the folder chosen |
| | Open Recent | The projects opened last, each by its name and its path; this window shows the one chosen |
| | Open in WSL | On Windows, where there is a WSL distribution: each one by its name, with a check on the one this window is in; this window shows the welcome of the one chosen ([Projects in WSL](#projects-in-wsl)) |
| | Welcome | [The welcome](#the-welcome-no-project), in this window: Windows' own, from a distribution's too. Off where the window shows it |
| | New Window (`Ctrl+Shift+N`) | Another window on this window's project: two views of it, two of its sessions, or, once one of them goes to another project, two projects side by side. Off where the window shows the welcome |
| | Close Window (`Ctrl+W`) | Closes the window |
| Edit | | Undo, Redo, Cut, Copy, Paste, Select All, in the page |
| View | Layers, Spaces | The picture the page shows, with a check on the one shown. Off where the window shows the welcome, which has no picture |
| | Light Theme | The page's theme, checked when it is the light one |
| | Reload, Actual Size, Zoom In, Zoom Out, Full Screen | The window's own ([webwindow](../library/webwindow.md#menus)) |
| Window | Minimize, Maximize | The window's own |
| | each window | By the name of the project it shows, with a check on this one; choosing one brings it forward. macOS lists them itself |
| Help | Documentation (`F1`) | The page's reader of the documentation |
| | Check for Updates... | Runs `neojac update` and says its first line at the top of the window |
| | About Neojac | The app's name and version. On macOS it is in the app's own menu |

A project opened from the page (its list of projects, or the dialog that makes one) is shown in
the window it was asked in as well, and the project the window showed stays open in the pane of
sessions.

### Closing a window, and a release that is ready

- **Closing a window ends nothing while another is open.** The projects stay open, each with its
  `neojac code`, and their agents go on working.
- **Closing the last window while a turn is running** offers **Keep running**,
  **Stop and close** and **Cancel**. Keep running closes the window and leaves the
  project servers and their agents running. Open the desktop again to return to an
  active conversation, including any question or permission request waiting for you.
  Once all turns finish, the app exits if no window is open. Stop and close ends the
  turns, project shells and any app running in a project’s App card. Cancel leaves
  the window open.
  A project server started separately from a terminal keeps its own lifetime.
- **A release that is ready is said at the top of every window:** `Neojac <version> is ready.
  Restart to use it: it takes over when no other neojac command is running.`, with **Restart**.
  The app looks for one as it starts and once a day while it runs ([update](update.md#an-app)).
- **Restart** closes the app's windows, ends its servers and starts the app again on the
  projects the windows showed, the one in front last, so its window shows that one; the release
  takes over as that start begins. Where a turn, project shell or app is running it
  asks first, as closing does. Where another neojac command is still running, the app comes
  back as it was and the line stays: the release takes over once none is.

### The app in the system

A release of the app tells the system of itself as it starts, and again whenever what it told
has changed: where its program is now, so that an app whose folder has moved is found where it
is, and the projects it opened last. A neojac built from source tells nothing.

- **On Linux it writes its own entry for the desktop's menu,** `dev.neojac.app.desktop` under
  `$XDG_DATA_HOME/applications` (`~/.local/share/applications`), with its icon under
  `icons/hicolor` beside it. So Neojac is in the menu however it was installed, by a package or
  as the one file. The entry stands over the one a package installed, and names its program
  as `TryExec` too, so that a menu leaves it out once the program is gone.
- **Its recent projects are the entry's actions,** which a launcher shows for the app's icon:
  each by its name and its path, shown in the app's window when chosen.
- **A folder given to it is opened:** the entry runs `neojac desktop` with the folders it is
  given, so one dropped on the app's icon where a launcher allows it, and one opened with
  Neojac, is opened and shown.
- **A file manager offers Neojac for a folder** (Open With) where the desktop names what opens
  folders by default: a `mimeapps.list`, the desktop's own or yours, that gives `inode/directory`
  an application that is installed. Only then does the entry say it opens folders, and the
  desktop's index of what opens what is made again with `update-desktop-database`, where that
  is installed. A user's entry comes before the system's in the order a desktop falls back on,
  so where no default is named, an app that says it opens folders becomes what opens them:
  there Neojac leaves folders to your file manager.
- **On Windows it adds Open with Neojac to a folder's menu in Explorer,** and to the menu of a
  folder's background, for you alone (`HKCU\Software\Classes\Directory`). What opens a folder
  by default is left as it is. The app's uninstaller removes it
  ([Install](../start/install.md#the-app-on-windows)). A folder dropped on `Neojac.exe` is
  opened.
- **On Windows its recent projects are in its jump list,** under Recent: the menu of its button
  in the taskbar, and of its entry in Start. One you take out of the list stays out, and where
  you have turned recently opened items off Windows shows none.
- **On macOS the app says it opens folders,** as one of the apps that can and never as the one
  that does by default: the Finder offers Neojac under Open With for a folder, and a folder
  dropped on the app's icon in the Dock is opened. Its recent projects are in the menu of its
  icon in the Dock, and under Recent Items in the Apple menu.

### Projects in WSL

On Windows the app opens, makes and clones projects in the Linux distributions of the Windows
Subsystem for Linux, as it does projects on Windows itself. There is nothing to install in a
distribution first.

- **The app finds the distributions** registered for you: the WSL 2 ones that are installed,
  the default one first. Docker Desktop's own are left out. Where there is none, nothing of
  this is shown.
- **The welcome offers each one:** **Projects in Ubuntu (WSL)...** takes the window to that
  distribution's own welcome, which lists the projects opened there, makes one, clones one and
  opens a folder, all by Linux's paths. **Projects on Windows...** there goes back. **File >
  Open in WSL** does the same from any page.
- **A project in a distribution is served by a neojac in the distribution:** a `neojac code`
  of Linux's, which the app starts there with `wsl.exe`. Its builds, its git, its agents and
  its language server are Linux's, with the tools the distribution has, on Linux's own file
  system: none of them reads the project through `\\wsl.localhost`. The window shows that
  server's page, at an address on `127.0.0.1` that WSL forwards.
- **A folder in a distribution is such a project however it is opened:**
  `\\wsl.localhost\Ubuntu\home\you\proj`, or the same under `\\wsl$`, chosen with **File >
  Open...**, opened with Neojac from Explorer, given to `neojac desktop`, or clicked under
  Recent, where Windows' welcome lists it beside the projects on Windows.
- **The app puts its own release for Linux into the distribution,** the first time a project
  or the welcome of that distribution is opened, and again once the app is a newer release.
  It is the app's own version, so the two are never different releases. The app fetches
  `neojac-<version>-linux-<machine>.gz` from its release, checks it against the release's
  `.sha256`, and writes it to `~/.local/share/neojac/app/<version>/neojac` in the distribution
  (under `$XDG_DATA_HOME` where that is set), taking away the version it put there before.
- **Every window says how far that is,** under its bar, with a bar that fills: `Starting
  Ubuntu...`, `Fetching neojac <version> for Ubuntu: 120.0 of 310.4 MB`, then `Putting neojac
  <version> into Ubuntu: ...`. It is fetched in parts, each tried again where the connection
  fails, and kept in [the store](store.md) on Windows, so a second distribution, or the same
  one again, is given it without a second fetch.
- **A project in a distribution is opened while you go on.** What asked for it is answered at
  once, and the window goes to the project when its server is up; `neojac code --window` run in
  such a folder prints `Neojac is opening it, in a distribution of the Windows Subsystem for
  Linux.` and ends.
- **Nothing is needed in the distribution but its shell,** with `cat`, `chmod`, `mv` and `wc`:
  no `curl`, and no neojac of its own. A neojac you installed there is neither used nor
  changed, and the app's is on no `PATH`.
- **What cannot be done is said under the window's bar,** and nothing is started: a folder
  that is not there, a distribution on a machine neojac has no Linux release for, one that
  cannot run the release (`Alpine cannot run neojac <version>: ...`, as a distribution built on
  musl cannot), a release that cannot be fetched.
- **Windows' welcome makes and clones on Windows.** A directory of a distribution named there
  is refused, with where to do it: `<directory> is in Ubuntu, a distribution of the Windows
  Subsystem for Linux: a project is made or cloned there from Ubuntu's own welcome, which File
  > Open in WSL shows.`
- **A folder chosen from a distribution's page is one of that distribution.** The chooser is
  Windows' own, opened on the distribution's files, and what is chosen is told to the page as
  Linux names it. A folder of Windows, or of another distribution, is refused: `<folder> is not
  in Ubuntu: what Ubuntu's page asks for is a folder of Ubuntu's.`
- **The App card waits for Windows to reach the preview port.** A server can be ready inside
  the distribution before Windows forwards its port. The card uses `localhost` so a preview
  forwarded over either IPv4 or IPv6 can open, including Expo's web preview.
- **The servers in a distribution end with the app,** as its others do, and a distribution's
  welcome ends when no window shows it.
- **A Neojac built from source has no release to fetch,** and says so.
  [`NEOJAC_WSL_NEOJAC`](../reference/environment.md#read-by-neojac) names a neojac in the
  distribution for it to start instead.

### What the app keeps

In neojac's configuration directory, beside the list of projects:

| File | What it is |
|---|---|
| `app.lock` | A lock the app holds for as long as it runs, by which a second start knows one is running. It ends with the app however the app ended |
| `app.json` | Where the app that is running is asked: an address on this machine and a key made at its start, readable by you alone |
| `app.log` | What the app and its servers printed, of the app's last run |
| `welcome/` | The directory [the welcome](#the-welcome-no-project) is served from. neojac keeps nothing in it |

A Neojac whose windows a tool shows keeps its own three, named for the tool (`app-<port>.lock`,
`.json`, `.log`), and takes them away as it ends. What one that was ended before it could left
there, the next Neojac to start takes away.

A `neojac code` the app starts in a WSL distribution ([Projects in WSL](#projects-in-wsl)) reads
no `app.json`, which is Windows': it is started with pipes for its standard input and output
([`NEOJAC_CODE_FOR=pipe`](../reference/environment.md#set-by-neojac-for-what-it-runs)), says on
them what it serves, asks the app through them what any server asks it, and ends when they
close. The app's key never enters the distribution.

A page in a window carries its window's name in its address (`window=`), beside the key. What
it asks of its window (that it close, that the app restart, what its menus should check) it
asks its own server, as it asks everything ([`window_told`](#what-the-page-asks)), and the server
asks the app by the key in `app.json`. With what its menus should check it says which project it
shows and whether its window has the focus: that is how the app knows the window in front, and
how a window that was told where to go before its page had loaded is told again (`goes`). A
project the page opens or closes it asks of its server the same way
([`projects_told`](#what-the-page-asks)), which asks the app to show it in that window, or tells
it the project is closed. The welcome asks the same way for the desktop's folder
chooser, whose folder the app then opens, and a field with **Browse...** for the chooser opened
on the directory it names, whose folder the app tells the page (`picked`). What the page says
to the window itself (an item chosen from the bar's menus, a button of the bar, that the bar is
dragged) it says to the web view, and no server hears it. The app tells a page what a menu's item chose by the
`webwindow` event
([webwindow](../library/webwindow.md#menus)). A page in a browser carries no window's
name and hears none of it.

## What it takes

```text
neojac code [<layer> | <module>] [--listen <address | port>]
neojac code --window [<layer> | <module>]
neojac code --welcome [--window] [--listen <address | port>]
neojac code --view spaces [--profile <profile>]
neojac code [<layer> | <module>] --diff [--base <revision>]
neojac code [<layer> | <module>] --at <revision> [--diff]
neojac code --secret <file> --workspace <name> [--origin <origin>]... [--address <address>]
neojac code [--app-listen <address | port>] [--app-address <address>]
neojac code --record <directory> [--at <revision>]
neojac code --page <directory>
```

| Argument | The page opens on |
|---|---|
| none | The project's layers |
| a layer's name | That layer, opened |
| a module's name, as wires write it (`core.clock`) | That module, with its code |
| `--view spaces` | The spaces, as the unnamed `graph spaces` block arranges them |
| `--profile <name>` | The spaces, as that profile does |
| `--diff` | [What has changed](arch.md#what-has-changed---diff) since the branch left the main branch, marked |
| `--base <revision>` | What changed, and the steps of the history, counted from that revision |
| `--at <revision>` | The project as it stood at that revision |

`--listen <address | port>` says where the page is served (`127.0.0.1:8090` when not given; port 0
is any free port). A port alone is that port at `127.0.0.1`: `--listen 9090`. An address is a host
and a port, `0.0.0.0:9090`. Anything else is refused (`--listen takes an address and a port, as
127.0.0.1:8090, or a port alone, not localhost`), and so is a port past 65535. There is no `--port`
and no `--host`: either is answered with `--listen`.

`--window` shows the page in [a window of its own](#in-a-window-of-its-own), and `--welcome`
opens [the welcome](#the-welcome-no-project) and no project.

`--secret`, `--workspace`, `--origin`, `--address`, `--app-listen` and `--app-address` are for
[running it for someone else's browser](#hosted-for-someone-elses-browser), `--page` for
[its host's page](#the-page-apart-from-its-server), and `--record` for
[a recording](#a-recording-a-project-with-no-server).

## The picture and the code

- **Click a box to select it.** The diagram highlights its direct dependencies and the boxes
  that depend on it. Select a layer to read its description or a module to see its source.
  Click another box to switch selections. Click the background or press Escape to clear the
  highlights and close the source. The URL records the selection (`chosen=layer%3Acore`).
  - **A double click on a layer or a module opens it:** the picture becomes the picture of what
    it holds. The line of crumbs at the top left of the picture, under its bar, says where it is,
    and each part of that line goes back.
  - **From the keyboard,** Enter on a box opens it, or chooses it where it does not open, and
    Space chooses it.
- **The picture's bar**, above the crumbs, holds what the picture shows: **Layers** and
  **Spaces**, the profile and **Changes**. Layer details sit inside the canvas.
- **The picture is a canvas.** A drag moves it, and so do the wheel and two fingers on a trackpad;
  a pinch, or the wheel with Ctrl or Cmd held, zooms where the pointer is. At the lower right,
  `−` and `+` zoom, the percentage fits the picture so that it reads (a tall one to its width),
  and the frame beside it shows the whole picture however small. A double click on the background
  fits it again. Until it is moved by hand, the picture stays fitted as the window, the panels
  around it and the cards on it change.
- **One picture becomes the next.** A box that is in both moves to its new place and takes its
  new size and colors, a line that still joins the same two boxes is routed anew as they move,
  what is gone fades and what is new comes in last. A layer opened grows out of its box, and
  going back folds it into that box again. A browser that asks for reduced motion is shown each
  picture at once.
- **A legend at the lower left says what the picture's marks mean:** the bar at a box's edge
  that tells a layer from a module, a space or an app, a dashed box, a box across the width, the
  chevron of a box that opens, a solid arrow and a dotted one, lines that join, the words beside
  an arrow, the colors of what has changed and what a change does not reach, and the outlines of
  the box whose code is shown and of where an agent is. It lists only the marks the picture shown
  has, each drawn as the picture draws it, so it changes with the picture. The list starts folded to keep the diagram clear.
  Click **Legend** to open or close it. The page remembers your choice.
- **Hover over an arrow** to see which box imports names from the other, how many names
  it imports and which rules allow the import. Thicker arrows carry more distinct names.
  Click the arrow to list the names and read the rules. A shared line lists imports for
  all its branches. Press Escape or click elsewhere to dismiss the list.
  - **Click an imported name** to open its declaration in the source panel without
    leaving the diagram. If the project has no declaration for the name, as with an
    external package, the panel opens the line that imports it.
- **Find** looks up a layer, a module or a wired name as it is typed (`/` goes to it). A layer or
  a module is opened; a name opens the module that provides it, with its code at the name's
  declaration.
- **Layers and Spaces** switch the view, in a project of more than one space, and a project
  with profiles has a list of them.
- **Layer summaries** appear in the diagram. Hover over a layer or focus it with the
  keyboard to see its contents.
- **A layer opened says what it is for**: where it has a docstring, a card holds its name, its
  summary and the rest of the docstring as Markdown, which **Less** folds and **More** opens
  again. A layer that is chosen takes the card's place until nothing is chosen.
- **Changes** always carries the lines added and removed since the revision it compares with,
  whatever is shown. Pressed, it marks [what has changed](arch.md#what-has-changed---diff) on the
  picture. Hover over **Changes** to see the comparison point and file count. The code pane
  shows the changes for the open module, layer or project.
  - **The code is a diff:** the lines added in green, the lines removed in red where they stood,
    and the unchanged code between changes folded to a line that a click opens (**Whole file**
    shows it all).
  - **The arrows above the code** (`p` and `n`) step through every change of what is open, on from one
    file to the next; `[` and `]` step by file, and a list names the files by module. A module's
    files come before those of the modules that take from it, so a change is read before what
    depends on it. The count says where that is: `37 of 102 · file 3 of 9`.
  - **The picture says what is being read:** the box that holds the file shown is outlined, and
    opening a layer or a module in the picture narrows the code to its changes.
  - The card of an arrow lists the names it gained and lost, and a click on an arrow that is new
    or changed shows its wire in `archwire.jac`.

  `neojac code --diff` opens the page with it on.
- **Select or open a module to read its source.** Drag the left edge of the source panel to
  resize it. Use the diagonal arrows beside `×` to expand the file across the diagram.
  Click them again to restore the same file beside the diagram. The conversation stays in place.
  On narrow screens the panel opens below the diagram. Click `×` to close it and
  clear the selection. The panel stays closed when the diagram refreshes. Select a module
  to reopen it. The browser’s Back button returns to the previous view.
- **A name in the code is what the language server says of it.** Resting on a name shows what it
  is. A click marks its other uses in the file; a click with Ctrl or Cmd held, or a double click, goes to its
  definition, and from there to its declaration: on a function whose body is in an impl annex, it
  goes back and forth between the declaration and the impl. The list at the right of the file's
  name is its outline: what the file declares. Names are colored by what they are, and a diagnostic is underlined where it is. The code's text is selected by a drag and copied as any text is, without
  its line numbers, and the click that ends a drag marks nothing.
- **The page follows the project.** It asks the server each second whether a file it read has
  changed, and the server reads the project again when one has.
- **A wiring error is drawn where it is.** `neojac code` does not refuse a project with errors: it
  draws the wire or the box in red. `neojac check` prints each error with its code and its place.
- **The page loads nothing from anywhere else.** Its code is a Jac program, compiled for the
  browser when neojac is built, and it is served from the same address as the picture, or by
  [its host](#hosted-for-someone-elses-browser).

The code view is a client of [the language server](lsp.md): `neojac code` starts a `neojac lsp` of
its own the first time code is shown, and relays between it and the page. So what a name is said
to be is what an editor is told, and the first answer about a file waits for its program to be
checked, which the code view says while it lasts (`checking main.jac...`). Opening a file
starts document analysis. The first **Find references** request starts indexing the
project's other programs. Other languages have syntax highlighting without Jac language
services. Only files of the project and of neojac's runtime are shown.

## Workspaces

The pressed button on the right of the top bar shows which workspace is open.

| Button | Shows |
|---|---|
| **Code** | The picture with its code, and one session's conversation beside it. It is what the page opens on |
| **Studio** | [Game Studio](#game-studio), when turned on in Settings |
| **Swarm** | [The swarm](#the-swarm): the sessions' conversations side by side, in place of both |
| **Repo** | [The repository](#the-repository): its changes, files, history and branches, and its host's pull requests, issues and runs, in place of both |
| **Docs** | [The docs](#the-docs), in place of the picture |

## Game Studio

Choose **Settings → Workspaces → Game Studio**. **Studio** appears beside **Code**.
To start here each time, choose **Studio** in **Open projects in**. Switching
Game Studio off returns that choice to Code. Opening Studio leaves the decision to run
a project to you.

For a native scene, open `examples/perihelion` and choose **Studio → Run**.
Select **Orbit** in the outliner to inspect the compute dispatch. **Accretion disk**
reads the same storage binding to draw the particles. **World** shows the latest
GPU time for each pass. **Builds** includes frame history and the driver number.
Choose **Polar** to look down on the disk. In **Playtest**, pause and step once
to advance the orbits by 1/60 second. This scene has no recorded timeline.

Open `examples/greywake` from a checkout and choose **Studio → Run**. It needs WebGL 2 and WebAssembly.
Wait for **North Reach** to appear. The player steers a launch through three buoys to
the harbor. The same running app stays open across all six screens.

| Screen | What to try |
|---|---|
| World | Drag to orbit, scroll to zoom and click to pick. Choose a camera, show bounds or wireframe, save a view, or use **Frame** and **Isolate** on the selection. **Lock** keeps its details visible while you pick another object. |
| Assets | Check mesh triangle counts, buffer sizes, surface properties and shared colors. Search project files and preview an image, audio clip or video the browser supports, up to 12 MiB. **Open file** takes you to Repo. |
| Gameplay | Select a checkpoint, see the next objective, or click a crossing time to rewind. **Open rules** shows the source. |
| Sequence | Play the camera move, scrub to a tick or step one frame. Select a track to inspect its subject. Choose Wingbeat to watch joint angles change. |
| Playtest | Use **Play** and steer with WASD or the arrow keys. **Harbor approach** runs the pilot from the start. Replay a run or step through its inputs. Playing manually after rewinding replaces the rest of that run. |
| Builds | Read local build status, draw counts and sampled frame intervals. The 95th percentile and the graph use elapsed time between animation frames, including browser scheduling. The budget comes from the game's tick rate. Games with GPU timing support also report the 95th percentile of GPU render times. Open **CI runs** for the repository's workflow results. |

In Greywake, use **Physics** to see the collision shapes or **Streaming** to
inspect terrain resolution as the camera moves. **Builds** lists the active
bodies, terrain cells and replay checkpoints. Hold **W** from the start to hit
the cargo. Click the contact time in Playtest to inspect the collision.
Choose **Multiplayer** to host or join a local race. While the server controls
the clock, you can inspect and capture. Leave the race to replay the take
with the other boats.

**Capture** keeps a take in this project page. Select it and click the image to mark a
point. **Ask agent** or **Report moment** prepares an editable session draft with the
frame, its selection, source, camera, events and measurements. A playtest report includes
input changes through that tick. **New session** starts a separate conversation. Check
the draft and send it when ready. Use **Swarm** to follow several sessions. Moving the
camera yourself or choosing a control pauses automatic guidance for the current turn.

Studio keeps the last eight takes in memory. Export a take before closing the page.
Its JSON includes the image, scene data and recorded inputs. For an isolated change,
use **Worktree** in a Git project, run the same game there and **Import take**. Choose
**Compare with current** to replay the saved inputs at the original tick, camera and
resolution. Drag the split across the two images. Choose **Request changes** to draft a message with both images, or **Keep
proposal** to save the reproduced frame as a new local take when the game
supports it. Keeping a take leaves files and branches unchanged.
Use **Changes** to review the files. Removing a take only removes its local snapshot.

### Connecting a native viewport

`engine.studio.Inspector(width, height, title)` opens a Vulkan window. Its
`gpu` field is the frame graph. Give `Inspector.poll` the elapsed seconds,
a callback returning a scene snapshot and a callback handling an operation
and its argument. Call it on the window thread, once per frame after
`gpu.poll()`. Leave the loop if either returns false. Close the inspector
and the graph when the loop ends.

A Studio launch connects the game over the app's local window channel. The desktop
can embed the surface on X11 and Win32. A browser uses a separate native window
on the machine running the game. Vulkan draws directly into the game surface.
The viewer asks for serializable state and sends commands through the channel.
Keep snapshots compact. Use `Inspector.pipeline` to expose a pass and its
reflected bindings. The inspector adds frame and pass statistics. The device
allocation count covers memory allocated by the graph, including transfer
buffers. Driver and swapchain allocations are outside that count.

See [Perihelion](https://github.com/jaseci-labs/neojac/blob/main/examples/perihelion/README.md) for the native controls
and shader interface.

### Connecting a game

The app card runs ordinary apps too. Inspection needs a browser game that publishes
its scene. The `gameview` library in `libraries/gameview` connects a game to the page
that launched it. Add the library as a [path package](packages.md#jac-packages).
See `examples/greywake/main.jac` and its implementation for the complete connection.

1. Import `GameView` from `gameview`, construct it with `browser=window`, the
   parent's `origin` from the referrer (empty when unavailable) and `describe`
   and `command` callbacks. Retain the instance and call `listen()` once. Call `publish()` after
   local selection changes. The viewer also polls while visible.
2. Return plain, serializable values from `describe`. Include the game and world names,
   items with stable ids, the selection, cameras, layers, supported commands, simulation
   tick and rate, sequence length and tracks, events, objectives and frame statistics.
   Keep asset paths relative to the project. Expose only data intended for inspection.
3. Handle the advertised operations in `command`. Validate the arguments in the game.
   Capture a JPEG and the input log only on request. For comparison, render from the
   supplied take and restore the live state. The host checks the source window,
   origin, channel and message order. It matches a capture to the request that asked for it.

An agent can use the viewer's `discover` and `observe` operations to read the available
controls and `studio.snapshot`. With Follow enabled, `studio.screen` changes screens,
`studio.inspect` selects or frames an object, changes camera or runs a scenario, and
`studio.seek` positions the simulation or sequence. The raw image and input log stay
out of the observation.

## Project terminals

In **Code**, choose **Toggle terminal** next to the image button in the prompt, or
press **Ctrl + backtick**. The first time you open it, a shell starts in the
project directory. The panel slides up under the prompt and leaves the architecture
in view. Press the shortcut again to hide it and return to the prompt.

- **+** opens another shell. Each tab keeps its own working directory and history.
  **Hide terminal** leaves the shells running. The **×** on a tab ends that shell.
- Drag the divider or focus it and press the up and down arrows to change the height.
  **Maximize terminal** fills the conversation column. **Restore terminal** brings
  the prompt back.
- Select terminal text and choose **Add to prompt** to put it in the current draft.
  Check it for secrets before you send it. The terminal doesn't send its contents
  to the agent automatically.
- Choose **View command output** on a command in the conversation to read the
  agent's output in a separate tab. Opening that tab never runs the command.

Terminals belong to the open project. Switching conversations keeps the same
shells. Switching projects takes you to that project's shells. Ending the
project server ends its shells. The terminal is available in Desktop and on a
local project page served on loopback. A recording has no shell.

## The swarm

**Swarm** shows conversations side by side as tiles, over the picture and the one conversation
beside it. The pane that lists the sessions stays where it is. The address keeps it
(`stage=swarm`).

- **Each open session is a tile:** its whole conversation, with its own form, answers and
  buttons, as it is beside the picture. Every tile goes on by itself, so several agents are
  asked, answered and read at once.
- **The other tiles are new sessions that have not begun.** One is no session, and is listed
  nowhere, until something is asked in it; what is asked there begins a session in that tile,
  which the pane then lists with the others. There is always one to begin in.
- **The tiles fill the page,** up to four across and two down by the room there is, and scroll
  when the sessions are more.
- **A tile's head names its session,** and holds two buttons: one puts an idle session away, as
  its row in the pane does, and the other shows that conversation beside the code.
- **A click on a session in the pane goes to its tile,** opening the session again if it was put
  away.
- **Code shows the picture again,** with the conversation of the tile used last beside it. So do
  **Review** and a file an agent names in a tile: they are shown on the picture, with that tile's
  conversation.
- **The picture follows no agent while the swarm is shown.** It follows the session beside it
  again once the page shows the code.

## The repository

**Repo** opens on **Changes** alongside the conversation and terminal. Select **Files** to browse the project, even before you initialize Git. Select **Settings →
Open projects in → Repo** to make it your starting view. Use **Project** for storage,
**History** for past revisions and **Branches** for branches and stashes.

When the project has a GitHub remote, **Pull requests**, **Issues** and **Actions**
appear in Repo. Sign in to GitHub when prompted. If the repository has issues disabled,
Repo hides **Issues**. You can [connect a remote](#saving-and-sharing-a-repository)
from **Project**.

Changes refresh while you work. Select **All changes** to leave a file or module.
Review history and draft a message during a turn. Staging, committing, discarding and
stashing wait until the agent finishes. **Stash all** includes untracked files, even
outside a filtered view. Commit messages survive tab changes.

Everything it does to the repository is a command of [`neojac git`](git.md) run in the project,
and what the command said is shown when it is refused. It starts no `git` and no `gh` of the
machine's, and needs neither.

The head of the view says where the work is: the branch, and how far it is ahead of and behind
the branch it follows, with what closes the distance: **Fetch**, **Pull**, **Push**, and for
a branch that has gone apart from what it follows **Rebase onto** and **Merge**. A branch that
follows nothing is pushed to the remote and follows it there. A merge, a rebase, a cherry-pick or a
revert that stopped part way is said there, with **Go on** and **Abort**.

| Tab | Shows, and does |
|---|---|
| **Changes** | The files staged, changed, not tracked and in conflict, each with the lines it adds and takes away, and the change of the one chosen. A file, a module, a layer or all listed files can be staged and unstaged, a change is discarded, the changes are stashed. **Commit** makes a commit of what is staged with what you wrote (Ctrl or Cmd with Enter does too), and **Amend** changes the last one |
| **Files** | [Browse files](#browsing-files), preview images and Markdown, and read highlighted source alongside the conversation |
| **Project** | [Save or share a repository](#saving-and-sharing-a-repository), see the current branch and manage storage. With a GitHub remote, review pull requests, assigned issues and runs on this branch |
| **History** | The commits of every branch, or of this one, newest first, each with the branches and tags at it, narrowed by text in their messages. A commit chosen shows its message and what it changed, file by file |
| **Branches** | The branches, each with what it follows and how far apart they are: one is switched to, made (**New**), merged into this one, and deleted, one whose commits are nowhere else only by **Delete unmerged**. Below them the stashes (**Apply**, **Drop**), the work trees, the remote branches and the tags |
| **Pull requests** | The host's pull requests, filtered as the host filters them (`is:open author:@me`). One opened shows its conversation, its review threads, its checks and its files as patches. It is commented on, reviewed (a click on a line of a patch writes a comment there; **Approve**, **Request changes** or **Send as comments** sends them as one review), its threads answered and resolved, its branch updated, and it is made a draft or ready, merged, closed and opened again. **Check out** fetches its branch and goes to it. **Architecture** shows the changes since the common ancestor. If the revisions are missing locally, **Fetch for review** gets them without switching branches. **New** opens one for this branch |
| **Issues** | The host's issues, filtered the same way: one is read, commented on, closed and opened again, and a new one written |
| **Actions** | The workflow runs, of one workflow or of all, of this branch or of every one, and by status, followed as they go. A run shows its jobs and their steps, and a job its log, opened at what failed. A run is run again, whole or its failed jobs, or cancelled; a run of a contributor's branch that waits is approved, and a deployment that waits for review is approved or rejected. **Run workflow** starts one that can be started by hand, with its inputs, and a workflow is turned off and on |

### Review changes on the architecture

**Changes** shows the working tree on [the project diagram](#the-picture-and-the-code).
Choose a file to open its change. In **Changes**, choose a layer or module to narrow the
file list. Select **All changes** to restore the whole list. **Stage shown** and
**Unstage shown** affect only the files listed in that group. **Commit** includes everything
staged, including files outside the current selection.

Select a connection to inspect it. Expand the changed wires to see which names were added
or removed. Choose **Actual size** to scroll through the diagram and **Fit diagram**
to see the whole picture. **Open in Code** takes the selected revision and focus to the source view.

- In **History**, select a commit or use the slider to move through the listed commits.
  The diagram compares a commit with its first parent.
- In **Branches**, **Compare** shows both branches since their common ancestor and lists
  the modules changed on both sides.
- In a pull request, the same selection filters **Files** and review threads in
  **Conversation**. In an issue, expand **Link architecture** to insert a layer, module or
  wire into the comment draft. You can edit the comment before sending it.
- In **Actions**, the diagram uses the workflow file at the run's revision when available
  locally. Arrows show declared job dependencies. A job opens its log when its displayed
  name matches exactly one declaration and one run job. Matrix names can differ.

### Working with the repository

- **Work is handed to a session from where it is found.** **Hand to a session** on a pull
  request, **Address in a session** on a review thread, **Hand the failures to a session** on
  checks or a run that failed, and **Start a session on this issue** write what is to be asked,
  with the lines, the log or the issue it is about, into a session's form. Nothing is sent until
  you send it. **Ask a session to write it**, on a new pull request, hands the branch to a session
  that writes its title and body for you to read.
- **The view follows the repository.** What is changed here is read again every few seconds while
  the view is shown, and when the page is looked at again; a run that is going is followed until
  it ends.
- **A project without Git** opens directly on **Files**. Use **Make this a repository** at the
  foot of the sessions pane to enable version control.
- File browsing requires a driving client. A [watcher](#one-who-drives-and-those-who-watch)
  cannot request the project's file tree or arbitrary file contents through Repo.
- **The welcome and a recording have no Repo.**

### Browsing files

Choose **Repo → Files** or press **Ctrl+P** (**⌘P** on macOS) to find a file by name
or path. Type a few letters in order, use the arrow keys and press **Enter**.
In the tree, the left and right arrows collapse and expand folders. Drag the divider to
resize the tree. **Show ignored files** includes local build output and other ignored paths.

The viewer is read-only and follows changes on disk. Jac uses the same highlighting,
outline and navigation as **Code**. Other supported languages and configuration
formats, including TOML, YAML, JSON, Python, Rust, C, JavaScript and TypeScript,
load their highlighting from the app. Unknown formats open as plain text.

- **Find and copy**. Press **Ctrl+F** or **⌘F** to find text. Use **Enter** and
  **Shift+Enter** to move between matching lines. Use the toolbar to wrap lines or
  copy the file.
- **Ask about some code**. Select text or click a line number and Shift-click
  another to select a range. **Ask agent** adds a file and line reference to the
  current draft. **Explain** also writes a question. You can remove the reference
  or edit the question before you send it. Select **••• → Ask agent** for the whole
  file when no lines are selected. Right-click a folder to reference the folder.
- **Follow a Jac name**. Ctrl-click (⌘-click on macOS) or double-click a name in a
  working file. Its definition, declaration or implementation opens in **Files** at the
  matching line and column. Use the **Back** and **Forward** arrows above the file
  or **Alt+Left** and **Alt+Right** to retrace your steps. A definition in the
  runtime outside the project opens in **Code**.
- **Find references**. Click a Jac name, then choose **Find references** below the
  source or press **Shift+F12**. You can also right-click the name and choose
  **Find references**. The first search waits for the project index. Results include
  declarations and are grouped by file. Select a line and column to read that use.
  The list stays open as you move between files. Press **Escape** or click **×** to
  close it. Commit snapshots and files above 2,500 rows have no live language services.
- **Move between views**. Choose **••• → Show in architecture** for a Jac file with
  a place in the diagram. The folder button in **Code** reveals the file in **Files**.
  A file link in a conversation step opens the file at the line the step names.
- **Explore a revision**. Choose **••• → File history** or right-click a folder and
  choose **Folder history**. Select a commit, then **Browse files** for its tree or
  **Open file** on a diff for that version. A reference from a snapshot includes the
  commit. Choose **Working tree** to return. Browsing never checks out the commit.
- **Open the file manager**. In a desktop window, **Open folder** opens the project
  in your system file manager. Choose **••• → Reveal in folder** to locate a file,
  including a binary you want to open in another app. To switch projects, use
  **Projects → Open a folder…**.

Switch Markdown and SVG between **Preview** and **Source**. Image previews have zoom
and fit controls. Above 2,500 source rows the viewer draws a scrolling window of
unwrapped lines and shows Markdown as source. Large non-Jac sources above 384,000
characters use plain text. Files above 4 MiB (12 MiB for images) or 250,000 source
rows show their size instead of a preview. Binary files also show metadata.
**Files** is available to the person driving the project. People watching or viewing
a recording can still read the code shown in the architecture.

### Signing in to the host

neojac signs in to a host itself. It reads no `gh`, no credential helper and no token from the
environment, so the view works the same on a machine that has none of them. Until it is signed in,
each tab that asks the host shows **Sign in** in place of what it would show.

- **Through the browser**, where the host knows neojac as an app. **Sign in with a browser** shows
  a code, copies it, and opens the host's page for it; once the code is entered there and neojac
  is allowed, the view is signed in. Nothing is typed into neojac. github.com knows neojac. Another
  host knows it once an OAuth App with the device flow enabled is registered there and git is told
  its client id:

  ```sh
  neojac git config --global credential.https://github.example.com.oauthClientId <client id>
  ```

- **With a token**, where the host knows no app: the card takes a personal access token in place
  of the button. One that may read and write the repository, and its workflows where runs are to
  be started, is enough.
- **The sign-in is kept in neojac's configuration directory**, in the file `hosts`
  ([`NEOJAC_CONFIG_DIR`](../reference/environment.md#read-by-neojac)), which only its owner may
  read: one line for each host, as git's own `store` helper writes them. It is asked what the host
  says of who is signed in before it is kept, so a token the host refuses is kept nowhere.
- **`neojac git` uses it for its transfers to that host**, before the credential helpers git names
  ([Signing in to a server](git.md#signing-in-to-a-server)): once signed in, **Push**, **Pull**
  and **Fetch**, and `neojac git push` in a terminal, need nothing more. A transfer the host
  refuses for want of a sign-in shows the same card.
- **Sign out**, under your account name in **Project**, forgets it.
- **An organization that asks for its single sign-on** refuses a sign-in that has not been through
  it. The view then shows **Single sign-on** with the address the host gave: **Open its single
  sign-on** opens it, and **Check again** reads once it is done. **Sign in again** forgets the
  sign-in, so that one made after the single sign-on carries it.

### Who commits

A commit is by a name and an email address. Where git has none, the Changes tab asks for them
above the message, filled in from the account signed in to the host where there is one, and keeps
them as git's own (`user.name` and `user.email`, for every repository of yours) as it commits.

### Saving and sharing a repository

On **Repo → Project**, choose **Save to Neojac** to save the committed branch to your
developer account. You can also select **Connect GitHub** to sign in and create a repository
under your account or organization. Review the owner, name and visibility before choosing
**Create and push**. To use an existing repository, connect its Git URL and review the
destination before pushing. A push to a public GitHub repository is public on GitHub.

Use **Repo → Share project** to share a committed version. Use **Repo → Publish app**
to distribute an app built from it. See [Sharing and discovery](community.md) and
[Publishing](publish.md) for visibility options and how to prepare a draft.

The architecture in Repo groups changes by module. The Space and app labels come from the
project's archwire. Selecting a module narrows the list of changed files. A commit includes
every staged file, including staged files outside the selection.

## The docs

**Docs** in the top bar shows neojac's documentation, the pages [`neojac docs`](docs.md) prints,
in place of the picture, of the swarm or of the repository. The sessions and the conversation stay
where they are,
so a page can be read beside what an agent says.

- **The map marks the page you are reading.** It sits to the left of the article and moves
  above it when the reading pane is narrow. The code view and the docs use the same Jac lexer.
- **A link to another page moves the reader there**, to the heading it names. The page read and
  its heading are in the address (`#docs=language%2Fwalkers&sect=spawn`), beside what else it
  holds, so an address opens the docs where they were, and the browser's Back goes back.
- **One box searches and looks up.** Typing shows the pages that mention the text, as
  [`docs search`](docs.md#search) finds them, each at the heading it matched. When the text is a
  word `neojac docs <word>` answers with a page or section (a diagnostic's code, a keyword, a command, a rule
  of the grammar), what defines it is the first result. Enter goes to the first result, and Escape
  clears the box.
- **A diagnostic's code opens its entry.** Resting on a diagnostic in the code shows it with its
  code; a click on the code opens the docs at what it means and how to fix it.
- **`×` closes the reader** and returns to the previous view. Choose **Code** to return to
  the diagram directly.

The pages are the ones this neojac carries, read by `neojac code`'s server when the page first
asks for them; [a page served apart](#the-page-apart-from-its-server) asks its server, as it does for
the picture. A recording has no Docs.

## Dark and light

Open **Settings** from the gear in the top bar. Under **Appearance**, choose **Dark** (the
default), **Light** or **System** to follow your device. Under **Palette**, choose **Neutral**
for black and gray or **Blue tint** for cooler shades. Neutral is the default. Changing the
theme keeps your palette.

Both choices take effect immediately. The desktop stores settings, including Game Studio
and the initial workspace, in `preferences.json` in its configuration directory.
In a browser the page saves the theme and palette for a year in the cookies
`neojac_theme` and `neojac_palette`. If the host names a `site` in
[`where.json`](#the-page-apart-from-its-server), the choices apply across that domain.

## Working with an agent

The page is also where a coding agent is put to work on the project. An agent is a program that
speaks the [Agent Client Protocol](https://agentclientprotocol.com): Claude, Codex,
Antigravity and the others its registry lists, or one of your own.

**Picking up a conversation.** Select a running session in the sidebar to return
to its live turn. To look for a conversation started outside the desktop, select
the same agent, then choose **Resume from agent** below **New session**. Select
a conversation or use **Load more**. Only sessions for this project appear.
The selected agent must support ACP session listing and loading or resuming.
An agent that supports loading can show the earlier text here. A resume-only
agent keeps the context on its side. Either can decline to open a conversation
that another client is using. [How resuming works](turns.md#resuming-a-conversation).

```sh
neojac agent registry claude                           # what the registry has by that word
neojac agent add claude-acp --env ANTHROPIC_API_KEY    # add one, with the key this shell has
neojac agent add mine -- ./my-agent --acp              # or a command of your own
neojac agent                                           # the ones added, the one in use marked
neojac agent signin codex-acp                          # the ways it offers to be signed in
neojac agent signin codex-acp chatgpt                  # sign it in by one of them
```

- **`neojac agent add <name>`** takes the agent the registry lists by that name: it fetches the
  build the registry pins for this machine and checks it against the registry's digest. One the
  registry gives as an npm package is kept as that package, and whichever neojac starts it runs
  it with its own `npx`: it starts the same from a neojac that was installed, moved or built
  since. npm installs the package when the agent is added, so that its first start fetches
  nothing; a package npm cannot install is not added, and the add says what npm said. After
  `--`, the agent is the command given, started as written, with no shell.
- **Agents in the page leads with three:** Claude, Codex and Antigravity, each a tile with the
  mark the registry gives it, what it is, and **Add**, or **Added** once it is. The registry's
  other agents are under **Other agents**, with a field that finds one by a word. An agent that
  is added carries its mark on its card. The marks are fetched from the registry, kept in
  neojac's store, and drawn in the page's own colour; nothing in one is run.
- **An agent that is being added says how far it is.** The command says what it is doing
  (`fetching claude-acp`, `installing codex-acp`). In the page, Agents shows it above the list
  while the registry's **Add** works: `Fetching Claude Agent: 12.4 of 48.0 MB` with a bar for a
  build that is fetched, `Unpacking...` after it, and `Installing Codex with npm: 17 fetched` for
  an npm package, counting what npm has fetched. No other agent can be added until it is done,
  and the agent is checked as soon as it is.
- **An agent keeps its own sign-in.** One that is signed in by its own command needs nothing more.
  `--env <NAME>=<value>` gives an agent a variable of its environment, such as an API key, and
  `--env <NAME>` takes the value this environment has. The agents and their variables are kept in
  `agents.json` in neojac's configuration directory, which only you can read (on Windows, by
  its access control list), never in the project. **Agents** in the page does the same: it lists the registry, adds from it, and sets
  or forgets a variable, whose value the page is never sent.
- **Open Agents at the foot of the project list to check or change an account.**
  Opening the sheet checks the selected agent. Adding or selecting an agent also checks it.
  The same status appears on the welcome screen, in the sidebar and above an idle conversation.

  | Status | What it means |
  |---|---|
  | **Signed in** | The agent confirmed an account. The card shows its label and the active email or name when provided. |
  | **Sign in required** | The agent says you need to sign in, sometimes only after you send the first message. Choose a sign-in method on its card. |
  | **No sign-in needed** | The agent explicitly says it needs no account. |
  | **Key configured** | A key is saved locally and the agent hasn't verified it. Replace or forget it on the card. |
  | **Account unknown** | The agent hasn't confirmed whether you're signed in. You can check again. |
  | **Ready** | An agent without account reporting or sign-in methods opened a session. This only confirms the connection. |
  | **Connection failed** | The card explains what failed. Fix the issue and select **Retry**. |
  | **Not checked** | Select **Check connection** to ask the agent. |

  **Sign in** may launch the agent's own terminal or open your browser. Follow the instructions
  there. If the agent accepts a key directly, **Use API key** sends it to the agent without
  saving it in neojac. If a sign-in method needs environment variables, the form tells you
  which ones neojac saves locally. The card checks again after sign-in.

  A signed-in agent that supports logout offers **Sign out**. **Switch account** signs out
  first, then lets you choose a sign-in method. Both ask for confirmation because the same
  account may be in use by the agent's CLI or an active session. For agents that manage
  sign-out themselves, use their own app or CLI, then choose **Check connection** under **•••**.

  **•••** also contains **Variables** and **Remove agent**. Removing an agent from neojac
  leaves its account signed in.

  `neojac agent signin <name>` lists methods and their IDs. Use
  `neojac agent signin <name> <way>` to start a terminal or browser flow. For a method that
  takes environment variables, the command tells you which ones to set with `neojac agent add`.

The conversation sits beside the picture. Drag the line between them to resize it.
The two buttons beside the logo show and hide the project list and the conversation
independently. Narrowing the window folds the list. On a phone, the conversation opens
below the picture.

- **Agents work in sessions, as many at a time as you begin.** A session is one conversation with
  an agent, which keeps its own context. The pane at the far left lists
  [the open projects](#what-it-opens) and, under the one the page shows, every session it has
  kept, under what each wants of you:

  | Under | Is a session that |
  |---|---|
  | **Needs you** | Waits for your answer: its agent asked before it acts |
  | **Working** | Has a turn running |
  | **Pinned** | An open session you starred on this device |
  | **Open** | Is idle with its agent still held. A green bar marks a finished turn you have not seen |
  | **Archived** | The agent has stopped and the conversation is kept |

  Use the search field inside a project to filter sessions by title or agent. The star pins
  a session in that project. When an agent reports child sessions over ACP, expand the
  child’s name in the conversation to follow its work, including in Swarm.

  A row says the session's title, its agent, what it is doing or how many turns it has had, and
  when it last did anything. A click shows that conversation beside the pane, opening the session
  again if it was put away. The others go on working. Hover over a row or focus it to rename
  the session, put an idle session away or delete it. A second click on **Delete** removes the
  conversation for good. The agent at the pane's foot opens **Agents**.
  - **New session** opens a draft. With an agent added, choose **Explain the architecture** or
    **Review changes** to add a suggested prompt to your draft. Edit the text before sending.
    The session begins when you send the first message.
  - **When the project list is hidden**, its button shows activity. A session waiting for your
    answer appears above the form. Choose **Show** to go to it.
  - **The agent can use the [store](store.md) across projects.** When an agent supports
    additional directories, neojac includes its store when it opens or resumes a session.
    This lets commands take the store lock and reuse builds in a sandbox that allows writes
    to workspace directories. The agent still controls its permissions. If you set
    `NEOJAC_STORE_DIR`, use a dedicated directory because the agent can have access to the
    whole directory.
  - **The picture shows where the others are.** The box the shown session's agent is in is
    outlined as below; a box another session's agent is working in has a dotted outline.
  - **The sessions share the project's files,** and each agent is told when another is at work.
    So what a turn is said to have changed is what changed in the project while it ran, and
    **Undo** puts back what every session changed since that turn began. It waits until no turn is
    running, and the other sessions and their agents are then told.
- **What is typed at its foot is asked of the agent**, with what the picture is opened on: a layer with
  its modules, a module with its file. A click on a box with Alt or Cmd held adds it too. Each
  is a chip above the text, and its `×` leaves it out. Enter sends; Shift and Enter is a new line.
- **An image goes with what is asked:** a screen capture or a picture, pasted into the text,
  dropped on the panel, or chosen with the button beside Send. Each is shown small above the
  text until it is sent, and its `×` leaves it out; a click shows it whole. A turn takes eight, a
  PNG, a JPEG, a GIF or a WebP of 8 MB at most, and an agent that takes no images is not sent
  the turn: the panel says so.
- **Its first line says what the agent is doing**, and under it is the conversation:
  each turn with what was asked and when, what the agent answered, and its plan when it keeps
  one. The line names a command while the command runs, and says the agent is thinking once
  none of its commands is running.
- **A running turn says how long it has run,** in a line under it, and how long its agent has
  said nothing once that is more than a few seconds: `Turn 3 · 7m 31s so far · nothing from
  claude-acp for 7m 29s`. An agent says nothing while it thinks, while it writes a long command
  and while a command it started runs, and that can be minutes. The agent's program is running
  for as long as the line is there: a turn whose agent has stopped ends, and says so.
- **Each step shows what the agent did.** Click a step to see the command, its inputs and
  output, the files it touched or the diff of an edit. Click a file to open it in the code.
  Failed commands stay collapsed until you open them. Their output appears first. The agent can also report
  an exit code or a signal, even when the command printed nothing.
  When the agent continues, a group of more than three steps folds into a count by kind
  unless a step is open or you have already toggled the group. Click the count to expand it.
  The agent's reasoning, where it shares it, is one line that opens the same way.
- **An image the agent looks at is shown in the conversation,** under the step that read it: a
  screen capture it took, a picture it opened. A click shows it whole.
- **The conversation stays where you are reading it.** While its end is in view it follows what
  arrives; scrolled back, it stays, and **Latest** returns to the end.
- **The picture shows where the agent is.** The box of a file it says it is reading is outlined,
  and a box it has been in stays marked for the turn. **What it changes is seen, not taken on its
  word:** while a turn runs, `neojac code` watches which of the project's files differ from where
  the turn began, and the box of a file that has just changed is outlined strongly, whether the
  agent edited it with its own tools, a shell command or a script. With **Follow** on, the
  picture opens the layer the agent is working in when that is not in view, and from the first
  change of a turn it marks [what has changed](arch.md#what-has-changed---diff) since the turn began, as
  it happens, with the code at the change.
- **What the agent asks to do waits for an answer.** A request is a card with the command or the
  file, and the answers the agent offers, which are sent back as they are; the panel comes
  forward when one arrives. The list beside Follow holds the agent's own modes of asking; neojac adds none and answers nothing by itself.
  **Stop** ends a turn, and answers what is open with a refusal.
- **What is asked while a turn runs waits.** Send is then **Queue**, and the message is shown
  above the form. An agent that takes a message while it works (the Claude adapter does) is given
  it at once: the message then says **Sent**, and it enters the conversation where the agent
  takes it up, between two steps of its work. For any other agent the message says **Queued**,
  with a `×` that takes it back, and is asked as the next turn when this one ends, several of
  them as one. After **Stop**, what was waiting is asked next, sent or not.
- **Plan first asks for the change as architecture before any of it is built.** With it on, the
  agent is asked to change only `archwire.jac` and the declarations in the modules' files, with
  no bodies, and to stop. What it proposes is then on the picture as any change is: a new layer
  or module, a new arrow, the names a wire gained or lost. **Build it** starts the turn that
  writes the bodies; **Discard** puts the files back; another message with Plan first on changes
  the plan. Nothing holds an agent to a plan but what is checked afterwards, and the page says
  what it finds: a plan turn that changed other files names them, and a build says whether it
  kept to the wiring the plan proposed or changed it.
- **Every turn is two checkpoints.** As a turn begins and as it ends, the project as it stands
  is kept as a commit under `refs/neojac/turns/`, which no branch holds and which changes
  neither the index nor a branch. The turn's line says what it changed, as it was counted when
  the turn ended (a turn an earlier neojac kept has no count); **Review** marks that on the
  picture and steps through it in the code, and **Undo** puts the files back as they stood
  before the turn. What is put back is kept too, under `refs/neojac/undone/`. An agent cannot be
  made to forget a turn, so after an undo the next turn starts the agent again, in a new session
  of its own, and tells it what was said and what was undone.
- **The conversations are the project's.** Each session is kept in `.jac/arch/`, which git is told
  to ignore. A `neojac code` started again lists them all, shows the one worked in last and goes on from
  it, and a page loaded again shows the session it was on. A session an earlier neojac kept is
  shown too while its events are the ones this neojac reads; one that is not is listed, greyed,
  and can only be deleted.
- **An agent started again goes on with what it knew, where it can.** A session's agent is
  stopped when its `neojac code` stops and when the session is put away, and is started again by
  the next thing asked in it. An agent that can take up a session of its own again, as Claude
  can, is asked for the one it was in, and answers knowing all of it: what it read, what it
  ran, what it decided. The conversation says so at that turn, *took up its own session
  again*. One that cannot begins anew and is told what was said, in short, and the conversation
  says that instead. A turn that was running when `neojac code` stopped is not taken up: it is
  shown as failed, and is yours to ask again.

An agent is given the project's directory, what was asked, one paragraph that says the
project is Jac, that `archwire.jac` is its wiring, and how neojac is run here, and neojac's own
tools ([below](#neojacs-tools-for-an-agent)). In a directory with no `archwire.jac` the paragraph
says so, and names the skill that starts a project (`neojac skills starting-a-project`). What it may do is
what it asks and is allowed, by its own rules: neojac starts it and relays, and runs none of its
tools.

## neojac's tools for an agent

`neojac mcp` serves an agent the project over the
[Model Context Protocol](https://modelcontextprotocol.io), on its standard input and output.
`neojac code` hands it to the agent it works with; any other agent or editor that takes an MCP
server is given the command `neojac mcp`, started in the project (or with `--project <directory>`).

Platform operations are opt-in. Start `neojac mcp --platform read` to include [discovery](community.md),
project and release details, publication targets, account data, hosting settings and logs.
Use `neojac mcp --platform write` only with an agent you trust to create local files, share source,
publish apps and change hosting. This grants access for the session. There is no extra approval
dialog for individual platform calls. Keep browser sign-in, sign-out, passwords and environment
variable values in the terminal.

Discover the available schemas with `tools/list`. For example, call `platform_explore` with
`{"query":"game"}`, then `platform_clone` with `{"ref":"river/arena@3","directory":"my-game"}`.
Pass `{"workspace":"my-game"}` to `platform_projects_lineage` to trace the clone's origin or
to `platform_publish_targets` to see what you can publish. Check the signed-in developer with
`platform_account` and available storage with `platform_account_usage`. Platform tools return
the same JSON as the [CLI](publish.md#automation) in their text content.
A publish or share requires `agree: true`. Check with the developer before agreeing to terms.
An operation marked with `--yes` in the CLI needs `yes: true`.

| Tool | Answers |
|---|---|
| `architecture` | The picture as `--json` prints it: the layers, or with `focus` a layer opened or a module with everything it takes and gives; with `view` `spaces`, the spaces and the apps |
| `find` | Where a layer, a module or a wired name is: what it is, the module that provides it, its file |
| `changes` | What has changed since a revision (`base`, or where the branch left the main branch): the modules and layers, and each file with its module and its lines |
| `port_preview` | The [port](port.md) plan, unresolved sites and diagnostics for one or more project paths, without writing drafts or replacing the sources |
| `check` | What `neojac check` prints for the project, and the status it ended with |
| `symbols` | Declarations in a Jac file, with locations, access modifiers, decorators, field types and signatures |
| `docs` | A page or section (`apps/server#who-is-calling`), what defines a word, or the list of pages |

Each call reads the project as it stands.

To preview a translation, call `port_preview` with arguments such as
`{"paths":["shop/mathx.py","web/total.ts"]}`. Each path is a file or directory relative
to the project root. Give at least one path. The tool runs `neojac port --check --json`
and accepts no command-line options.

Read the report in `structuredContent` or as JSON in the text result. Check `status`
first. A `complete` report lists the translations. For a `partial` report, look in
`partial` for each source and its `sites`. Each site records the original code,
why it needs a translation and where it would appear in the draft. Check `refused`
for sources that could not be translated at all. A `failed` report includes the
command's diagnostics in `stderr`. The report also includes `exitCode`. A partial or
failed report is a successful preview. An invalid request or a command that produced
no usable report sets `isError`.

In `neojac code`, the agent also has the following tools for the current session.

| Tool | Does |
|---|---|
| `discover` | Lists the viewer commands, their arguments, required fields and current availability |
| `observe` | Reads the active view, selection, visible boxes with dependency counts, camera, source location, history, activity, panels and repository state |
| `act` | Runs a named `command` with an `args` object. The viewer reports `applied` with its state, `paused` if following has stopped, or an error |
| `wait` | Waits up to 20 seconds for the top-level fields in `until` to match the observed state |
| `ask` | Presents a `question` with up to twelve optional `choices`. You can edit a suggested answer, write your own or skip the question |
| `app` | Runs the project's apps in the page's [App card](#running-an-app), by `do`: `list` says the apps, what each shows and which is running; `start` runs one (`app`, `args`), waits until it is built and up and says how that went with what it printed; `stop` ends it; `output` is what it has printed; `calls` lists what of it can be called from outside; `call` calls one (`name`, and `given`, its arguments as a JSON object) and gives the status and the answer |
| `repo` | Reads [the repository](#the-repository) and its host as the Repo view shows them, with neojac's sign-in, by `ask`: `state`, `log`, `commit`, `diff`, `branches`, and of the host `about`, `found`, `pull`, `pull_files`, `issue`, `workflows`, `runs`, `run` and `job_log`, a job's log up to its first error. With `do`, it acts on the host: a pull request opened, edited, made ready, updated, reviewed, commented on or merged, a thread answered or resolved, reviewers asked, an issue opened or edited, a run or a job run again, a run cancelled, a workflow started. `given` holds what either takes, as a JSON object |

For example, ask the agent to take you to the most recently started workflow still running.
It can read `runs` with `status` set to `in_progress`, compare the runs by `run_started_at`,
then call `act` with `{"command":"repo.open_run","args":{"run":123}}` for run 123.
For a closer look at dependencies, it can open a layer with `architecture.open`, read the
boxes with `observe`, and pass their ids to `architecture.frame` in `boxes`.

- **Questions are separate from permission requests.** A suggested answer fills the text box.
  **Send answer** sends the text to the waiting agent. **Skip** sends no text. Ending the turn
  closes outstanding questions, which otherwise expire after fifteen minutes.
- **The page goes where the agent shows,** and the conversation has a line for it (**Showed
  logic.calc module**), which a click follows again later.
- **It follows until you look elsewhere.** Once you move the picture yourself while a turn runs,
  the page stays where you put it, and a line above the form says where the agent is (**The agent
  is showing … Go there**): a click goes there and follows again. The next turn follows afresh.
  **Follow**, switched off, keeps the picture where you put it altogether; what the agent shows is
  still offered in that line.
- **The card opens on the app the agent starts,** as it does when you start one, and the
  conversation has a line for it (**Showed the app web**). It is the same app the card runs: you
  see what the agent sees, type into its terminal, and stop it yourself. An agent calls an app as
  a caller from outside who is not signed in, so what needs a signed-in caller answers it as it
  would answer anyone.
- **What `repo` does on the host, you allow first.** A read is answered at once. An act is shown
  in the conversation as a request, with what it is (**Comment on #7, in acme/widgets**) and the
  words it would send, and waits for **Allow** or **Refuse**: nothing is sent to the host before
  you allow it, and the agent is told which you chose, and what the host answered. A turn stopped
  while it waits withdraws it, and one not answered in fifteen minutes is withdrawn too. The tool
  changes nothing of the repository here, and neither signs in nor publishes: an agent commits and
  pushes with its own tools, under its own rules.
- **The tools are their session's alone.** `neojac code` gives each session's agent a key of its
  own. The page accepts only the commands its viewers offer. The key is scoped to the session and
  an agent cannot answer what it asked you, or reach another session, by it. `neojac mcp` started
  by anything else has no such tools.

## The project over time

A project in a git repository has a history: where the branch left the main branch (or the first
commit, where there is nothing since), each commit since, each turn of an agent after the commit
it was made on, what was changed by hand between two turns, what the project held when a turn
began while another session's was running, and the project as it stands when that is not
committed. The turns of sessions that worked at the same time are in the order they were made,
each named with its session. Once there is more than one step it is a slider along the foot of
the picture and, when asked for, a list on the picture.

- **The button at the left of the slider shows the history as a list,** a card over the
  picture's lower left, and puts it away again, as the `×` at the list's head does. The list is
  the history from its newest step down: what is not yet committed first, then each commit with
  the start of its hash and how long ago it was made, an agent's turns in the accent color, and
  where the branch began. A click on a step goes to it, and its changes are the code in the card
  at the right; a click on the step that is shown leaves the history. The list and the code are
  shown and put away each by itself.

- **The slider, and the arrows beside it, go to a step.** Each step is a dot on the slider, an
  agent's turns in the accent color. The picture is then the project's architecture as it stood
  there, marked with what that step changed from the one before, and the code is that step's,
  with its changes. The picture moves from one step to the next as it does between any two
  pictures, so sliding shows the project take shape.
- **Back to now** leaves the history.

## Running an app

**App**, at the upper right of the picture, opens a card there. In a project whose archwire
declares no [app](../apps/building.md) the card says so, with a declaration to start from. In any
other it lists each app with what it shows:

| An app that | Shows | As |
|---|---|---|
| serves a browser space | **Page**, one for each | The page, in a frame |
| runs a browser space (a desktop app), or a program that opens windows with [`webwindow`](../library/webwindow.md) | **Window** | Each window the program opens, drawn in the card with its title, its menus and its page ([below](#a-programs-windows)) |
| runs a space with an `entry` | **Terminal** | The program on a terminal: what it prints, and what you type |
| runs a native, node or cpython space with no `entry`, or serves a wasm space | **Calls** | Every function and walker a caller may call, each with a form |
| runs a hermes space (a phone app) | **Phone** | The app as a page, at a phone's size, where its bundler serves it to a browser too ([below](#a-phone-app)) |

**Run** runs `neojac dev <app>` at a free port, on a terminal of its own, and the card follows it:

- **Its state is beside its name:** building, starting, running, the build failed, how the
  program ended. A line runs under the card's head while it builds.
- **Output is that terminal.** It shows the build's steps as they are made, its diagnostics in
  their colors, and what the program prints. It is shown until the app answers; the card then
  goes to the app's page. A click on a tab keeps the card on it.
- **An edit is built as you make it,** or as an agent does. A page is loaded again when its app
  starts again. A build that fails says so, marks Output, and leaves the last build running.
- **Stop** ends it, and the arrow beside it stops it, builds it and starts it again.
- **The card is put away with its ×,** and what is running goes on: **App** then carries its
  name and its state. The arrows at the card's head give it the whole of the page beside the
  conversation, as the documentation has it, and give the picture its place back; in its
  corner, its left edge drags to size it.

**A program's terminal** is a terminal: colors, a cursor, a program that draws its own screen,
and the keys it reads. The field above it is the program's arguments, and **Run again** starts it
with them. Ctrl-C is what it is on any terminal `neojac dev` runs on: it ends `neojac dev`.

### A program's windows

A program the card runs opens no window on the desktop. The card is told each window the
program would open and draws it, so a desktop app is worked on where its code is, and one that
runs on another machine ([hosted](#hosted-for-someone-elses-browser)) is shown at all. It is the
same program, with nothing built for the card: a desktop app's `show()`, a program of your own
that uses [`webwindow`](../library/webwindow.md#shown-by-a-tool), Neojac itself
(`code --window` as the arguments of the app `neojac`, in neojac's own repository).

- **A window is its title bar, its menu bar and its page.** The buttons at the title's right
  minimize it, make it as large as the card, and ask it to close, as the desktop's do: a window
  that asks before it closes asks here. The title is the page's where the program says so.
- **A menu's item does what it does in the program's own window:** the program hears it, its
  page is told it, or it is a role (undo, copy, zoom, full screen, close, quit). An item's key
  works while the page has the keyboard. An item that is checked or off is drawn so.
- **The page is in a frame,** as large as the window's size and made smaller where the card is:
  the size, and the scale it is drawn at, are above it. The arrow beside them loads the page
  again, and the link opens it in a browser.
- **With more than one window** a strip above them lists each by its title, and a click brings
  one forward. A window that is minimized stays in the strip.
- **A folder the program asks for** (`choose_directory`) is asked for in a dialog of the card,
  as a path on the machine `neojac code` runs on. Cancel answers that none was chosen.
- **Someone who [watches](#one-who-drives-and-those-who-watch)** sees the windows and chooses
  nothing from their menus.

What a window of the desktop has and one drawn in the card has not:

| | In the card |
|---|---|
| Files and folders dropped on the window | Are the browser's, and the program hears no drop |
| What the system asks the program to open, and what it opened lately | Nothing is asked, and no one is told |
| Where a window was (its `name`) | Not kept: the card places and sizes it |
| The web view's own storage | The browser's, for the page's origin |
| A page that is not a neojac page | Is shown, and hears nothing of the window: no `tell`, no key of a menu's item, no edit role. The window says so |
| A page whose server lets no other origin frame it | A link, which opens it in a browser |

### A phone app

A phone app is drawn in the card as a page, in a frame of a phone's size, where its bundler's
dev server serves it to a browser as well as to a phone. Expo's does, once the space's npm tree
has `react-dom` and `react-native-web` ([UI bindings](../apps/ui-bindings.md#expo)); without
them **Phone** names the packages it lacks. An edit shows there as Metro's fast refresh gives it.

- **The sizes above the frame** are a phone's, a small phone's and a tablet's, and the button
  beside them turns the frame on its side. The arrow loads the page again.
- **It is the app's web form,** not a phone: `Platform.OS` is `web`, a component is drawn by
  `react-native-web`, and a module that is native code alone (the camera, the sensors) has
  nothing behind it. A space the app calls answers a page as it answers any other origin
  ([Building apps](../apps/building.md)).
- **A phone or an emulator** loads the app from the same dev server, at the address Output
  shows, as it does under `neojac dev`.

**Calls** lists what the build says of the app ([Building apps](../apps/building.md#what-of-an-app-can-be-called)):

- **Each call says who may call it:** open (`:pub`), signed in (`:prot`), the project's own
  (untagged, which another space of the project calls), or in the page (a wasm space's).
- **A click opens its form:** a field for each parameter, by its type. A number, a text, a
  switch for a `bool`, a list for an enum; anything else is JSON, begun with the type's shape. A
  parameter with a default is left out when its field is left empty.
- **Call sends it** and shows the status, the time and the answer. A call that needs a signed-in
  caller is sent with the session token written at the head of the list, and one of the
  project's own with the deployment's key, which `neojac code` gives the app it runs.
- **A wasm space's function runs in the page of `neojac code`,** loaded as a page of the app loads it. It
  takes and gives numbers.
- **The address beside a call is where it is declared:** a click shows the code.
- **OpenAPI** is the calls over HTTP as an OpenAPI 3.1 document.

On Windows the terminal is a pseudo-console of the card's size, which Windows draws: the program sees a terminal there as it does on a pty elsewhere, and reads what is typed. Ending it closes the console, which ends every process on it.

## Hosted: for someone else's browser

`neojac code` can be run where someone else works: in a machine a hosting service gives a project,
with its page served by that service at an origin of the service's own. The server then answers
only a caller the host vouches for, and its own page is told of no server:

```sh
neojac code --listen 0.0.0.0:8090 --secret /run/workspace/secret --workspace shop-1 \
    --origin https://code.example --address https://shop-1.workspaces.example
```

```text
shop is served at https://shop-1.workspaces.example/ for workspace shop-1
It listens at 0.0.0.0:8090.
```

| Option | Says |
|---|---|
| `--secret <file>` | The file that holds the workspace's secret, at least 32 bytes (the space around them aside). The server makes no key, and its `where.json` is not found: it answers a caller with a token signed with this secret, and nothing else. The file is read again whenever it changes, so the secret is replaced while the server runs; while it cannot be read, or is shorter, every token is refused, and one line on the standard error says so |
| `--workspace <name>` | The workspace a token must name |
| `--origin <origin>` | An origin whose page may ask the server, as `https://code.example`: a scheme and a host, with a port where it has one. Once for each. A browser lets a page of no other origin read an answer |
| `--address <address>` | The address the server is reached at, behind a gateway: what it prints |
| `--app-listen <address \| port>` | Where the app the page runs (`neojac dev`) listens, in place of a free port of `127.0.0.1` |
| `--app-address <address>` | The address that app is reached at, which the page frames |

`--origin` and `--workspace` need `--secret`, and so do `--app-address` and an `--app-listen` of
an address that is not the machine's own (`127.0.0.1`) or all of them (`0.0.0.0`): the page
`neojac code` serves itself frames the app at `127.0.0.1`, and a host's page says where it frames
it. With none of them, `neojac code` is as above: it serves its own page, to its own key.

### The page apart from its server

The page is a space of neojac's own app, which neojac carries as every app carries its pages, and
a host serves its files at any path it likes: `index.html` at an address that ends in `/`, and
the rest under `page/` beside it. Every address in the page is relative to where it was loaded from, so a host
serves one page for each release of neojac it holds, each at its own path
(`https://code.example/r/0.5.8/`), and each speaks to a server of its release, since a page and its
server speak one version of the [turns protocol](turns.md).

A host gets a release's page from that release: `neojac code --page <directory>` writes the files
it carries into the directory as a host serves them, `index.html` and `page/` beside it, and
exits, opening no project and serving nothing:

```sh
neojac code --page /srv/code/r/0.5.8
```

```text
neojac code's page is written in /srv/code/r/0.5.8
```

`--page` is refused with `--listen`, `--secret`, `--address` and `--record`.

| A host serves | With |
|---|---|
| `index.html` | `Content-Type: text/html; charset=utf-8`, and the content policy below |
| `page/**/*.mjs`, `page/**/*.js` | `Content-Type: text/javascript; charset=utf-8` |
| `page/**/*.css` | `Content-Type: text/css; charset=utf-8` |
| `page/**/*.map`, `page/static/code.files.json` | `Content-Type: application/json` |
| `page/static/code.files/**/*.woff2` | `Content-Type: font/woff2`: the page's fonts, Geist and Geist Mono, with their licences beside them |
| `page/static/code.files/**/mark.svg` | `Content-Type: image/svg+xml`: neojac's mark |
| `where.json` | `Content-Type: application/json` and `Cache-Control: no-store`, made for each visit |

`neojac code` serving its own page sends it with this content policy, and the policy holds for a
host too:

```text
default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline';
img-src 'self' data: blob: https://avatars.githubusercontent.com;
connect-src 'self' http://127.0.0.1:*/__neojac/desktop/switch;
frame-src http://127.0.0.1:* http://localhost:*; object-src 'none'; base-uri 'none';
frame-ancestors 'self' http://127.0.0.1:*
```

`img-src` names where github.com keeps the pictures of its accounts, which
[the repository](#the-repository) shows beside their names; an account of another host is shown by
its name alone.

`frame-src` is where the app the page runs is (`--app-address`'s origin, where one is given). A host
adds its server's origin to `connect-src`, so that the page may ask it, and the app's origin to
`frame-src`, so that the App card may frame it: `connect-src 'self'
https://shop-1.workspaces.example; frame-src https://app.shop-1.workspaces.example`. A recording's
files at another origin are added to `connect-src` too.

`frame-ancestors` is who may frame the page: a page of its own origin, and one at 127.0.0.1, which
is where the App card of another `neojac code` is when the app it runs is Neojac, whose window shows
this page. The page asks its server nothing without the key its address carries, so a page that
frames it has that key already. A host names the origins that may frame the page it serves.

As it loads, the page asks for `where.json` beside itself (relative to its own address), never
cached, and asks the server that names:

```json
{"server": "https://shop-1.workspaces.example", "token": "eyJ3b3Jr...", "expires": 1767225600}
```

| Field | Says |
|---|---|
| `server` | The server's address. Everything the page asks (the protocol, the picture, the code, the language server's relay, the app's card) goes there, as [calls](#what-the-page-asks) |
| `token` | The token the page sends with each request, as the `Authorization` header's bearer: never in an address |
| `expires` | When the token expires, in seconds since 1970. Halfway there, or a minute before if that is sooner, and whenever the server refuses it, the page asks for `where.json` again and goes on with what it then says, without loading again. With `recorded`, when to ask again |
| `recorded` | In place of `server`: where [a recording](#a-recording-a-project-with-no-server)'s files are |
| `apps` | With `recorded`: an address for each app, by its name, whose page the App card frames |
| `notice` | A line the page shows at its top, as it is: who drives, say |
| `until` | A time, in seconds since 1970, the page counts down to beside the notice |
| `queue` | How many wait, which the page shows as `3 waiting` |
| `project` | What the host calls the project, which the page shows as its name in place of the name of the directory the server runs in |
| `site` | The domain the host serves its pages under (`neojac.dev`), for which the page keeps [its theme](#dark-and-light): a choice made on one of the host's names holds on all of them |
| `agents` | What its host says of the workspace's agents, which the Agents panel shows in place of adding one: `host` (true), `platform` (whether the host offers an agent of its own), `own` (whether a key of the account's own is given), the allowance of the host's agent (`dollars`, `used`, `left`) and the `console` where a key is given |

**What `where.json` says next takes effect in the open page.** A token of another role makes a
watcher the one who drives, with the controls, or the one who drove a watcher, without them, and
the session shown stays shown. A recording in place of a server, or a server in place of a
recording, moves the page from one to the other: it draws the picture again and reads the
session it shows from its start. A host makes the change take effect at once by replacing the
workspace's secret: every token made with the old one is refused, and each page asks for
`where.json` again. The page shows `notice`, `until`, `queue` and `project` and nothing more, and
does nothing because of them.

`neojac code` serving its own page answers `where.json` itself, with no server named: the page's
own.

The server answers a page of an origin `--origin` names with CORS that names that origin, as
every app's server does for the origins it is given ([Serving a space](../apps/server.md)): each
answer has `Access-Control-Allow-Origin` with it and `Vary: Origin`, and a preflight (`OPTIONS`)
is answered 204, allowing the headers `Authorization` and `Content-Type` for 7200 seconds. It
never answers `*`, and never with a cookie.

### What the page asks

The page's server is the server of neojac's own app, and what the page asks of it are calls of
functions, as any app's page calls its server ([Crossings](../apps/crossings.md)):

```text
POST <server>/__jac/call/neojac/compiler.tools.answers/<function>
Authorization: Bearer <the key, or a token>
Content-Type: application/json

{"args": {"focus": "layer:core", "view": "layers"}}
```

```json
{"ok": true, "data": "{\"project\": \"shop\", \"stamp\": 4, ...}"}
```

An answer is JSON text in `data`, to be read again as JSON, but for `stamp`, which is a number.
A caller with no key or token, or one that is refused what it asks, is answered 401:
`{"ok": false, "kind": "rejected", "detail": "..."}`.

| Function | Asks for |
|---|---|
| `picture(focus, view, profile, diff, base, at)` | The picture with layer summaries, contents, project name and stamp |
| `source(file, line, diff, base, at)` | A file's lines |
| `find(q)` | What a word names |
| `stamp(client)` | The number that changes when the project's files do |
| `docs_nav()`, `docs_page(page)`, `docs_find(q)` | [The docs](#the-docs): their map, a page, a search |
| `turns(said, reads)` | One message of the [turns protocol](turns.md), as text: with `reads` true a method that changes nothing, which one who watches may ask; without it, any |
| `lsp_taken(client)`, `lsp_send(client, said)` | The language server's messages for a client of it, and one sent to it |
| `app_state(since)`, `app_calls()`, `app_openapi()`, `app_told(said)` | The running app: its state and output, what of it can be called, and what its card does |
| `terminal_told(said)` | The local [project terminals](#project-terminals). A driver can list, start and stop shells, send input, resize a terminal and read its output by offset |
| `signin_told(said)` | An agent's own sign-in, on a terminal |
| `repo(said)`, `repo_told(said)` | [The repository](#the-repository): what `said` asks to read of it or of its host (`ask`), which a watcher may ask except for `files`; and what it is told to do (`do`): a change to the repository, a sign-in to its host or a sign-out, a repository published, an act on the host |
| `projects()`, `projects_told(said)` | The projects this machine has opened, each with whether it is `open`, whether a `neojac code` serves it and, of an open one that is served, what that one is doing (`busy`: how many sessions are `working`, how many `asks` wait for an answer, whether its `app` runs, how many `terminals` are running, and the `states` of the sessions that work or wait); with the repository that is being cloned and how far it is (`cloning`). And one opened (`open`, on a `session` where one is named), closed (`shut`), made (`create`) or cloned (`clone`, with the address it is cloned `from` and the directory it is cloned `in`). `leave` is what a server tells the one that serves a project that was closed: one started for a page ends, and any other goes on |
| `window_told(said)` | What a page in [a window of the app's](#what-the-app-keeps) asks of its window, which the server asks the app: what it `shows` (its view, its theme, its project and whether it is in `front`; the answer `goes` where the window was told to go), that it `close`, that the app `restart`, from the welcome that the app `choose` a folder to open, that it `pick` a directory for a field, or that it `reveal` a path in this project in the file manager |

A server that shows [the welcome](#the-welcome-no-project) answers `docs_nav`, `docs_page`,
`docs_find`, `turns`, `signin_told`, `projects`, `projects_told` and `window_told`, and refuses
the rest.

Beside them the server answers `GET /activity` to [its host](#one-who-drives-and-those-who-watch),
and on this machine to its key, by which the app asks it before a window closes,
`GET /where.json` to its own page, and `GET /app/modules/<name>.wasm?key=<key>`, a module of the
running app that its card calls in the page.

### Who may ask: a token

The host makes a token for one workspace and one role, for minutes, with the workspace's secret:

```text
token   = base64url(payload) "." base64url(HMAC-SHA256(secret, base64url(payload)))
payload = {"workspace": "shop-1", "role": "watch", "expires": 1767225600}
```

base64url is unpadded, and the signature is of the first part as it is written. The server
refuses a token whose signature is not the one the secret makes (compared in constant time),
that names another workspace or a role other than `drive`, `watch` and `host`, that has expired, or that
expires more than an hour on. It writes neither a token nor the secret anywhere. A secret is a
workspace's alone: one that could make tokens for two workspaces would let a caller of one ask the
other.

### One who drives and those who watch

A token's role is what its holder may do:

- **One who drives** may do everything the page offers, as the person who ran `neojac code` may.
- **One who watches** reads everything the page shows, as it happens: the picture, the code, each
  session and its events, the history, the repository with what its host holds, and the app's card
  with its state, its output and its page. It changes nothing: the server refuses it a prompt, an answer to an agent, an undo, an agent
  added or a variable set (the [turns protocol](turns.md#methods) declares which methods a watcher
  may call), the repository or its host changed, a sign-in to the host, the app started, stopped,
  typed to or called, and the language server asked anything but what reads.
- **The page shows which it is.** Watching, it says **Watching** at the top left, and has no form
  to ask with, no Stop, no Undo, no Agents and no Run: nothing it would be refused.
- **A hosted workspace's agents are its host's.** Its host writes them where `neojac code` reads
  its agents ([Working with an agent](#working-with-an-agent)); the one who drives chooses which of
  them a new session uses, and the server refuses everyone adding an agent, removing one, setting a
  variable of one and reading the registry. The Agents panel shows what `where.json` says of them
  (`agents`) and where a key of one's own is given.
- **The host itself** holds a token of the role `host`, which a page never has. It asks for one
  thing, `GET /activity`, and is refused everything a page asks; a page's token is refused
  `/activity` (403). The answer says whether anybody is there and whether anything is working, so that
  the host puts a workspace to sleep only when neither is so:

  ```json
  {"asked": 1767225000, "working": 0, "app": false}
  ```

  `asked` is when a page last asked anything, of any role, in seconds since 1970 (0 when none has);
  a host's own asking is not counted. `working` is how many turns run, in any session, and `app`
  whether an app the App card started is running.

Many watch at once at little cost. The page asks what it reads of a session with `turns` and
`reads` true, which changes nothing, and a session's events by runs of 64
([turns](turns.md#sessions)), so that whatever stands in front of the server may keep answers:
a whole run's (`result.whole` is true) never changes, and the server keeps each it has given. A
host that gives everyone who watches one token, and answers their reads itself, keeps a whole
run for good and any other read for a second.

### Behind a gateway

- **It is told its address.** `--address` is what it prints. `--listen 0.0.0.0:<port>` listens
  on every interface of the machine.
- **Nothing streams.** The page asks, every second or less, for what has changed: a session's
  state and its events, the picture's stamp, the language server's answers, the app's output. A
  gateway passes plain requests, and needs nothing for a stream, a WebSocket or an upgrade.
- **A request takes up to a minute:** a call of the app's waits for the app for 60 seconds at most,
  and the first answer of the language server waits for it to start. A gateway in front allows a
  minute. Each request is answered in a thread of its own, so a long one keeps no other waiting.
- **The app the page runs** listens where `--app-listen` says, and the page frames it at
  `--app-address`: a gateway gives it an address of its own, apart from the server's.

## A recording: a project with no server

Recordings include session logs and images. To let visitors explore the architecture and
committed source of a public project, [share a project version](community.md#explore-a-shared-version).
Sharing generates the diagrams separately and does not upload a Desktop session recording.

`neojac code --record <directory>` writes what the page shows of the project into a directory, as
files that the page reads with no server behind them:

```sh
neojac code --record shop-recording
neojac code --record shop-recording --at v1.2   # the project as it stood at that revision
```

```text
shop is recorded in shop-recording: 214 answers
```

| What is recorded | |
|---|---|
| The picture | At every layer and every module, of the layers and of the spaces with each profile, each with and without [what has changed](arch.md#what-has-changed---diff) |
| The code | Each module's file and `archwire.jac`, and each file that has changed, with and without its changes |
| The history | Each step, with its picture and the code it changed |
| The sessions | Each session the project keeps: its state, its whole log, and the images its turns hold |

Each is the answer the server would give, a file of its own under `answers/`, and `record.json`
maps what the page asks, written as an address (`/picture?focus=layer:core&view=layers`), to its
file. A page told `{"recorded": "<where the files
are>"}` by `where.json` reads them and says **Recorded**: it changes nothing and asks no language
server, and a name in the code says nothing when rested on. It has no Docs. Its App card frames the address
`where.json` gives the app by its name in `apps`; an app's page as files is made by its own build
(a wasm space's). What the recording does not hold (a layer opened at an earlier step, a name looked
up with Find) is not shown.
