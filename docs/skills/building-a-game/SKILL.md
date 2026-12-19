---
name: building-a-game
description: Use when making a game or anything that draws in a window of its own - a platformer, a shooter, a puzzle, a simulation, a visualiser - with raylib, as a neojac project that is one desktop program and one page in the browser from the same main.jac, laid out in layers, tested without a window, and run from neojac code's Apps card. Also covers connecting a browser game or a native Vulkan frame graph to Game Studio.
---
# Building a game

## When to use this

Use it when what is asked for is played or watched in a window: "a game like ...", "an
animation", "a simulation I can see", "a level editor". The game is a neojac project whose one
`main.jac` is a desktop program and a page in the browser, drawn with
[raylib](../../library/raylib.md) (`neojac docs raylib`).

For a page of forms, lists and buttons use `pages-and-components` instead, and for a server use
`building-an-app`.

## For a Game Studio project

For a native GPU game, start with `examples/perihelion` and
[Connecting a native viewport](../../toolchain/code.md#connecting-a-native-viewport).
Keep simulation buffers on the device across compute and draw passes. Inspect the
bindings and per-pass timings in Studio. Advertise only commands the game can
execute. Verify both standalone play and the desktop viewport, including pause,
resize, selection and stopping. Test shader output against known data before
measuring a release build on the target GPU.

For live scene inspection in a browser space, follow
[Connecting a game](../../toolchain/code.md#connecting-a-game) and the Greywake
example in `examples/greywake`. Add the `libraries/gameview` path package to the
project. Derive object ids, positions, events and tracks from the simulation.
Keep the simulation on a fixed tick, record input per tick and replay from a
known starting state. Keep renderer measurements separate from simulation time.
Use the viewer's discovered Studio controls when Follow is on. Verify an actual
run, rewind to a known tick and compare a saved take after making a change.

For multiplayer, keep the clock on the server. Advertise the operations that
are currently available and reject time changes while connected. Keep room
credentials out of snapshots. Include the participants' input histories in a
capture and verify that replay still works after closing the room. See the
Greywake race service and the `network`, `crew`, `physics` and `streaming`
fields in its inspection snapshot.

The following steps cover a shared raylib desktop and browser game.

## Before you start

- **Make an original game.** "Like" a known game means its genre and feel: your own name,
  characters, art and levels.
- **raylib is already there.** `import from raylib { InitWindow }` needs no install, no
  declaration and no line in `jac.toml`. Its functions, records and constants are raylib 6.0's
  own names.
- **Draw in code unless the game has art.** Shapes, text and images made in code
  (`GenImageColor`, `LoadTextureFromImage`) need no file. A game that opens files (images,
  sounds, levels) keeps them in a directory of the project and lists it for the wasm space, so
  the page has them as the desktop program does: `[spaces.web]` with `files = ["assets"]` in
  `jac.toml`. A file that is not listed is not in the page.
- **Three rules of the language that a game meets at once:**
  1. A record's `float` fields and raylib's results are `f32`; Jac's `float` is 64 bits.
     Keep the game's own numbers `float` and write no conversion: an `f32` widens to meet a
     `float` (`self.x += self.speed * GetFrameTime();`), and a `float` given to a raylib
     function or to a record's field is rounded to it (`Vector2(x=x, y=y)`). Only a variable
     you annotate `f32` wants `f32(...)` of a `float` (E1001), so do not annotate one unless
     you lend it to C: `level: f32 = 0.5; SetShaderValue(shader, at, &level, kind);`.
  2. Many natural names are reserved (E0013), for a variable, a parameter or a field: `edge`,
     `node`, `walker`, `root`, `entry`, `exit`, `here`, `spawn`, `visit`, `wait`, `skip`,
     `flow`, `match`, `case`, `switch`, `default`, `report`, `test`, `type`, `set`, `by`. Say
     `brink`, `tile`, `hero`, `start`, `gate`, `born`, `pause`, `kind`; and for two points
     `x1, y1, x2, y2`, since `bx, by` ends in one.
  3. Tests go in a `test/` folder beside their module, `play/test/game.test.jac` for
     `play/game.jac` (one at the project's top is `cannot read game.jac`); bodies go in the
     impl annex (`writing-jac`, step 2). `neojac fmt --fix .` moves what is misplaced.

## Steps

### 1. Lay the project out in layers

Keep what the game *is* apart from how it is drawn. Only the top layer imports raylib, so the
rules can be tested with no window.

| Layer | Holds | Imports raylib |
|---|---|---|
| `world` | The level: tiles, the stages' maps, what is solid | No |
| `play` | The rules: the hero, enemies, physics, score, the game's state and its one `advance(input, dt)` | No |
| `screen` | Drawing each thing, the HUD, and `main`: the window, the keys, the loop | Yes |

`jac.toml`:

```toml
[project]
name = "lantern-run"

[test]
directories = ["."]
```

`archwire.jac`. Write the spaces and apps first, then place and wire each module as you write it
(`starting-a-project`, "Wire the modules").

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph layers {
    """The level: its tiles, the stages' maps, and what is solid."""
    layer world { world.tiles | world.stages; }
    """The rules: the hero, the physics and the game's state, stepped by its advance(input, dt)."""
    layer play { play.hero | play.physics | play.game; }
    """The window: each thing drawn, the HUD, and main, which reads the keys and runs the loop."""
    layer screen { screen.draw | screen.hud | main; }
}

graph spaces {
    space desktop: native { entry main; }
    space web: wasm { entry main; }

    app game { run desktop; }
    app page { serve web; }
}

graph import {
    edge Terrain: world --> play;
    edge State: play --> screen;

    world.tiles ++> play.physics { Level, is_solid }
    play.game ++> main { Game, Pad }
}
```

`space desktop` and `space web` name the same `main`: one source, two programs.

### 2. Write the loop once

`main.jac`:

<!-- example: not checked: it opens a window, and needs the project's own modules -->
```jac
"""The window and its loop: the keys read into a Pad, the game stepped by the frame's time, and the frame drawn."""

import from raylib {
    BLACK,
    BeginDrawing,
    ClearBackground,
    CloseWindow,
    EndDrawing,
    GetFrameTime,
    InitWindow,
    IsKeyDown,
    IsKeyPressed,
    KEY_LEFT,
    KEY_RIGHT,
    KEY_SPACE,
    LOG_WARNING,
    SetTargetFPS,
    SetTraceLogLevel,
    WindowShouldClose,
}

with entry:__main__ {
    SetTraceLogLevel(LOG_WARNING);
    InitWindow(800, 480, "Lantern Run");
    SetTargetFPS(60);
    game = Game();
    while not WindowShouldClose() {
        pad = Pad(
            left=IsKeyDown(KEY_LEFT), right=IsKeyDown(KEY_RIGHT), jump_now=IsKeyPressed(KEY_SPACE)
        );
        game.advance(pad, GetFrameTime());
        BeginDrawing();
        ClearBackground(BLACK);
        draw_frame(game);
        EndDrawing();
    }
    CloseWindow();
}
```

- This loop runs as it is in the page: `EndDrawing` waits there for the page's next frame.
  Never write a second loop, a frame callback or a different entry for the browser. A page of
  your own around the game (HTML beside the canvas, files the player gives) is a browser space
  that starts this same program with `run_program`: `neojac docs hosts`, under "A program in a
  page".
- What the program writes in the page (a save, a best score) is in the page's memory, and gone
  when the page loads again: the "Files" row under "A program in a page" in `neojac docs hosts`.
  To keep it, a page of your own keeps it (in `localStorage`, say) and gives it back in
  `run_program`'s `files`.
- Read the keys in `main` into a small record of the game's own (`Pad`), so that `play` never
  imports raylib and a test can press keys by making one.
- Step the rules by time (`dt`), in fixed small steps if they are physics, so the game plays
  the same at any frame rate.
- Start on a key a page receives without a click being lost: say on the title screen which key
  starts, and take Enter or Space.

### 3. Check, test, then look

Run these after each layer, not only at the end:

```sh
neojac fmt --fix .       # the one layout; moves bodies and tests where they belong
neojac check             # every error of the project, with its code
neojac test              # the rules, with no window
neojac build             # both apps, into dist/
```

Test the rules through `play`: make a `Game`, feed it `Pad`s and steps, and assert where the
hero is, what was collected, that a stage can be crossed. That is where a game's mistakes are,
and it needs no screen.

To see a frame without putting a window on the user's screen, look at the page:

```sh
neojac dev page --listen 127.0.0.1:8123 &          # serves the page, rebuilding as you edit
neojac browse open http://127.0.0.1:8123/
neojac browse press Enter
neojac browse keydown ArrowRight
neojac browse screenshot /tmp/frame.png
neojac browse keyup ArrowRight
neojac browse close
```

- After an edit, `neojac dev` builds again, which takes some seconds, and prints `starting page
  again`, then `listening on` once the new page is served. The browser still shows the old one:
  `neojac browse reload` after `listening on`, then look.
- The browser session is your own: an agent `neojac code` started has one of its own, which
  these commands use and `close` ends, and it cannot reach another's. Stop the server you
  started by its own process id, not by a pattern that matches others.
- A key reaches the game while the canvas has the focus, which it takes when the page opens and
  at a click. Hold a key across frames (`keydown`, then `keyup`): one pressed and released
  inside a single frame is never seen held.
- Running `neojac run game` opens a real window on the user's desktop. Do it once, at the end,
  if at all.

### 4. Hand it over

The user is looking at the project in `neojac code`. Tell them what the game is and its
controls, and that it is in the **App** card at the top right of the picture: **Run** on `page`
plays it there, and **Run** on `game` opens it in a window. Give `neojac dev page` and `neojac
run game` as the same two from a terminal. Say plainly what you did not verify.

## What a correct result looks like

- `neojac check` prints nothing, `neojac fmt --check .` passes, `neojac test` passes, and
  `neojac build` writes `dist/game-<platform>` and `dist/page-<platform>`, each one program
  (`.exe` on Windows); the page's files are inside `page`'s.
- The page shows the game, a held arrow key moves the hero, and no error is in
  `neojac browse errors`.
- `archwire.jac` has the three layers, the two spaces on one `main`, the two apps, and a wire
  for each name a module takes from another. Nothing below `screen` imports raylib.
- No file outside the source is needed to run it.

## Mistakes to expect

| Seen | Cause |
|---|---|
| E1001 `expected f32, found float` | A variable annotated `f32` was given a `float`: drop the annotation, or write `f32(...)` |
| E1328 `borrows mutably; lend it with &mut` | `&x` given to a raylib function that writes through the pointer: `UpdateCamera(&mut camera, mode)` |
| E0013 `'edge' is a keyword` | A reserved word as a name: rename it |
| E1145 `module 'raylib' has no ...` | Not a name of raylib 6.0: `neojac docs raylib` |
| E1452 `'s' is Spark, ... and is bound here to Shot` | One local name for two types, often a loop variable used again: a local has one type, so name each (`spark`, `shot`) |
| The page stays on its title screen | The start key was pressed and released inside one frame, or the canvas has no focus: click it, then hold the key |
| The game works in the window and the page is blank or stops | It opens a file the page does not have: list it in `jac.toml`'s `[spaces.<space>] files` |

## Where to look things up

- `neojac docs raylib`: the module, its types in Jac, a window and a page from one source.
- `neojac query hover main.jac:<line>:<column>` on a raylib name you have imported: its
  parameters and result, as Jac has them. There is no need to find raylib's header.
- `neojac docs wasm`: a program in a page, and what raylib's window is there.
- `neojac docs archwire`: layers, wires, spaces and apps.
- `neojac skills starting-a-project`, `neojac skills testing-and-formatting`,
  `neojac skills resolving-diagnostics`.
- raylib's own [cheatsheet](https://www.raylib.com/cheatsheet/cheatsheet.html) for what each
  function does.
