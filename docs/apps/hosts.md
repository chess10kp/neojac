---
description: What each host runs, reaches and refuses - native, bare, browser, wasm, node, cpython and hermes spaces, desktop apps in a window with their arrangements and local users, and phone apps - and the artifact each makes.
keywords: host, hosts, native space, wasm, wasm space, node space, cpython space, hermes space, desktop app, phone app, apps.window, @jac/mobui, @jac/wasm_host, JAC_<SPACE>_CODE, local users, local user
---
# Hosts

A space's host, written after its name in the archwire (`space api: native { ... }`), says what
its code is compiled to and where it runs ([the archwire](archwire.md), `neojac docs graph spaces`).
The language is the same on every host; what a host provides around it, and what it cannot run
yet, differs. A host is one of seven words; any other is E1226.

| Host | Compiled to | Runs | Its `ui` plugin |
|---|---|---|---|
| `native` | Machine code, through LLVM | The app's own process | It has none |
| `bare` | Machine code, through LLVM, with no runtime and no C library | By itself: a static Linux executable, or a UEFI application a machine's firmware starts | It has none |
| `browser` | ES modules, bundled | A browser tab, or a desktop app's window | `react`, unless `jac.toml` names another |
| `wasm` | A WebAssembly module | Inside a page of a browser space | It has none |
| `node` | ES modules | Node: its own process, or a native app's | `none` |
| `cpython` | CPython code objects | CPython: its own process, or a native app's | It has none |
| `hermes` | Hermes bytecode | A phone app, on React Native | `react_native`, unless `jac.toml` names another |

