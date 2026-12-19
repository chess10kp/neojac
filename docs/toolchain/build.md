---
description: neojac build for a program, what a program is (a Jac, C, C++, Rust or Python file, or a directory's manifest), every option it takes, what it writes, release builds, cross-compiling to other platforms and WebAssembly, and how the runtime and toolchain are found.
keywords: cross-compiling, cross-compile, wasm32-wasi, wasi, linux-x86_64, linux-aarch64, macos-aarch64, macos-x86_64, windows-x86_64, x86-64-v2, x86-64-v3, x86-64-v4, release build, debug map, vectorize
---
# build

`neojac build` compiles a program into one native executable. The program is the main module you name and every module it imports, compiled with neojac's runtime. The executable needs nothing installed where it runs.

```sh
neojac build hello.jac -o hello
./hello
```

`build` has two forms. This page is the first:

| Form | Builds | Documented in |
|---|---|---|
| `neojac build [<program>...] -o <out> [<option>...]` | A program: the one a Jac main module starts, or a C, C++, Rust or Python program; or several Jac programs in one executable | This page |
| `neojac build [<app>...] [<option>...]` | The apps of the Jac project in this directory, each into `dist/` | [Building apps](../apps/building.md) |

Which form runs is decided by the arguments. In a Jac project, a name with no extension or path in it is an app's; anything else names a program.

**A Jac project is built by its apps, and by nothing else.** Its `archwire.jac` says what it builds, and a module of it is not built by its path ([below](#a-module-of-a-project)).

## What a program is

A program is a file, known by its extension, or a directory, known by the first manifest it holds. With none named, it is the directory the command runs in.

| Named | The program |
|---|---|
| `main.jac` | The Jac program that main module starts |
| `hello.c`, `hello.cc`, `hello.cpp` | A C or C++ program of one file, built with its language's standard library ([C and C++](../interop/c-and-cpp.md)); a file that a C module's table of its project lists builds that module's program, with the table's flags and the files it lists |
| `hello.rs` | A Rust program of one file ([Rust](../interop/rust.md)) |
| `hello.py` | A Python program of one file, built into the directory `-o` names: the program, the CPython it runs on with its standard library, and a launcher of the program's name |
| A directory with a `jac.toml`, or an `archwire.jac` that declares spaces | The Jac project's apps ([Building apps](../apps/building.md)) |
| A directory with a `Cargo.toml` | The Rust package |
| A directory with a `cmodule.toml` | The C module, whose sources define `main`, with the project's C modules `archwire.jac` wires its files to; an extension built from the module links those too |

A manifest named itself (`app/Cargo.toml`) is the program of its directory. `-o` and `--release` are every program's options, and `--target` a C program's and a C module's too ([C modules](../interop/c-modules.md#building)); the others are a Jac program's.

```sh
neojac build hello.c -o hello
neojac build adder -o adder --release     # the Rust package in adder/
neojac run hello.rs                       # build it, then run it
neojac run -- input.txt                   # the Rust package in this directory, with an argument
```

`neojac run` builds a program as `build` does, in its project's `.jac/build/` unless `-o` says where, then runs it with what follows `--` and exits with its status. A Jac module that a `cpython` or a `node` space of its project holds runs on that space's host, as `__main__`: `neojac run scripts/gen.jac` of a module of `space oracle: cpython { scripts.gen; }` builds the space's program with that module as its entry, whatever entry the space names (a space with none too), and runs it on CPython. It takes the options of a build for this machine that is then run: `-o`, `--release`, `--cpu`, `--gui`, `--icon`, `--monitor` and `--memory`. One it does not take is named with the command that does: ``it has no option '--lib' (`neojac build` and `neojac check` have it)``. A module of the runtime a space runs on (`rt/hosts/js`, `rt/hosts/py`) is no program, and naming one is [E5278](../reference/diagnostics/e51-2.md#e5278).

What is no program is refused: a file of another extension (E5150), a directory with none of the manifests (E5151), a Jac project that declares no app (E5152), a Jac file that is a module of a project (E5153), and a plugin, a library, an abstraction or a contract, which the programs that use it build (E5184). A Python project (`pyproject.toml`), an npm package (`package.json`) and a JavaScript or TypeScript file are recognized and refused until their builds are made (E5090).

### A module of a project

A Jac file is built by its path where no project holds it:

- with no `jac.toml` in its directory or above it: a program of one file, or of a directory of files that import each other;
- in a project of `kind = "fixtures"`, the programs written to exercise a compiler;
- under a directory the project's `[project] exclude` lists, or in its `.jac/`.

A module of a project is not, and naming one is E5153. The project's `archwire.jac` declares the program its main module starts, as a native space whose `entry` is that module and an app that runs it:

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space cli: native { entry main; }

    app cli { run cli; }
}
```

```sh
neojac build cli -o cli --release         # the app, where -o says
neojac run cli -- input.txt               # build it, then run it
```

An app's program takes this page's options but `--lib` and `--c-archive` ([Building apps](../apps/building.md#an-apps-program-takes-a-programs-options)). Those two make a library of a module and not a program, so they name the module by its path in a project too, as an extension module of `[extensions]` is named. `neojac check` and `neojac test` take a file wherever it is.

## What a build does

1. Loads the main module and everything it imports, with their annexes ([Projects](projects.md)).
2. Checks the whole program: syntax, names, types, ownership, the memory profile's contract, and the [lint rules](lint.md) the project keeps, so a comment in one of the project's modules stops the build. Any error stops the build, after every error of that phase is reported ([check](check.md)). A build does not check `test` blocks; `neojac check` does.
3. Makes again only the units an edit changed, or that read something of them that changed, takes every other from the [store](store.md#how-a-build-decides-what-to-make-again) as an earlier build made it, and links.

On a terminal it shows the step it is at and ends with `✓ Built hello in 1.94s`. Run again with nothing changed, it does nothing and says `✓ hello is up to date`. Not on a terminal, a build that succeeds prints nothing ([Projects](projects.md#what-neojac-shows-while-it-works)).

The exit status is 0 when the output was built or was up to date, and 1 otherwise.

## Options

| Option | What it does |
|---|---|
| `-o <out>` | The file to write. Required |
| `--release` | Inline more across modules: faster code, from a build that takes longer |
| `--target <platform>` | Build for another platform |
| `--cpu <processor>` | Compile for a processor newer than the platform's baseline |
| `--lib` | Build a C-ABI shared library of the main module's `:pub` functions and globals |
| `--c-archive` | Write the program's C modules as a static library; the program is not built |
| `--gui` | Build a Windows program of the GUI subsystem, which starts without a console |
| `--icon <png>` | Give a Windows program its icon, made from a square PNG of at least 512 pixels a side |
| `--monitor` | Have a program using Python fire `sys.monitoring`'s events, for profilers and coverage |
| `--memory <profile>` | The memory profile: `managed`, `rc` or `nogc` |
| `--emit-ir <file>` | Also write the program's LLVM IR |
| `--explain` | Say what the build made and what it took from the store, and why: a line for each unit, each part of code, and each thing of C or Rust ([the store](store.md#what---explain-says)) |
| `--carried` | Make what a build takes of what neojac carries, for these settings, into the store, and no program ([the store](store.md#what-a-release-carries-made)) |
| `--diagnostics <form>` | How diagnostics are written on stderr: `human` (the default), or `json`, one record a line ([check](check.md#diagnostics-as-json)) |
| `--profile <profile>` | For app builds only: see [Building apps](../apps/building.md) |
| `--place <directory>` | The place the program is built for, which provides a plugin for each abstraction the project leaves open: see [Plugins](../apps/plugins.md#the-place-a-program-is-built-for) |

An option that takes a value takes it as the next argument, or, spelled with `--`, after `=` (`--memory=<profile>`); every command reads its arguments the same way ([Commands](../reference/commands.md#how-a-command-line-is-read)). A build takes one program, or several Jac programs for [one executable](#several-programs-in-one-executable). Mistakes are answered with the usage and the nearest option:

```text
neojac build: it has no option '--relese' (did you mean '--release'?)

Usage: neojac build [<program>...] -o <out> [<option>...]
       neojac build [<app>...] [<option>...]
       neojac build [<package>...]
       neojac build <directory>/pyproject.toml
       neojac build <directory>/package.json
       neojac build --carried [--target <platform>] [--cpu <processor>] [--memory <profile>] [--monitor] [--explain]

Run `neojac help build` for what it takes.
```

Leaving out `-o` is an error that suggests a name: `it needs a place to write what it builds: -o <out> (say, -o hello)`.

## What it writes

| Build | Files |
|---|---|
| A program | `<out>`. For a Windows target `.exe` is added unless `<out>` already ends in it |
| `--lib` | `<out>` as named; for Windows also the import library `<out without extension>.lib` |
| `--c-archive` | `<out>`, a static library |
| `--emit-ir <file>` | `<file>`, besides the build's own output |
| Any | A record of the build's inputs in the project's `.jac/build/`, which is how the next build knows whether it has anything to do ([The store](store.md#when-a-build-has-nothing-to-do)); and in `.jac/roots/`, what of the store the output was made of, which the store keeps while the output's latest build stands ([The store](store.md#what-holds-a-thing)) |

A program whose C modules are built as shared libraries gets those libraries beside it (`lib<name>.dylib`, `lib<name>.so`, or `<name>.dll`), and finds them there at run time.

The program keeps only what a run of it can reach; what it cannot is left out, with the libraries only that code used:

- A function nothing reachable calls or takes as a value.
- A method nothing can name of a class that is made: one that no call names and no attribute lookup by name can ask for. A program that looks attributes up by names it computes keeps every method of the classes those lookups can reach.
- The methods of a class no reachable code makes an instance of, but for a static method it calls. A call on a base class dispatches only to the classes the program makes, so a module's class the program never makes costs it nothing, whatever the class overrides. A class is made where reachable code calls it or holds it as a value.
- A module-level `glob` nothing reachable reads, when its value is a display of plain values: literals, functions, classes, other globals. Such a table is not built at start-up, and the functions only it names are left out.

A module's own code runs at the module's first use ([Modules](../language/modules.md)), so a module the program imports and never uses adds nothing. What a program that uses Python exposes to Python, and what a `--lib` build exports, count as reached.

## --release

Each module is compiled as a unit of its own, with the modules it imports and that import it, where there are such ([The store](store.md#units)), and a unit may take in a copy of a function of another unit to inline it.

A plain build compiles a module as the module and what it imports make it, whatever else the program holds. The unit is then the same in every program that uses the module, so a build finds in the [store](store.md) what any other program's build compiled: the runtime and the standard library are compiled once, not once for each program, and adding a class or a module to a program compiles only what was added. Such a unit takes in only what is made for its use:

- an instance of a generic function or class, for the types it gives it, and a function specialized for the compile-time arguments it gives it;
- a function marked `@inline`, which is inlined at every call, in every unit ([Decorators](../language/decorators.md)).

It takes in no other function of another unit, whatever its size: a call into another unit is a call, so an edit to a function's body compiles no other unit's code.

What a class is, is compiled with the class, in its module's unit: its name and its ancestors, which a test of whether a value is of a class reads, its members, and the table a call of a method goes through. So a class of the program that derives one of a library's, and overrides its methods, changes none of the library's code. What only the whole program decides is kept in a unit of the program's own: where the fields of its classes lie (a plain class's field is reached through a symbol of its own, which this unit defines, so a field added changes no other unit's code; the classes of a family with more than one base are laid out as one), the order its modules start in, its entry, and the code that asks a question of the whole program at compile time (`subclasses()`, `noted()`, `holds()`). It is taken from the store, as any unit is, while nothing it is made from moved ([The store](store.md#the-programs-unit)). A kernel is compiled in the unit that asks for it ([The store](store.md#kernels)).

`--release` compiles the units for this one program. A unit takes in a copy of each function of another unit that is small enough to inline, and a function only one other unit calls, which is compiled into that unit and inlined there whatever its size; what the program never uses is dropped before it is compiled, a class's members that no code names and its methods that no call reaches among it; and each unit holds what the program's unit says of where fields lie, so a field is read at a fixed place. The program runs faster and the build takes longer: it shares little with another program's build, and an edit to one module recompiles more of the others.

A plain build also links less:

- On Linux, where a library is held both as static archives and as a shared library ([C modules](../interop/c-modules.md)), a plain build links the shared one, and the program then runs with that library where it was when it was built. The LLVM a build of neojac itself links is held so.
- On Linux and macOS, a program's Rust modules are linked once into one shared library, `libneojac-rust-<hash>.so` (`.dylib` on macOS), kept in the [store](store.md). The program runs with the library where it is in the store, so the program is still the one file `-o` names. It runs on the machine that built it: the store keeps the library while the program stands as the build wrote it ([The store](store.md#what-holds-a-thing)), and a build of a program whose library is gone makes it again. Rust is linked into the program as before where such a library could not stand alone: Rust that calls the program's own functions (a Jac function it is given, a C module's), Rust that links an archive the program links too and that is not held as a shared library, and on macOS Rust that links one of the C libraries neojac carries.

The link then has that much less to read and write on every build. A `--release` build links all of it in, and its program is one file that needs nothing of neojac's to run.

A program built for a place (`--place`, [Plugins](../apps/plugins.md#the-place-a-program-is-built-for)) is taken where it runs, which is not where its build's store is. So its Rust is linked into it, in a plain build too: it starts in an image, or on another machine, with no store beside it.

Use a plain build while developing and `--release` for what you ship or measure.

On macOS a `--release` program is also linked without a debug map. A debug map names the object files a program was linked from by where they were on the machine that built it (the store, and what neojac wrote out of itself there), for a debugger on that machine. Without it the program's symbols stay, it names nothing its user does not have, and the same sources build to the same bytes wherever they are built.

## --target: building for another platform

`--target <platform>` builds for a platform other than the one neojac runs on. Every neojac builds for all eight, with no other toolchain or SDK:

| Platform | Program | C library |
|---|---|---|
| `macos-aarch64` | Mach-O, arm64, macOS 14 or later | The system's |
| `macos-x86_64` | Mach-O, x86-64, macOS 14 or later | The system's |
| `linux-aarch64` | ELF, dynamically linked | glibc: built against glibc 2.29's symbol versions, so it runs on any glibc that has every version it references |
| `linux-x86_64` | ELF, dynamically linked | The same |
| `windows-x86_64` | PE, console subsystem (`--gui` for GUI) | mingw-w64 on the Universal CRT |
| `wasm32-wasi` | A WebAssembly module (WASI preview 1) | wasi-libc |
| `uefi-aarch64` | A PE32+ EFI application, and the disk image that boots it ([Bare programs](../apps/bare.md#a-program-for-uefi)) | None: a program for UEFI is bare |
| `uefi-x86_64` | The same | None |

```sh
neojac build hello.jac -o hello-linux --target linux-x86_64
neojac build hello.jac -o hello.exe --target windows-x86_64
neojac build hello.jac -o hello.wasm --target wasm32-wasi
```

A name that is no platform is an error that lists them:

```text
neojac: unknown platform 'plan9'; one of macos-aarch64, macos-x86_64, linux-aarch64, linux-x86_64, windows-x86_64, wasm32-wasi
```

A release carries every target's C headers and runtime. What it carries only for its own platform (the C libraries, the CPython and the Node a program using Python or Node links) is inside that platform's neojac, which the first build that needs it fetches from the same release, and says so (`neojac: fetching neojac for <platform>, for its <what>`). The file is checked against the release's SHA-256 and kept in the store, and neojac reads those parts out of it as it reads its own ([The store](store.md#what-neojac-writes-out-of-itself)). A neojac built from source has no release to fetch from, and builds for another platform only what needs none of them.

A C program and a C module's program build for another platform the same way, with that platform's C runtime and start files; a Rust program, and an extension module built from C, for this one alone (E5090).

Windows programs are built the same way on every platform, and neojac's own Windows release is built on Linux; neojac's tests run its Windows build on Windows.

### What a program does on each platform

The same program behaves the same on each, but for what the platform decides:

- **How it ends.** A program that links the C library ends through C's `exit`, whatever ends it (the end of its entry, `sys.exit(n)`, an uncaught exception): C's output buffers are flushed and the `atexit` handlers a C module registered run, before the exit status is returned.
- **Windows.** Descriptors 0, 1 and 2 are in binary mode from the start, as CPython puts them, and the standard streams over them end lines as CPython's do there: each `"\n"` printed or written to `sys.stdout` or `sys.stderr` is written `"\r\n"`, and `sys.stdin` and `input()` read `"\r\n"` and `"\r"` as a line's end, while `sys.stdout.buffer` and `os.write` write bytes as they are given. A console is written and read in Unicode, whatever its code page ([sys](../library/sys.md#the-standard-streams)). A text file opened with `open(path, "w")` ends each line it writes with CR LF, as CPython's does there, and so does `logging.FileHandler`. The environment (`os.environ`, and `JAC_GC` and `JAC_THREADS` as a program starts) is read as UTF-8 from Windows' UTF-16 block. A `--lib` DLL's entry is `DllMain`.
- **Windows and WASI.** `fcntl`, `termios` and `tty` import, and every call of them raises `RuntimeError` (`fcntl is unavailable on this platform`).
- **WASI.** The C library is wasi-libc: `os.getcwd()` and `os.chdir()` work in its working directory, `os.listdir`, `os.putenv` and `time.sleep` work, `sys.argv` holds the arguments, and a path resolves against every directory the runtime preopens (the current directory, on neojac's Node).

### wasm32-wasi

A `wasm32-wasi` build is a WASI command module, which any WASI runtime runs. neojac's own Node is one, with the script `node/wasi.mjs` of neojac's runtime (`rt/`), which a build writes out in the store beside the pages `neojac docs --path` names. It gives the program the current directory, its arguments, and the environment variables its `--env <name>=<value>` options name:

```sh
neojac node "$(dirname "$(neojac docs --path)")/rt/node/wasi.mjs" hello.wasm
```

- Its C library is wasi-libc, so functions a program imports `from c` resolve as on any target.
- Its `_start` is neojac's, the one start of every WASI command neojac links: a Jac program's, a
  C program's (`neojac cc`) and a Rust program's. It runs the constructors, the program's `main`,
  then the destructors, and ends the process with `main`'s status when that is not 0 (a Jac
  program ends inside its `main`, through C's `exit`, which runs the destructors and passes its
  status on). Called a second time, it traps.
- A C library whose name starts with `wasi_` is a WASI host module the program imports, and [a library the project provides](../interop/c-libraries-linking.md#a-library-the-project-provides) is its archive, linked into the module. Any other C library is unavailable to a program; in a module built with `--lib`, a [wasm space](../apps/hosts.md#wasm)'s among them, its functions are what the module imports from its host.
- C's words are 32 bits there, as wasm32's C ABI is ILP32: `int` and `ptr` in a C declaration, and the pointers that `str`, `bytes` and callbacks pass as. `i64` and `u64` are 64 bits on every target, so a C function's 64-bit integer is declared `i64`.
- With `--lib` the module is a WASI reactor: it has no entry, exports its `:pub` functions, and its globals are set by its `_initialize`.

[`neojac test --target wasm32-wasi`](test.md) runs tests on neojac's Node.

## --cpu: a newer processor

Without `--cpu`, a program runs on every machine of its platform: neojac compiles for the platform's baseline (SSE2 on x86-64, NEON on arm64), or for the processor the project's jac.toml names for the architecture ([`[cpu]`](../reference/jac-toml.md#cpu)). `--cpu <processor>` compiles for more, for one command. Loops and kernels then use that processor's vector registers, and the program runs only on processors that have what that one has. The program's C modules are compiled for that processor too, and a C function that needs one of its features, as the vendors' intrinsics for AVX2 do, is a function of the program only then ([the vendors' intrinsics](../interop/c-modules.md#the-vendors-intrinsics)). `neojac check --cpu <processor>` checks the program as that build.

| Target architecture | `--cpu` takes |
|---|---|
| x86-64 | `x86-64` (the baseline), `x86-64-v2`, `x86-64-v3` (AVX2 and FMA), `x86-64-v4` (AVX-512), `native` |
| arm64 | `generic` (the baseline), `native` |
| wasm32 | `generic` |

`native` is the processor of the machine running the build, so it cannot be combined with a `--target` for another platform, and jac.toml's `[cpu]` does not take it. A name the target's architecture does not have is an error that lists what it has:

```text
neojac: --cpu x86-64-v3: the processors of macos-aarch64 are native, generic
```

### Which loops vectorize

On any processor, a counted loop (`for i in range(...)`) becomes a vector loop when its body computes on numbers alone and reaches its lists of numbers, `bytes`, `bytearray`s and views through locals, only by index and by `len()`. It may call the builtins that compute on numbers (`abs`, `min`, `max`, `float`, `popcount` and the like) and nothing else, and it binds, grows and shrinks none of those containers.

```jac
def axpy(out: list[float], a: list[float], b: list[float], k: float) {
    for i in range(len(out)) {
        out[i] = a[i] * k + b[i];
    }
}

def wrapping_sum(xs: list[int]) -> int {
    s = 0;
    for i in range(len(xs)) {
        s +%= xs[i];
    }
    return s;
}

with entry {
    fs = [float(i) for i in range(1000)];
    out = [0.0 for i in range(1000)];
    axpy(out, fs, fs, 2.0);
    print(out[10], wrapping_sum([i for i in range(1000)]));
}
```

```output
30.0 499500
```

Both loops above compile to vector instructions. Such a loop reads each container's length and storage once, before it runs. The index checks its bounds imply are dropped, and an index out of range still raises where the loop reaches it, after the items before it were written. A list written at a shift from where it is read gives what running the loop in order gives.

A counted loop that stays scalar keeps the first of these: when its body only indexes and measures its lists, `bytes` and views, it reads their lengths once, before the loop, and a view held in a local that its function only indexes and measures is never made as an object. A body that appends to its list reads the list's length at every pass.

What stays scalar:

| Loop | Why | What to write |
|---|---|---|
| A checked sum or map of `int` or a sized int (`s += xs[i]`) | It must raise `OverflowError` where the loop overflows | The wrapping operators (`+%=`), where wrapping is what the loop means |
| A float sum (`s += fs[i]`) | A vector loop would add in another order and change the result | |
| A container reached through a field or a global | It could change under the loop | Read it into a local first |
| A list or bytearray, in a program using Python | Python's threads may change it between iterations | |

## Several programs in one executable

Given several Jac main modules, `neojac build` builds them into one executable that holds each program:

```sh
neojac build tools/count.jac tools/sort.jac -o tools
./tools count notes.txt
./tools sort notes.txt
```

- **The first argument names the program to run.** It is taken off: `tools count notes.txt` runs `count.jac` with `notes.txt` as its one argument, and `sys.argv[0]` is the executable. A program is named by its file (`count.jac` is `count`), and a `main.jac` by the directory it is in. Two programs of one name are refused.
- **Each program runs as it does built alone.** Only the code of its own modules runs, in its own order, and it is its own main module (`with entry:__main__` runs, `__name__` is `"__main__"`). What the programs share, the runtime and the library modules more than one of them imports, is in the executable once: loaded, compiled and linked once for all of them.
- **With no name, or one it does not hold,** the executable says which programs it holds and exits with status 2:

  ```text
  ./tools holds the programs count, sort: its first argument names the one to run, as `./tools count`
  ```

- **What the library loads by what a program does** (`io` where one calls `open`, the codecs where one encodes) is loaded for every program of the executable when one of them needs it.
- **The programs are one project's, and none uses Python** (E5154): a program using Python carries its interpreter and standard library, and is built alone. `--lib`, `--c-archive`, `--gui` and `--icon` build one program.
- **It is built for Linux, macOS and Windows.** A build of several programs for WASI is refused.

## --lib: a shared library

`--lib` builds the main module as a shared library with a C ABI instead of a program. It exports the module's `:pub` functions and globals, and `jac_retain` and `jac_release` for the objects it hands out; nothing else is visible (a function or global without `:pub` is not exported).

```jac
glob:pub counter: int = 7,
         ratio: float = 0.5;

obj:pub Point {
    has x: int = 0,
        y: int = 0;
}

def:pub jadd(a: int, b: int) -> int {
    return a + b;
}

def:pub make_point(x: int, y: int) -> Point {
    return Point(x=x, y=y);
}

def:pub point_sum(p: Point) -> int {
    return p.x + p.y;
}

def:pub safe_div(a: int, b: int) -> int {
    return a // b;
}

def helper -> int {
    return 1;
}
```

`host.c`:

```c
#include <stdint.h>
#include <stdio.h>

extern int64_t counter;
extern double ratio;

int64_t jadd(int64_t a, int64_t b);
void *make_point(int64_t x, int64_t y);
int64_t point_sum(void *p);
int64_t safe_div(int64_t a, int64_t b);

int main(void) {
    void *p = make_point(3, 4);
    printf("%lld %lld %.2f\n", (long long)jadd(2, 3), (long long)counter, ratio);
    printf("%lld %lld %lld\n", (long long)point_sum(p), (long long)safe_div(9, 2), (long long)safe_div(1, 0));
    return 0;
}
```

```sh
neojac build mathlib.jac --lib -o libmathlib.dylib
neojac cc host.c libmathlib.dylib -Wl,-rpath,@loader_path -o host
./host
```

```text
Traceback (most recent call last):
  File "mathlib.jac", line 22, in safe_div
    return a // b;
ZeroDivisionError: division by zero
5 7 0.50
7 4 0
```

What C sees of each type:

| Jac | C |
|---|---|
| `int`, `bool`, `i64` | `int64_t`; a `bool` in a function pointer's signature is C's `_Bool` (below) |
| `u64` | `uint64_t` |
| `i8`, `i16`, `i32`, `u8`, `u16`, `u32` | The C integer of that width and sign (`int32_t`, `uint8_t`, ...) |
| `float` | `double` |
| `f32`, `f16`, `bf16` | `float`, `_Float16`, `__bf16` |
| A `glob:pub` global | C data of its type, declared `extern` (`extern int64_t counter;`); a Windows C program declares it `__declspec(dllimport)` |
| `Callable[[P, ...], R]` of those types | A pointer to a C function of that signature, which the Jac function calls: `def:pub apply_twice(f: Callable[[int], int], x: int) -> int` is `int64_t apply_twice(int64_t (*f)(int64_t), int64_t x)`, given a C function by its name. A `bool` in the pointer's signature is C's `_Bool`, as in any C function's: `def:pub test_with(f: Callable[[int], bool], x: int) -> bool` is `int64_t test_with(_Bool (*f)(int64_t), int64_t x)` |
| An `obj` (or any other value) | An opaque handle, `void *`, which C only passes back |

- **A handle** stays valid while the library is loaded: what the library hands out is never freed. `jac_retain(void *)` and `jac_release(void *)` are the calls for a C program that holds and drops handles; neither is needed for a handle to stay valid.
- **An exception** an exported function raises cannot reach C. The function returns 0 (a float function 0.0) and prints the exception's traceback on stderr.
- **The library's module code** runs when the library is loaded, before any export is called: as a constructor on Linux and macOS, from `DllMain` on Windows (called by mingw-w64's `dllcrt2.o`), from `_initialize` on WASI.
- **Any host thread may call an export.** The runtime registers each calling thread and tracks it during collection. Exported functions can run concurrently and callbacks can reenter Jac. Keep shared handles alive with `jac_retain` and `jac_release`. Synchronize writes to shared state, including C globals.

Name the output as the platform names libraries (`lib<name>.dylib`, `lib<name>.so`, `<name>.dll`). Linking a C program against it:

| Platform | Link | Finds the library at run time by |
|---|---|---|
| macOS | `host.c libmathlib.dylib -Wl,-rpath,@loader_path` | The rpath: beside the program |
| Linux | `host.c libmathlib.so -Wl,-rpath,'$ORIGIN'` | The same |
| Windows | `host.c mathlib.lib`, the import library written beside `mathlib.dll` | Windows' search, which starts beside the program |

`neojac check --lib` checks a module as this build makes it.

## --c-archive: the program's C modules

`--c-archive` compiles the C modules the program imports and writes them as one static library, `<out>`, for another build system to link. The Jac program itself is not built. An [inline module](../interop/c-modules.md#inline-modules) is in the library as objects, like every other: there is no program for its bitcode to be linked into. C modules that are built as shared libraries are written as those libraries, beside `<out>`.

```sh
neojac build main.jac --c-archive -o libadder.a
```

When the last C import is removed, a rebuild replaces the previous archive with a valid
empty archive. If all the modules are shared and `-o` names one of their libraries, that
library is the requested output. If both a static archive and a shared library need the
same path, the build refuses the collision before replacing either file.

## --gui, --icon, --monitor, --memory, --emit-ir, --explain

- `--gui` builds a Windows program of the GUI subsystem, which starts without a console window. It is refused for any other target, for `--lib`, and for a test runner.
- `--icon <png>` gives a Windows program its icon, which Explorer, the taskbar and its windows show: a square PNG of at least 512 pixels a side, made into each size Windows shows and linked into the program as a resource, as a desktop app's icon is ([The icon](../apps/installing.md#the-icon)). A file that is no PNG neojac can read is [E2360](../reference/diagnostics/e22-4.md#e2360), one that is not square or is smaller [E2361](../reference/diagnostics/e22-4.md#e2361). The icon is read as the program is built, so a changed icon builds it again. It is refused for any other target, for `--lib` and for a test runner, as `--gui` is, and for an app's program, whose icon is its `[apps.<app>]` `icon` in `jac.toml`.
- `--monitor` makes a program that uses Python fire the events of Python's `sys.monitoring` from its own Jac functions and module code, which is what Python's profilers and coverage tools listen to. The standard library's functions fire them too, as CPython's Python modules do, but for `_thread`'s, which CPython writes in C and which fire none.
- `--memory managed|rc|nogc` picks the memory profile. Without it the project's `jac.toml` decides (`[memory] profile`), and `managed` is the default. See [Memory](../language/memory.md) (`neojac docs memory`). A value that is none of the three is an error.
- `--emit-ir <file>` also writes the whole program's LLVM IR as text, as generated and before optimization. A build with `--emit-ir` always runs, even when the output is up to date, and makes every unit: it takes none as an earlier build made it, since what the store holds of a unit is its compiled code and not this. The module carries its target's `target datalayout`; a function is named `j.<module>.<function>` (`j.tries.fast`), and a kernel's copy for the processor `k.j.<module>.<function>`. The decorators of [jaclang.comptime](../language/decorators.md) show as LLVM's attributes: `@inline` as `alwaysinline`, `@noinline` as `noinline`, `@cold` as `cold noinline`, and `@align(64)` as `align 64` on what is laid out.
- `--explain` ends the build by printing on stdout what it made and what it took from the store, and why: a line for each thing of C or Rust it compiled or found, then for each unit, each part of its code compiled or found, the program's own unit, taken or made, and a count, or `unchanged <out>` when there was nothing to do. A program of C or Rust alone prints the lines of C and Rust alone. A project's or an app's build prints a block of them for each program it builds, headed `build <program> <out>`. `--explain` is no part of what decides whether a build has anything to do. See [What `--explain` says](store.md#what---explain-says).

What a build takes from the store is what it would make: the same sources built into an empty store, and into one any earlier builds and edits left, are the same bytes ([The same bytes](store.md#the-same-bytes)).

## How the runtime is found

Every program is compiled with the runtime: `rt/`, Jac source that holds the builtins, the standard library and `stdjac`. With it go the abstractions and the libraries their plugins are made with, and the rest of the toolchain: Clang's headers, each target's C library and runtime, the C libraries, CPython, Node, Rust's standard library.

- A release of neojac carries all of it inside its one file, and reads it from there ([What one download contains](../start/index.md#what-one-download-contains)). What something has to open as a file is written out into the store the first time it is needed ([The store](store.md#what-neojac-writes-out-of-itself)). There is nothing to find and nothing to name.
- A neojac built from source carries nothing. It reads the directory `NEOJAC_CARRIED` names, which holds the same things under the same names (`rt/`, `lib/`, `abstractions/`, `libraries/`, `docs/`), where they stand. A checkout's build makes it, `build/carried`, a directory of links: `NEOJAC_CARRIED=build/carried build/bin/neojac build main.jac`.
- Run without one: `this neojac carries nothing, and NEOJAC_CARRIED names no directory with rt: a neojac built from source runs with NEOJAC_CARRIED=<its build's carried directory>`.
- `NEOJAC_CARRIED` set for a release replaces what the directory holds and leaves the rest as the release carries it. stdjac, `rt/stdjac/`, is a part of its own: an `rt/` that holds only `stdjac/` replaces stdjac and not the runtime around it. `abstractions/` and `libraries/` are one tree, since a plugin names the libraries it declares by their place beside it: the directory holds both or neither, else the command stops and says which it has.
- A runtime made for a different neojac is refused before anything is compiled: `the runtime at <dir> does not match this neojac: ...`, naming the entry points that differ.

See [Environment variables](../reference/environment.md).

## What goes wrong

| Message | Cause |
|---|---|
| `error[...]` diagnostics, then `N errors` | The program has errors: see [check](check.md) |
| `it needs the program's main module` | No `.jac` file was named, outside a project |
| `it takes one program, and was given 'a.jac' and 'b.jac'` | Two main modules. Name one; it imports the others |
| `'web' is neither a program's main module nor an app` | An app's name, in a directory with no `archwire.jac` |
| `--cpu native is this machine's processor: not for a build for another platform` | `--cpu native` with `--target` |
| `a crate's build takes -o and --release, and '--target' is an option of a Jac program's build` | An option other than `-o` and `--release` with a `Cargo.toml`. `neojac cargo build --target <target>` builds a crate for another target ([Rust](../interop/rust.md)) |
| `--gui builds a Windows program (the GUI subsystem): not a library, a test runner, or for another platform` | `--gui` without `--target windows-x86_64` |
| `--icon gives a Windows program its icon: not a library's, a test runner's, or a program's for another platform` | `--icon` without `--target windows-x86_64` |
| `error[E5135]: the C file <path> does not compile` | A C module's source failed; Clang's own errors are above it |
| `compilation failed`, `link failed` | An internal failure after the program checked: report it |