A program means the same on every host, but for the differences listed under
[Where the language differs by host](#where-the-language-differs-by-host) below.

## native

A native space is compiled as any neojac program is. It reaches C libraries, Python packages
through CPython embedded in the program, and npm packages through Node embedded in the program
(see the interop pages: `neojac docs search interop`).

An app's program is its native space's `entry`: that module's `with entry` code runs, and the
program ends when it does. Serving the app and showing it in a window are things that code does,
by calling `serve()` and `show()` ([below](#an-apps-program)). An app whose native spaces have no
`entry` has the entry its declaration implies: it serves them ([Serving a space](server.md)), or,
when it runs a browser space, shows that space in a window ([Desktop apps](#desktop-apps)).
Several native spaces in one app are one program, and the calls between them are ordinary calls.

### An app's program

`serve`, `stop_serving` and `show` are imported from `stdjac`. A program that never calls
`serve` or `show` is an ordinary run of a program: it opens none of the app's data, listens on no
address and writes nothing.

`archwire.jac`:

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space tool: native { entry tool; svc; }
    space site: browser { entry web; pages.*; }

    app tool { run tool; serve site; }
}
```

`tool.jac`:

<!-- example: not checked: it is one module of an app's program -->
```jac
"""Where the tool starts: it prints the count of notes, serves the app, or shows its page in a window."""

import sys;
import from stdjac { serve, show }

with entry {
    asked = sys.argv[1:len(sys.argv)];
    if asked == ["serve"] {
        serve("127.0.0.1:0", lambda (at: str) { print(f"open http://{at}/", flush=True); });
    } elif asked == ["window"] {
        show();
    } else {
        print(count_notes());
    }
}
```

`tool` with no arguments prints and ends; `tool serve` serves the app's endpoints (the `:pub`
functions of `svc`) and its page, and says where; `tool window` shows the page in a window.

| Call | Does | Returns |
|---|---|---|
| `serve(at: str = "", listening: Callable[[str], None] \| None = None)` | Serves the app as an app with no `entry` serves: its spaces' endpoints, its routes, its pages, signing in, its scheduled functions ([Serving a space](server.md)). `at` is where it listens, a host and a port (`127.0.0.1:0` for a free port); with none, the app's own address, `JAC_<APP>_LISTEN`, else `127.0.0.1:8000`. Under `neojac dev`, where `neojac dev` says, whatever `at` is. In the run that serves a window, where the window's is, whatever `at` is (below) | Once `stop_serving()` is called and the calls being answered are answered; until then the program serves. `listening` is called with the address it listens at, its port chosen (`127.0.0.1:52711`), once it listens and before it answers a call; with no `listening`, the program prints `listening on http://<address>/` there |
| `stop_serving()` | Ends the serving: the app stops taking calls, and gives each call it is answering up to 10 seconds to be answered. It may be called from anywhere in the program: an endpoint, a scheduled function, another thread | At once. `RuntimeError` where nothing serves |
| `show(path: str = "", args: list[str] \| None = None)` | Shows the app's page in a window ([Desktop apps](#desktop-apps)), served by a second run of the program, its server, with `args` for its arguments, else the window's own. `path` is the page's path from `/`, which may carry a query and a `#fragment`; with none, the page of the browser space the app runs, else of the first it serves | When the window is closed, its server ended |

- **When it cannot.** `serve()` that cannot listen at its address, or cannot open the app's data,
  says why and ends the program with status 1, as an app with no `entry` does. `show()` where no
  window can be shown says `this app's window cannot be shown:` with the reason, and ends the
  program with status 1.
- **What the program keeps.** A program with an `entry` keeps no graph and no files, whether or
  not it serves: its graph is its run's, in memory, and each signed-in caller's `root` is a root
  of their own for as long as the program runs ([An app's data](data.md)). Signing in is the
  project's `auth` plugin's, which `serve()` opens; the standard `accounts` keeps its accounts in
  the app's data directory. An app whose graph is kept has no `entry`.
- **The server is the program again.** `show()` starts the program a second time as its window's
  server, with the arguments `show()` was given, else with the window's own. That run is an
  ordinary run of the program: its entry's code runs, and what the code does before it comes to
  `show()` it does in both processes, the window's and the server's. Where the server's run comes
  to `show()` or to `serve()`, that call serves the window: on loopback, at a port the system
  picks, whatever `serve()`'s `at` is, telling `listening` the address as it tells it anywhere.
  It ends when the window's process does, and its code after that call does not run. A server's
  run that ends without coming to either is a server that ended before it listened. The cpython
  and node spaces the app runs start in both processes.
- **What comes after serving.** When `stop_serving()` ends it, `serve()`, or a `show()` that serves
  a window, returns to its caller, and the program goes on and ends as its code says, with the
  status its code gives. In a window's server, the window ends when the server does
  ([Desktop apps](#desktop-apps)).
- **Once.** A program serves once and shows its window once: a second `serve()` or `show()` raises
  `RuntimeError`, after serving has ended too, as does either in a program that is no app's.
- **An app that imports `show` and has no page to show** is E2356.
- `show` is a native space's; in a cpython space it is E5090, as `serve`, `stop_serving` and
  `show` are in a node or wasm space.

## bare

A bare space is a program of its own code and nothing else: no runtime, no C library, no heap. It
has an `entry`, it is the one space its app runs, and nothing in it is called from another space.
What it may use, what its entry is given, and how it is built for Linux and for UEFI are on
[Bare programs](bare.md).

## browser

A browser space is compiled to JavaScript and bundled ([UI plugins and bundlers](ui-bindings.md)). An app
either **serves** it, handing it to browsers from its own address ([Pages](pages.md)), or
**runs** it, which makes the app a desktop app (below).

## wasm

A wasm space is one module, the first its patterns name, and what it imports, compiled to
WebAssembly for `wasm32-wasi`. It is one of two things, by whether it has an `entry`:

| The space | Is | Its page |
|---|---|---|
| `space calc: wasm { calc; }` | A library of its `:pub` functions | A browser space of the project's, whose pages call them |
| `space web: wasm { entry main; }` | A program: its `with entry` code | A canvas, which is the program's window: in a page neojac makes, or in a page of a browser space the app serves beside it ([below](#a-program-in-a-page)) |

A page loads a library and calls its functions as it calls any other space's, with `await`:

`archwire.jac`:

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space api: native { svc; }
    space site: browser { entry web; pages.*; }
    space calc: wasm { calc; }

    app web { run api; serve site, calc; }
}

graph import {
    calc ++> pages.sum { add }
}
```

`calc.jac`:

```jac
"""The arithmetic the page calls, run in the browser as WebAssembly."""

def:pub add(a: int, b: int) -> int {
    return a + b;
}
```

`pages/sum.jac`:

<!-- example: not checked: a page is a module of a browser space, with JSX and a crossing -->
```jac
"""The page of a sum: the two numbers its URL gives, and their total."""

def:pub page(a: str, b: str) -> JsxPage {
    has total: int = 0;

    async can with entry {
        total = await add(int(a), int(b));
    }

    return <p>{a} + {b} = {total}</p>;
}
```

`/sum/2/3` shows `2 + 3 = 5`. The call runs in the browser: nothing goes to the server.

- The app lists the wasm space under `serve`, beside the browser space whose pages call it. Its
  module is in the bundle as `static/<space>.wasm`, which the page loads from under its own
  space's `base` (`/game/static/<space>.wasm` for a page at `/game/`). A space whose module
  calls anything of its host has a second module beside it, `static/<space>.pausing.wasm`, for
  a browser that cannot suspend one
  ([below](#what-a-wasm-space-takes-from-its-page)).
- An app may serve and run nothing: it is then neojac's server alone, serving its pages.
- A wasm space cannot be in `run` beside native spaces (E5090). A desktop app may run one beside
  its browser space.
- A wasm space whose patterns name no module is E5090.
- What the `wasm32-wasi` target cannot build is refused as it is for any program built with
  `--target wasm32-wasi` (see `neojac docs build`).

### What a wasm space takes from its page

A WebAssembly module reaches nothing but what the page that loads it hands it. A wasm space's
module asks for two kinds of thing, and the page answers both from one object, the space's
**host**:

<!-- example: not checked: a page is a module of a browser space, and a host is the page's own object -->
```jac
import from "@jac/wasm_host" { bind_na_host }

with entry {
    bind_na_host(add, host);
}
```

`bind_na_host(<a function of the space>, host)` names the space by one of its functions. The page
binds the host before its first call of the space, which is when the module is loaded. Once it is,
`host.exports` is the module's exports and `host.mem` its memory.

- **Functions of a C library that is not WASI's.** An import block of any library but `c`, `m`
  and a [library the project provides](../interop/c-libraries-linking.md#a-library-the-project-provides)
  declares functions the module imports: `import from scene { def draw(x: f64, y: f64); }` is
  `host.draw`, called with numbers and answering one. A function the host has none of throws
  when it is called (`the wasm space's host has no draw`), not when the module loads.
- **WASI.** The module's C library is wasi-libc, and the page is its system:

  | The module | Is, in the page |
  |---|---|
  | Its standard output and error | The console, a line at a time |
  | Its clocks, `random` and `sched_yield` | The page's |
  | Its files | `host.files`, each file's path with its bytes. A page written in Jac gives a dict of `bytes`; the host holds it as a `Map` of `Uint8Array`s from when it is bound. Paths are from `/`, written without it: `/assets/pak0.pak` is `assets/pak0.pak` |
  | Its directories | Every directory a file's path passes through, and each path in `host.dirs`, a `Set`, for one that holds nothing yet |
  | `os.environ` | `host.env`, an object of strings |

  A file the module writes, renames or removes is written, renamed or removed in `host.files`,
  where the page reads it; nothing is kept when the page goes. With no host, or a host with no
  `files`, the module has an empty `/`. A call WASI has and a page has no answer for (a socket, a
  link) fails as WASI says an unimplemented one does (`ENOSYS`), which the standard library raises
  as `OSError`.
- **A library the project provides is not the host's, and neither is a C module.** A
  [library the project provides](../interop/c-libraries-linking.md#a-library-the-project-provides)
  is an archive built with [`neojac cc -target wasm32-wasi`](../interop/c-and-cpp.md), and a
  [C module](../interop/c-modules.md) is compiled with the program; both are linked into the
  module. What they leave undefined, the host gives by name, as it gives an import block's
  functions.
- **An `async` function of the host answers later.** The module is suspended in the call until
  the function's promise settles, and the page goes on meanwhile: its events run, its frames are
  drawn. So a module can wait for its page, for the next frame, a time, a file still on its way:

  <!-- example: not checked: a host is the page's own object, in JavaScript -->
  ```js
  export const host = {
      next_frame: async () => { await new Promise((next) => requestAnimationFrame(next)); },
  };
  ```

  **Where the browser can suspend a module, it does**: WebAssembly's JavaScript Promise
  Integration, which Chrome and Edge have. **Where it cannot, the module pauses itself.**
  Safari has no Promise Integration, and neither has the web view a desktop app's window is on
  macOS and Linux, [`neojac code --window`](../toolchain/code.md#in-a-window-of-its-own) and
  the app Neojac among them. There the page loads the space's other module,
  `static/<space>.pausing.wasm`, which an app's build writes beside the first: the same module,
  rewritten so that at a call of its host it can unwind its own stack into its memory and
  return to the page, and rewind to that call when the answer has come. Nothing is asked of the
  program, and it is the same program in both. What differs in the module that pauses itself:

  | What | In the module that pauses itself |
  |---|---|
  | Its size | Larger: about a seventh for a small raylib program |
  | Its speed | The code on the way to a call of the host checks after each call whether the module is unwinding, so it is somewhat slower; code that calls nothing of the host is as it was |
  | A tail call (`return tail`) | A call and a return: each uses a frame of the stack, so recursion that leans on tail calls to go on without end runs out of stack there |
  | How deep it may be when it waits | Its unwound stack is kept in a mebibyte of its memory. A module more deeply in its calls than that stops, saying `the wasm space was too deep in its calls to pause for its host` |

  In either, while a module waits the page may call its functions, and such a call must not
  itself wait: where the module pauses itself the second call stops, saying
  `one call of a space waits at a time`.

  A space whose module calls nothing of its host has nothing to wait for and one module, which
  every browser loads. A module built by a neojac from before the second one was built says so
  in a browser that cannot suspend it (`nor was the space built to pause itself: build its app
  again with this neojac`).

### A program in a page

A wasm space with an `entry` is a program. An app that serves it has a page for it, which
neojac makes: one canvas, and the program's `with entry` code run on it. With
[raylib](../library/raylib.md) (`neojac docs raylib`) one module is a desktop program and that
page:

`archwire.jac`:

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space desktop: native { entry main; }
    space web: wasm { entry main; }

    app game { run desktop; }
    app page { serve web; }
}
```

`main.jac`:

<!-- example: not checked: it opens a window -->
```jac
"""The game's loop: a line of text drawn each frame until the window is closed."""

import from raylib {
    BeginDrawing,
    ClearBackground,
    CloseWindow,
    DrawText,
    EndDrawing,
    InitWindow,
    RAYWHITE,
    DARKGRAY,
    WindowShouldClose,
}

with entry {
    InitWindow(800, 450, "hello");
    while not WindowShouldClose() {
        BeginDrawing();
        ClearBackground(RAYWHITE);
        DrawText("the same loop, in a window and in a page", 190, 200, 20, DARKGRAY);
        EndDrawing();
    }
    CloseWindow();
}
```

```sh
neojac run game       # a window
neojac dev page       # a page, rebuilt as the source changes
```

- **The loop is the one a desktop program writes.** `EndDrawing` waits for the page's next
  frame, and `WaitTime` for its time, each as an async function of the host: the program never
  hands its loop to the page as a callback. It does so in every browser: where one cannot
  suspend a module, Safari for one, the page loads the module built to
  [pause itself](#what-a-wasm-space-takes-from-its-page).
- **The page is at the space's `base`** (`/` unless `[spaces.<name>] base` says another), with
  the title `[spaces.<name>.document]` gives it until the program names its window. `neojac
  code` shows it in the app's card as it shows any page.
- **The page's keyboard is the program's.** The canvas has the focus whenever the page has it:
  when the program opens its window, after a click beside the canvas, and when the page is
  given the focus again, as a frame is by the page that holds it (`neojac code`'s app card,
  made wide or narrow). No click on the canvas is needed for the program to hear a key.
- **When the entry code ends, the page says so** (`The program ended.`), and a program that
  stops on an error says the error.
- **The page's files are the module's own `/`, which starts with what `jac.toml` lists for the
  space.** A program that opens a file of the project (`LoadTexture("assets/hero.png")`,
  `open("levels/one.txt")`) finds it beside the desktop program, and in the page where the
  project says the space carries it:

  ```toml
  [spaces.web]
  files = ["assets", "levels/one.txt"]
  ```

  Each is a file or a directory of the project, a path from its top, and a directory is carried
  whole. The build puts them beside the page (`static/<space>.files/`, under the space's `base`),
  and the page fetches every one before the program's entry runs, saying how many it has, so the
  program opens them by the paths it uses on a desktop. A file that is not listed is not there. A path that names
  nothing, or leads out of the project, and a list for a space that is neither a wasm space with
  an entry nor a browser space, whose page serves its files at the same place
  ([Pages](pages.md#files-a-page-serves)), are E5158. A page of the project's own takes them with `program_files`, and may add
  its own (below).

**A page of the project's own** hosts the program where it has more to show than a canvas, or
more to give the program than the project's files. The program is written as it is for any
page, `space web: wasm { entry main; }`. An app that serves a browser space beside it makes no
page for the program: the browser space's page gives it a canvas and starts it.

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space desktop: native { entry main; }
    space web: wasm { entry main; }
    space front: browser { entry front; }

    app game { run desktop; }
    app site { serve front, web; }
}
```

`front.jac`:

<!-- example: not checked: a module of a browser space, in an app that serves a wasm space -->
```jac
"""The game's page: the canvas the program runs on, and what it says when the program ends."""

import from "@jac/runtime" { mount }
import from "@jac/wasm_host" { canvas_host, program_files, run_program }

async def start {
    files = await program_files("web");
    files["saves/last.txt"] = b"level 3";
    host = canvas_host(
        document.getElementById("game"), {"files": files, "env": {"PLAYER": "pip"}}
    );
    await run_program("web", host);
    document.getElementById("said").textContent = "Thanks for playing.";
}

def Page -> JsxElement {
    return <main><canvas id="game" /><p id="said" /></main>;
}

with entry {
    mount(lambda -> any { return <Page />; }, document.getElementById("root"));
    await start();
}
```

- **`run_program(space, host)` runs the space's entry code on the host**, once for a page. It
  settles when that code has ended, and is refused with what stopped it when it did not end by
  itself. The space is named as the archwire names it.
- **`program_files(space)` fetches the files `jac.toml` lists for the space**, each path with
  its bytes, as the page neojac makes does. The page adds what the project does not hold: a
  file its user chose, or one a native space of the app serves.
- **The same `main` is the desktop program.** A module of its own that holds the loop for the
  page is not needed, and a function of a library space that loops still works as any function
  does.

`canvas_host(canvas, options)` is a host as above, with these options:

| Option | Is |
|---|---|
| `files` | The module's files: each path with its bytes, a dict in Jac |
| `env` | Its environment, an object of strings |
| `sized(width, height)` | Told the size of a window that is not the page's to lay out, when the program opens it and when it changes it |
| `titled(title)` | Told the window's title |

`host.close()` stops telling the module what its user does, once its program has ended.

**What raylib's window is in a page:**

| In the program | In the page |
|---|---|
| `InitWindow(width, height, title)` | The canvas, `width` by `height` pixels. The page neojac makes scales it to fit, keeping its shape |
| `FLAG_WINDOW_RESIZABLE` | The canvas is as large as the page lays it out, and `IsWindowResized` says when that changes |
| `FLAG_WINDOW_HIGHDPI` | The canvas is drawn at the display's pixels, as many to each of the page's as the browser's device pixel ratio, and shown at the window's size. The window's size (`GetScreenWidth`), the pointer and the touches are in the page's pixels, `GetRenderWidth` is the canvas's, and `GetWindowScaleDPI` is the ratio, which follows the page as it is zoomed or moved to another screen: `IsWindowResized` says when it changes. A page in fullscreen keeps it, where a desktop's fullscreen drops it. Without the flag the canvas is the window's pixels, and `GetWindowScaleDPI` is 1 |
| `SetWindowSize` | Resizes a canvas that is not resizable |
| Keys, the pointer, its buttons and the wheel | The canvas's, while it has the focus: a click gives it |
| Touches: `GetTouchPointCount`, `GetTouchPosition`, `GetTouchPointId`, and the gestures | The canvas's, and the page neither scrolls nor zooms under them. The first touch is also the pointer, with its left button down, as on raylib's Android, and the pointer is a touch to the gestures, as on a desktop |
| `SetMouseCursor`, `HideCursor`, `ShowCursor` | The canvas's pointer, each of raylib's shapes as its CSS cursor |
| `DisableCursor` | The pointer is hidden, captured at the user's next click, and let go by Escape |
| `ToggleFullscreen` | The canvas fills the screen, where the browser allows it: soon after a key or a click |
| `SetTargetFPS` | The program waits out the rest of each frame's time. With none, a frame is the display's |
| Sound | The page's audio output, which a browser starts at the user's first key or click |
| Files | The host's `files`, in the page's memory: what the program writes is there until the page is loaded again, and is kept nowhere else |
| `SetClipboardText`, `GetClipboardText` | The browser's clipboard, which the program waits for. A browser writes it for a page that has the focus, and reads it for one whose user allows it, asking them first where they have not said; the program waits for their answer. Where the browser refuses, the log says why, and `GetClipboardText` answers `NULL` (`None`), as a window that finds no text does |
| `OpenURL` | A tab or window of its own, where the browser allows it: soon after a key or a click. A URL with a `'` in it, as on a desktop, and one that is a script (`javascript:`) are not opened; the log says so, and says where the browser opened nothing |
| `IsFileDropped`, `LoadDroppedFiles` | Files and folders dropped on the canvas, put in the host's `files` under `/dropped/<n>/`, a directory for each drop, where the program reads them at the paths it is given |
| `GetKeyName` | The name the browser's map of the keyboard's layout gives the key (`navigator.keyboard`: Chrome and Edge have one), read as the window opens and when the page is given the focus again. In a browser that has none, Firefox and Safari, `""` |
| Gamepads | The browser's, up to four: `IsGamepadAvailable`, the buttons, the sticks and the triggers answer for each, by raylib's own names where the browser knows the gamepad's layout (its `standard` mapping), and by the gamepad's own numbering where it does not. `GetGamepadName` is the name the browser gives. `SetGamepadVibration` shakes one that can be shaken |
| Monitors, the window's place, icon and opacity | Not there: each answers as a window with none does |

A browser shows a page a gamepad only once its user has pressed a button of it, so
`IsGamepadAvailable` is false until then. A page shown in a frame of another site has the
gamepads, the clipboard and the map of the keyboard's layout where the frame allows them
(`allow="clipboard-read; clipboard-write; keyboard-map; gamepad"`), as the App card of
[`neojac code`](../toolchain/code.md) does.

## node

A node space is Jac compiled to JavaScript and run on Node, the one neojac ships. Its imports
resolve as Node resolves them, under Node's `node` condition, so it can use Node's built-in
modules and the project's npm packages:

`api.jac`, the module of `space svc: node { api; }` in `app svc { run svc; }`:

<!-- example: not checked: a module of a node space, with npm imports -->
```jac
"""A greeting, and the platform the server runs on."""

import from "node:path" { join }
import from "node:os" { platform }

obj Reply {
    has text: str,
        parts: list[str] = [];
}

def:pub greet(name: str) -> Reply {
    return Reply(text="hello " + name, parts=[join("a", name)]);
}

def:pub where -> str {
    return str(platform());
}
```

```sh
curl -X POST http://127.0.0.1:8000/__jac/call/svc/api/where
```

```text
{"ok":true,"data":"darwin"}
```

- **It serves** its `:pub` functions, and the untagged ones another space calls (with the
  deployment's key), at `JAC_<APP>_LISTEN`, in the same request and reply form as a native space
  ([Serving a space](server.md)).
- **Its calls of other spaces are awaited**, as in any JavaScript host, and it may call only their
  `:pub` and `:prot` functions and walkers (E1210).
- **Its artifact**, when an app runs it alone, is `dist/<app>/`: the launcher `dist/<app>/<app>`
  that starts it, and beside it `dist/<app>/@app/`, which holds its modules (`.mjs`), Node and
  the project's npm packages. No app's name starts with `@`, so no app is named as a directory of
  what it runs.
- **It keeps a graph of its own**, as a native space does: `root ++> Spot(v=1) ++> Spot(v=2);`,
  `root spawn Look()`, `visit [-->]` and a walker's `reports` work there. Only a walker as an
  endpoint is refused (below).

A node space refuses, with E5090, what Node cannot do yet:

| Refused | Message |
|---|---|
| A `:prot` function | `` `:prot` in a node space `` |
| A walker as an endpoint | `a walker endpoint in a node space` |

**JSX in a node space** is calls of the JSX runtime its `ui` plugin's `[ui.jsx]` names
([UI bindings](ui-bindings.md#a-projects-own-ui-plugin)), which the compiler writes itself: under
`react`, `<ul>{[<Item name={x} /> for x in names]}</ul>` is `jsx("ul", { children: [...] })` of
`react/jsx-runtime`, which renders on the server. A plugin with no `[ui.jsx]` table, as the
standard `none`, refuses JSX (E5178).

A node space may call another space's stream, and reads it with `async for`
([Crossings](crossings.md#calling-a-stream)).

A node space has its own small standard library, as a browser and a hermes space have: `sys`,
`copy`, `math`, and parts of `asyncio`, `io` and `struct`. What else a native program imports by
Python's names (`json`, `os`, `os.path`, `re`, `time`, `random`, `datetime`, `collections`,
`itertools`, `hashlib`, `base64`, `binascii`, ...) is defined by the native runtime, and each use
of it is E1540 (`'match' of re needs the native runtime's own definitions, which a node space
does not provide`). Use Node's modules (`node:path`, `node:os`, `node:crypto`) or npm packages
there instead, and in a page the browser's own ([JavaScript in a browser space](browser-js.md)).

| Module | Works on a JavaScript host | Refused (E1540) |
|---|---|---|
| `sys` | `sys.platform`, `sys.argv`, ... | |
| `copy` | `copy`, `deepcopy` | |
| `math`, `math.integer` | The constants and every function but those refused, with native code's results and errors ([math](../library/math.md)) | `erf`, `erfc`, `fma`, `prod`, `sumprod`; `cmath` |
| `asyncio` | `sleep`, `create_task`, `gather` (`return_exceptions=`), on the host's own event loop. A task is awaited for what its coroutine gives | `run`, a task's methods (`cancel`, `done`, `result`) and everything else: a module's code awaits directly ([Async](../language/async.md#module-code-that-awaits)) |
| `struct` | `pack`, `unpack`, `calcsize` | `unpack_from`, `pack_into`, `iter_unpack`, `Struct` |
| `io` | `StringIO`, `BytesIO`; a class deriving from `io.TextIOBase` that defines `write` | A method such a class inherits (`writelines`) |

## cpython

A cpython space is Jac lowered to Python and run on CPython, the one neojac ships. Its code is
compiled to CPython's code objects with the `.jac` file as their file, so a traceback points at
the Jac source:

```text
  File "main.jac", line 17, in <module>
    fail(0);

  File "main.jac", line 10, in fail
    return 10 // n;

ZeroDivisionError: division by zero
```

What differs from a native space:

- **Imports are CPython's.** `import os;` is CPython's `os`, a Python package from the project's
  environment is imported as Python, and a `.py` file in the space is a module of it, wired in and
  shipped as it is. For `space svc: cpython { api | helper; }` with `helper.py`,
  `helper ++> api { shout }` binds its `shout`, and `helper ++> api;` binds the module,
  read as `helper.shout`. A function in `helper.py` can import a Jac module in the same space
  when it runs. Importing `pkg.child` runs a retained `pkg/__init__.py` before `child.jac`.
  CPython reuses the package after a successful import and retries a failed initializer on
  the next import.
- **A name of Python's `builtins` is Python's.** `compile`, `exec`, `eval`, `breakpoint`, `__import__`,
  and `__builtins__`, which every Python module has, are read and called as Python reads and calls
  them, where nothing of the program declares the name. Natively and on a JavaScript host they are
  unknown names (W2001).
- **`int` is Python's**, with no limit (`2 ** 100` is exact). A sized type (`u8`, `i32`, `i64`)
  keeps its range and raises `OverflowError` past it.
- **An `obj` is a Python class** with the fields, `init`, `postinit`, properties, repr and
  equality a native one has.
- **The entry module runs as `__main__`.**
- **A module's declarations are made in file order**, as Python makes them: each `def` and class
  where its statement stands, among the module's `with entry` code. One that module code above it
  calls is made just above that code, and one a global's value or another module's code reaches
  is made with the module. So `importlib.reload` of a module runs its code again as Python does: a
  `def` below code that raises is left as it was, one above it made anew. Natively and on a
  JavaScript host every declaration is made before any of the module's code. The space's
  loader supplies a `__spec__` for modules loaded at startup and for those first loaded by
  an import. Both support `importlib.reload`.
- **A module is a value**: a name bound to a module, or a submodule named through its package, is
  Python's module object, so `getattr(m, "f")`, `vars(m)` and `mock.patch.object(m, "f", ...)`
  take the module itself, and a dunder the module does not declare (`m.__doc__`, `m.__file__`)
  is Python's read of it. Natively and on a JavaScript host a module is no value (E5090): a native
  module has no object holding its globals, and a JavaScript module's namespace is read-only.
- **A module-level def's default that reads a global bound once is Python's own default value**,
  made with the def, so `inspect.signature` shows it; every other default is made at each call,
  as on every host ([A default made once](../interop/python-classes.md#a-default-made-once)).
- **A static written through a subclass is the subclass's own attribute**, as in Python; on every
  other host it is E1640 ([Static fields](../language/fields.md#static-fields)).
- **A file cannot be imported by path** (E5090).

Walkers, nodes and edges work as they do natively. A cpython space with no `entry` serves exactly
as a native one does: its functions, streams and walkers with their callers' roots, each call on a
thread of its own, its graph kept in SQLite, accounts and `:prot`, `by`, scheduled functions
and jobs. A call it makes of another space blocks until the reply, and a stream it calls is read
with `for`, as in a native one ([Crossings](crossings.md)).

`neojac emit-py <space> -o <dir>` writes a cpython space's code objects and, in `<dir>/py/`, each
Jac module as Python source. Python files kept in the project travel with the space at their
import paths under `<dir>/`, with their source encoding and line endings intact. The compiler
follows the project's import wires through these files and includes package initializers. A
function-local import still runs only when Python reaches it.

An app that runs a cpython space alone is `dist/<app>/`: the launcher `dist/<app>/<app>`, and
beside it `dist/<app>/@app/`, which holds the code (`@app/py/`, `@app/__main__.py`), CPython
(`@app/python3.15`, with the library it is, `libneojac-python`, beside it) and its home (the standard library compressed in `@app/lib/python315.zip`,
the project's packages in `@app/lib/python3.15/site-packages`). On Windows the home is laid out as
CPython's is there: `@app/python315.zip`, and the packages in `@app/Lib/site-packages`.

## Other hosts in a native app's process

A native app may run one cpython space and one node space beside its native spaces, in its own
process. The app's program embeds CPython and Node and starts each space from its code, which the
artifact keeps beside the program in `spaces/<space>/` (`JAC_<SPACE>_CODE` names another
directory):

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space api: native { front; }
    space ml: cpython { model; }
    space js: node { tools; }

    app web { run api, ml, js; }
}
```

- The calls between them are carried inside the process, each way, serialized as a request is.
- The app serves the endpoints of all three at its one address:
  `/__jac/call/ml/model/where` reaches the cpython space.
- **A stream is carried inside the process too.** A call there is answered whole, so a stream
  crosses as one its reader pulls: each item is asked for as the reader takes it, in every
  direction (the app's spaces reading the cpython or the node space's stream endpoints, and
  those reading the app's), and a reader that leaves early closes it. The app serves a carried
  space's stream endpoint as it serves its own, each item an event as it is made.
- **The node space answers one call at a time.** Node runs on the thread that started it, the
  program's first, which in a serving app is the server's loop. A call of the node space from
  another thread (an endpoint's call has a thread of its own) is made by the loop for it, and the
  calling thread waits for the answer. In a program with an `entry`, which has no loop until it
  calls `serve()`, a call of the node space from any thread but the first raises `RuntimeError`.
- The cpython space keeps its graph in a store of its own, under the app's data directory
  ([An app's data](data.md)). Its scheduled functions run on the app's loop, and its jobs in
  copies of the app's program.
- A program with an `entry` starts such spaces too, before its entry's code runs.

Two cpython spaces, or two node spaces, in one app's process are E5090.

## hermes

A hermes space is a phone app on React Native. Its `entry` module's `app` function is the app's
root component, and its components use React Native's elements:

<!-- example: not checked: an entry is a module of a hermes space, with JSX and a crossing -->
```jac
import from "react-native" { Text, View }

def:pub app -> JsxElement {
    has reply: str = "";

    async can with entry {
        reply = await ping();
    }

    return <View><Text>{reply}</Text></View>;
}
```

- `@jac/mobui` re-exports React Native's common elements (`View`, `Text`, `Pressable`,
  `ScrollView`, `TextInput`, `Image`, `FlatList`, `StyleSheet`, ...) from `react-native`. A space
  that imports it needs `react-native` among its npm packages, whatever its host and its `ui`
  plugin, and whether the runtime's `mobui` is JavaScript or ported to Jac: the import is E1650
  otherwise. A module no space holds can import them and be shared with a browser space that has
  `react-native` among its packages and whose Vite configuration aliases it to `react-native-web`
  (`resolve: { alias: [{ find: /^react-native$/, replacement: "react-native-web" }] }`).
- Lowercase tags are E1221, and text directly in a `View` is E1220.
- Its globals are React Native's, typed from React Native's own declarations in the space's npm
  tree, whether or not a module imports `react-native`: the timers (`setTimeout`, `setInterval`
  and their `clear`s), `requestAnimationFrame`, `fetch`, `console`, `XMLHttpRequest`,
  `WebSocket`, `URL`, beside the language's own (`JSON`, `Promise`, `Date`, `Math`,
  `globalThis`). A browser's names are not among them: `document` and `window` are W2001.
- **It keeps no graph.** It may make a node and read its `jid` (a node that crossed from another
  space carries its own), but `root`, a connect, a `spawn`, an edge reference and a walker's
  `report` or `visit` are each E1540 (`a connect needs a graph, which a hermes space does not
  provide`). The graph is the spaces' it calls.
- Its `sys.platform` is the device's, as Python names it: `android` or `ios`. It is `web` where
  the app is shown as a page, which Expo's dev server does for a browser
  ([UI plugins and bundlers](ui-bindings.md#expo)).
- The app calls each space it reaches directly, at the URL `[apps.<app>.remote]` gives it, baked
  into the bundle. A signed-in session's token lasts as long as the app's process.
- A stream it calls is read with `async for`, as in a browser. React Native's `fetch` gives no
  body to read as it arrives, so the stream is read from an `XMLHttpRequest`'s progress.
- Its bundler is Expo, and its artifact is `dist/<app>/`: the app's bundles for Android and iOS,
  and `<app>.apk`, the app an Android phone installs, where the Android SDK is at hand.
  `neojac run <app>` puts it on a connected phone or an emulator and starts it
  ([UI plugins and bundlers](ui-bindings.md#expo)).

## Desktop apps

An app that **runs** a browser space is a desktop app: the space in a window of its own.

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space api: native { svc; }
    space site: browser { entry web; pages.*; }
    space calc: wasm { calc; }

    app web { run api; serve site, calc; }
    app desk { run site, calc; }
}
```

```toml
[apps.desk.remote]
api = "https://api.example.com"

[apps.desk.window]
title = "Hello"
width = 900
height = 600
```

- Its program is `show()` ([An app's program](#an-apps-program)). The process that was started
  is the window: the one the Dock and the taskbar hold. Before it shows the window it starts the
  program again as its server, with the same arguments, which serves the space's bundle on a
  loopback port only the two know. The pages' calls go through that port to the spaces the app reaches, as a served app
  forwards them ([Crossings](crossings.md)). An app that runs no native space signs its user in
  with the first space it reaches.
- The app ends when its window closes, with status 0, and its server with it. The server ends
  whenever the window's process does, however it ended, killed included.
- When the server ends first, the window's process ends too, with status 0 if the server's was 0
  and 1 otherwise, and says `<app>: its server was stopped by signal <n>` for a server a signal
  stopped, and `<app>: its server ended with status <n>` for any other status but 1, with which
  the server has said why itself.
- Where the window cannot be shown, the app says why and ends with status 1.
- Its build is what its platform installs: a Debian package, a setup program or a disk image in
  `dist/`, of its program with its pages inside it ([Installing a desktop app](installing.md)).
  `neojac run` and `neojac dev` run the program itself.

`[apps.<app>.window]`:

| Key | Default |
|---|---|
| `title` | The app's name. The window has it until its page has a title of its own (`<title>`, `document.title`), and the page's from then on |
| `width`, `height` | 1280, 860 |
| `min_width`, `min_height` | 640, 480 |

The window is the platform's own web view, shown with the
[`webwindow`](../library/webwindow.md) module: WKWebView on macOS, WebKitGTK 4.1 on Linux, WebView2 on Windows. It
has that module's standard menus (Edit, View and Window), in the menu bar on macOS, where the app
also has its icon in the Dock and quitting it closes the window, and in a bar of its own on Linux
and Windows. It opens where it was and as large as it was when the app was last closed
([webwindow](../library/webwindow.md#where-a-window-was)). Where the window cannot be shown the app says
`this app's window cannot be shown:` with the reason, and ends with status 1:

| Platform | Reasons |
|---|---|
| macOS | `there is no desktop session to show a window in` |
| Linux | `GTK 3 and WebKitGTK 4.1 are not installed`, `there is no display to show a window on` |
| Windows | `the WebView2 runtime is not installed`, `there is no desktop to show a window on` |

**Menus of its own, a second window, or files dropped on a window** take a program that uses
[`webwindow`](../library/webwindow.md) itself: an app with an `entry` whose code calls `serve()` on
another thread, opens a `webwindow.Window` at the address `listening` is given for each window,
and calls `webwindow.run()` on its main thread
([The loop](../library/webwindow.md#the-loop-and-the-programs-other-threads)). A program with an
`entry` keeps no graph ([An app's program](#an-apps-program)), so such an app keeps its data itself:
in files, or a SQLite database ([sqlite3](../library/sqlite3.md)), in a directory of its own.

### One program, with a server or without

A desktop app may work two ways from one program: against a server, or alone on its machine, with
the server's spaces in its own process. Each way is an **arrangement** of the app, a profile of
the archwire, and `profiles` in `jac.toml` puts them in one artifact
([Building apps](building.md#several-arrangements-in-one-artifact)):

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space api: native { svc; }
    space site: browser { entry web; pages.*; }

    app web { run api; serve site; }
    app desk { run site; }
}

graph spaces local {
    app desk { run site, api; }
}
```

```toml
[apps.desk]
profiles = ["default", "local"]

[apps.desk.remote]
api = "https://api.example.com"

[auth]
local_users = true
```

- `neojac build desk` makes one program that is either. It starts as `default`, the first
  listed: the pages' calls of `api` are forwarded to `https://api.example.com`. As `local` it
  runs `api` itself, and keeps its graph and accounts in the app's data directory
  ([An app's data](data.md)).
- A page asks which arrangement it is in with `jacArrangement()`, and chooses one with
  `jacUseArrangement(name)`, from `"@jac/runtime"` ([Pages](pages.md#the-apps-arrangement)).
- When one is chosen, the window closes and the program starts again in its own place as that
  arrangement: with the same process id on Linux and macOS, and on Windows, which has no such
  call, as a new process. The choice is kept in the data directory, so the app starts as it the
  next time too. The page is signed in to no one after the change.

### Local users

`local_users = true` in `[auth]`, a setting of the `auth` abstraction that its plugins honour,
makes the people at the machine the app's users, with no password between them and it. It applies
where the window's program runs spaces of its own: in the example above, in the arrangement
`local`. As `default`, the app has no local users, and its user signs in to the server's accounts
([Pages](pages.md#signing-in)).

- **A local user is a name.** `sign_in()` asks who is there, offering the names it knows, and
  signs the page in as them. The first time, it makes the account `local:<name>`, which no
  password signs in to.
- **Each has a root of their own**, as every account does: `root` in a `:prot` endpoint is the
  current user's.
- **The current user is kept** in the data directory (the file `local-user`), so the app opens
  as them the next time: `sign_in()` then signs the page in at once. `sign_out()` makes the
  current user no one.
- **A name** is 1 to 256 characters, with the spaces around it dropped.

## Where the language differs by host

These are the differences by design. Anything else a program does differently on another host is a
defect.

| Host | Differs from native code |
|---|---|
| `cpython` | An `int` is Python's, with no limit ([Numbers](../language/numbers.md)) |
| `cpython` | A generator, a coroutine and an async generator print as CPython's own, naming the function and its address (`<generator object count_to at 0x1206c4d40>`); natively `<generator object>` |
| `cpython` | A dict whose keys change under a loop over it, its size the same, is found out by CPython's rule. Natively, removing any key but the newest leaves a hole the loop stops at: its next step raises `RuntimeError: dictionary keys changed during iteration`, and removing the newest key and adding another walks on. CPython walks on past some such changes and raises at the end of others: in `{"a": 1, "b": 2, "c": 3}`, removing `"b"` and adding `"z"` when the loop is at `"a"` raises natively and walks `a, c, z` on cpython. A change of size raises `dictionary changed size during iteration` on both |
| `cpython` | An `any` holding a list, dict or set taken as a typed one (`list[int]`) is the same container whenever no item has to change; natively it is always a new one |
| `cpython` | `b"%x" % 17` gives `b"11"`. A `bytes` or `bytearray` format uses CPython's conversion rules and returns the same kind of buffer |
| `cpython` | Concatenating lists with different item types gives a new `list[any]`. The items keep their types and identities. [Extending a list in place](../language/types-any.md) still checks its item type |
| `cpython` | `list[int]` is CPython's alias of `list`, so `type([1]) is list[int]` is `False`; natively `True` |
| `cpython` | An `assert`'s message may be any object, as Python's may: `assert ok, (n, "small")` raises `AssertionError` with the tuple. Natively the message is a `str` (E1001) |
| `cpython` | `del` of a module's own global, function or imported name deletes it, as Python's `del` does ([Variables](../language/variables.md#del)); natively it is E0083 |
| `cpython`, `node`, `browser`, `hermes` | A class declared in a code body (a function, a method, a `with entry` block) is made where its statement runs, a new class each time, as Python makes one ([A class in a code body](../interop/python-classes.md#a-class-in-a-code-body)); natively it is E5176, and a class is declared at a module's top level. In a cpython space its methods may read the body's names, as Python's closure does. A JavaScript host accepts a local base of type `any` but refuses a method or field that captures a local (E5177) |
| `node`, `browser`, `hermes` | A dict whose keys change under a loop over it, its size the same, is walked as JavaScript walks a `Map`: on, past a removed key and through an added one, where native code raises `dictionary keys changed during iteration` for a key removed from the middle. A change of size raises `dictionary changed size during iteration`, as on every host |
| `node`, `browser`, `hermes` | A whole float held in an `any` is an int: `a: any = 2.0` prints `2`, `-0.0` prints `0`, and `[1, "two", 3.0]` of anys prints `[1, 'two', 3]`. A `float`-typed value prints as natively (`2.0`) |
| `node`, `browser`, `hermes` | An `int` is a JavaScript number ([Numbers](../language/numbers.md)) |
| `node`, `browser`, `hermes` | What `math` asks the C library for natively (`sin`, `exp`, `log`, `pow` and the like) is JavaScript's own there, and a result may differ from native code's in its last digit. `sqrt`, the functions of a float's bits (`frexp`, `nextafter`, `ulp`), `fsum`, `hypot` and the integer functions give the same |
| `node`, `browser`, `hermes` | A `str` is JavaScript's UTF-16 text, which cannot hold a surrogate pair apart: a str literal that holds one, `"\ud83d\udc4d"`, two code points natively and on cpython as in Python, is refused (E5221), and two surrogates joined as the program runs (`chr(0xd83d) + chr(0xdc4d)`) are the one character they stand for, `"\U0001f44d"`, of length 1 ([Strings](../language/strings.md#str)). A lone surrogate is held as on every host: its `repr` escapes it (`'\ud83d'`), and encoding it raises `UnicodeEncodeError` but under `surrogatepass`. `neojac port` marks a Python literal containing two such code points as unresolved in a [draft](../toolchain/port.md) (E4005). It writes a lone surrogate with its escape |
| `browser`, `hermes` | A `File` holds what the page has, and is sent when a call carries it: `File(source)` takes a `Blob` or bytes, and `read()` is awaited ([Files](files.md#in-a-page)) |
| Every host but native and wasm | Owners, borrows and memory regions are checked, then erased: values are freed by the host's own collector, `region_of` gives `None`, and on a JavaScript host `__del__` never runs ([Memory](../language/memory.md), [Memory regions](../language/memory-regions.md)) |

## What is rejected

| Code | Cause |
|---|---|
| E1226 | A host that is not one of the six |
| E1540 | In a cpython, node, browser or hermes space: a use of C, a C function, record or global ([C libraries](../interop/c-libraries.md)). In a node, browser or hermes space: a standard-library module or function only the native runtime defines (`'erf' of math`, `'run' of asyncio`). In a hermes space: anything that needs a graph. In a browser, hermes or node space: a stdjac name, built in or imported, whose module needs the native runtime (`stdjac.remote`, `stdjac.graph`, `stdjac.plan`, and the modules of the server's words: `stdjac.auth`, `stdjac.jobs`, `stdjac.limits`, `stdjac.routes`, `stdjac.schedule`, `stdjac.static_files`) |
| E1210 | A browser, hermes or node space calls an untagged function or walker of another space |
| E1220, E1221 | Text or a lowercase tag React Native does not show |
| E5178 | JSX in a space whose `ui` plugin has no `[ui.jsx]` table |
| E2356 | An app whose program imports `show` and that serves no page to show |
| E5090 | In a node space: `:prot`, a walker endpoint. In a cpython space: `show`. In a node or wasm space: `serve` and `show`. In a cpython space: an import by path. In a node or wasm space: `File` and `@accepts` ([Files](files.md#by-host)). In an app: a wasm space in `run` beside native spaces, a wasm space naming no module, two cpython or two node spaces in one process, an app that neither runs nor serves a space, an app whose `profiles` hold no arrangement that runs every space the others run |
