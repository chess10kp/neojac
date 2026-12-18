---
description: The store - where neojac keeps what it compiles, fetches and writes out of itself, what holds each thing there and collecting what nothing holds, NEOJAC_STORE_DIR, neojac store, a project's .jac/roots and the state each neojac keeps in .jac/build/<builder>, units and what a unit reads of another, the program's own unit, what asks the whole program, kernels, build --explain and check --explain for a program, a project and an app, build --carried and what a release carries made, builds running at once, and exactly when a build or a unit is made again.
keywords: neojac store, store collect, collect, CACHEDIR.TAG, roots, .jac/roots, builder, carried, build --carried, unit, units, wave, aspect, program's unit, program took, program made, --explain, explain, up to date, incremental build, rebuild, build cache, cache
---
# The store

A build makes a program unit by unit, a unit being a module, or the modules that import each other, and keeps what it made in the store: one directory of yours, shared by every project, every working tree and every neojac you run. A rebuild makes again only the units an edit changed and the units that read something of them that changed, and a build with nothing changed does nothing at all.

```sh
neojac build main.jac -o main     # makes main.jac, what it imports, and takes the runtime's units
neojac build main.jac -o main     # nothing changed: does nothing
```

On a terminal the second build says so:

```text
✓ main is up to date
```

A release of neojac carries its runtime's units made, and writes them into the store the first time it builds, checks or reads TypeScript, so the first build of a program makes the program's own units and takes the runtime's ([below](#what-a-release-carries-made)). Every later build, of any program, finds in the store what an earlier one made. `--explain` says, unit by unit, what a build made, what it took, and why ([below](#what---explain-says)).

The store keeps more than compiled code: what neojac fetches (a target's Rust standard library, the browser `neojac browse` drives, an agent from the registry), and what it writes out of itself for a tool that opens a file by its path ([below](#what-neojac-writes-out-of-itself)). Each thing is kept while something holds it, and taken out by a collection once nothing does ([What holds a thing](#what-holds-a-thing)). Nothing is kept or taken out for its size or its age.

## Where it is

| Platform | Directory |
|---|---|
| macOS | `~/Library/Caches/neojac/` |
| Linux | `$XDG_CACHE_HOME/neojac/`, or `~/.cache/neojac/` when `XDG_CACHE_HOME` is unset |
| Windows | `%LOCALAPPDATA%\neojac\` |

`NEOJAC_STORE_DIR` names another directory, which is then the store itself:

```sh
NEOJAC_STORE_DIR=/tmp/jacstore neojac build main.jac -o main
```

A store may be placed inside a project. It is never taken for the project's source: a directory that holds `CACHEDIR.TAG` ([below](#what-it-keeps)) is left out by everything that walks a project's files, as loading modules, judging `archwire.jac`, `neojac fmt` and `neojac test` do.

`neojac store` says where the store is, and which projects hold what is in it:

```text
$ neojac store
The store is /home/me/.cache/neojac.
2 projects hold what their latest builds name in it:
  /home/me/work/shop
  /home/me/old/demo (gone: `neojac store collect` forgets it)
```

## What it keeps

| In the store | What it is |
|---|---|
| `CACHEDIR.TAG` | The file that marks the directory as one that can be made again ([the cache directory tag](https://bford.info/cachedir/)), so backup tools can leave it out |
| `content/` | Each thing kept, under the digest of its content: a file, or a directory with its listing beside it (`<digest>.tree`: each file's digest, size and mode; the directory's digest is the listing's). A thing is written once and never replaced |
| `actions/` | A record for each thing neojac made or fetched: what was made, by its digest and size, for the inputs it was made of; for a unit, its entries ([below](#a-units-entry)). The next command that needs the same thing finds the record and takes what it names |
| `carried/<id>/` | What a neojac carries, written out a part at a time ([below](#what-neojac-writes-out-of-itself)) |
| `names/<id>/` | Links to a neojac under the names other tools start it by ([below](#what-neojac-writes-out-of-itself)) |
| `holders/` | Each file that holds things in the store while it stands as it was: each neojac, with the digest of its file and of the code it runs, computed once for each executable; and each program built with a path into the store ([below](#what-holds-a-thing)) |
| `projects/` | The path of each project whose commands hold things here, so a collection can tell one that is gone |
| `kept/` | The Rust standard library sources and the last library built for each target, the browser `neojac browse` drives, each agent fetched from the registry, the JDK an Android build fetched, and what the last successful run of each command run outside a project used or made |
| `runs/` | A directory for each command running now: a lock it holds, what it has named in the store, and its scratch. It is removed as the command ends |
| `claims/` | An empty file for each Rust crate and build script's run being made, and for each project whose wiring is being judged, which the command doing it holds a lock on ([below](#builds-running-at-once)) |
| `collect.lock` | The lock shared by commands and held exclusively for the final collection check ([below](#builds-running-at-once)) |
| `user/` | What changes over time and so has no digest: the Android SDK `sdkmanager` keeps ([Expo](../apps/ui-bindings.md#expo)), the agents' registry as last fetched. A collection never touches it |

An action's record is found by its inputs, and never by where a project stands. Another working tree of a project, a copy of it, or a CI runner with the same store, makes nothing that is there already.

A unit does not say where its project stands either. A traceback names a file by its place under the project's directory, and the program's own unit holds where that directory is, so a second working tree of a project takes the units the first made and its tracebacks name its own files. A module that reads `__file__` reads where it stands, and is made again for each directory it stands in.

What is kept this way:

- each unit's entries, and each part of a unit's code compiled for a target ([below](#how-a-build-decides-what-to-make-again)); each C file, each C module's interface, each Rust crate, and the shared library a plain build links a program's Rust modules into ([build](build.md#--release));
- what a build learned of Python packages' and npm packages' types, and what each of a project's files in another language imports, read once by its own language's engine;
- what neojac fetched: a target's Rust standard library and what it compiled of it ([Rust](../interop/rust.md)), the TypeScript it reads npm types and a project's TypeScript with, for a neojac that carries none, the browser `neojac browse` drives ([browse](browse.md#the-browser)), an agent from the registry, a JDK for an Android build, and another platform's neojac ([build](build.md#--target-building-for-another-platform)).

A part of a unit's code is kept under a hash of the code that compiles it (LLVM, and neojac's use of it), the target and the part's own code, so a part that no edit changed is never compiled twice, by any build of neojac with that code generator. A C file is kept under the Clang that compiles it, its command line and every file it read, so it is compiled once for every copy of a project, every install of the same release, and every neojac with the same Clang. In a project, a program's C files are looked up together first: when no file any of them read has another size or time than at the last build, each one's object is the one that build found.

A Rust crate is kept under the rustc that compiles it, its command line and every file it read, each named by what it holds: the standard library's crates by where they are in the toolchain, not by where the toolchain is. Two neojacs with the same Rust toolchain, in two checkouts or two installs, compile a crate once.

### What a project keeps

What a tool writes again and again as a project is worked on is not a thing with a digest, so it is the project's, in its `.jac/` ([Projects](projects.md#what-neojac-writes)):

| In the project | What it is |
|---|---|
| `.jac/roots/` | One file for each output a command made (a build's program, a check's program, the language server's programs, an `emit-js` or `emit-py` directory, a virtual environment), one each for the latest completed `port` and `port --check` reports, and one for the last successful run of each other command (per tool and target for Rust), naming what of the store it used or made ([below](#what-holds-a-thing)) |
| `.jac/build/` | The record of what each build read ([below](#when-a-build-has-nothing-to-do)), and what an app's build gives you, in `.jac/build/<app>/` ([Building apps](../apps/building.md)) |
| `.jac/build/<builder>/` | What one neojac keeps of the project: `<builder>` names it by its file, what it carries and its store. Its `state/` holds what a tool keeps and changes over time: rustc's incremental directories, cargo's plans, each build script's output directory (its `OUT_DIR`), what a build recorded of the project's Rust modules and C files, the units' plan (`units/`, [below](#a-units-entry)), and the language server's index (`index/`, [lsp](lsp.md#which-program-a-file-is-checked-in)). Beside it is the work of each app's build, and the logs of what that build ran |

Two neojacs that build one project, or one neojac with two stores, each keep their own of all this, so neither takes the other's state, nor makes again what it made because the other built last. What the state names in the store is judged as it is read, never trusted.

A build script's output directory is one for each crate it builds, as cargo keeps one: the next run's directory replaces it only once that run succeeded, so a script that fails leaves the project as it was.

### What neojac writes out of itself

A release of neojac is one file, which carries its runtime, its toolchain and its documentation inside itself, compressed ([What one download contains](../start/index.md#what-one-download-contains)). neojac reads Clang's headers from there as it compiles. Everything else is opened as a file by something that takes a path (the linker, `rustc`, CPython, Node, an editor that goes to a definition in the runtime), so neojac writes it out the first time it is needed, a part at a time, and reads it there from then on. It never writes beside its own executable, so a release may be installed read-only.

| In the store | What it is |
|---|---|
| `carried/<id>/` | The parts written out, laid out as they are named inside neojac: `rt/`, `lib/targets/<target>/`, `lib/cpython/lib/`, `lib/rust/`, `docs/`. `<id>` names everything a neojac carries, so each release has its own, and two installs of one release share it |
| `names/<id>/` | Links to neojac under the names other tools start it by: `rustc`, `cargo`, `rustdoc`, each target's C compiler and archiver, which a crate's build script runs, and `python3.15` and `node`, each in a directory of its own, which a virtual environment, an npm script and `process.execPath` name. Started by one of those names, neojac is that tool. `own/` holds the name `neojac` itself, for the `PATH` the app Neojac gives its agents and its terminals where your shell finds no `neojac` ([code](code.md#neojac-as-an-app)): what is found on `PATH` is found by its name, and the app's own file has another in a macOS bundle. neojac runs a command of its own, and gives a build script its path, by its own file, which is the command line by any name. On Windows each is a small launcher in place of a link (`python\python.exe` for Python), which carries the path of the neojac that made it and the directory `NEOJAC_CARRIED` named for it, so it runs that neojac in any environment |

For a neojac built from source alone, CPython and Node are each linked of the archives of its checkout, the first time it needs them, as the shared library neojac loads into its own process and a program using Python or npm links; it says `building this neojac's CPython`. The library is kept as any made thing is, and held by that neojac. A release carries both already linked ([below](#what-a-release-carries-made)) and links nothing.

Another platform's neojac of the same release is fetched the first time a build for that platform needs what only that one carries: its C libraries, its CPython, its Node ([build](build.md#--target-building-for-another-platform)). It is checked against the release's checksum, kept as any fetched thing is, and read as neojac reads itself, its parts written out under `carried/` too.

- A part is written under a name of its own and renamed into place whole, so two commands that need the same part at once both find it complete.
- Nothing here is ever out of date: a part is named by the neojac that carries it, and a library neojac linked of its parts by the neojac and the parts it was linked of. Delete any of it, or all of it, and the next neojac command that needs a part writes it out again. Until one does, what reads a part by its path without neojac finds it gone: a program a plain build linked with Python, which reads the standard library there ([Python](../interop/python.md#what-a-program-using-python-carries)), and a virtual environment's `python` started by itself.
- A neojac built from source carries nothing: it reads the directory [`NEOJAC_CARRIED`](../reference/environment.md) names, where it stands, and writes no `carried/`. Its names are made in `names/` all the same.

### What a release carries made

A release is built with its runtime's units already made for its platform, and carries them as a store of their own. The first time a neojac builds, checks or reads TypeScript with a store, it writes that store into yours, once, and holds what it wrote while it stands as it was ([What holds a thing](#what-holds-a-thing)): it is copied in, not read where it is, so that every lookup is one lookup in one store.

| Carried | What it is |
|---|---|
| `lib/store/` | The units of every module of the runtime, the standard library, stdjac and the standard plugins that a program on the platform can import, each with its entry and its compiled parts ([below](#a-units-entry)), made for the platform, managed memory and the platform's baseline processor; and the TypeScript neojac reads npm types and a project's TypeScript with, so a first check needs no network for it |
| `lib/hosts/<platform>/` | CPython and Node, each as one shared library with what Jac code reaches it through (`libneojac-python`, `libneojac-node`; on Windows `neojac-python.dll` and `libnode.dll`, each with its import library). neojac loads each into its own process to be `neojac python`, `neojac node`, `neojac npm` and `neojac npx` and to do its own work with packages, and a program that uses Python or npm links the same library and has a copy beside it. The release's build links them, on every platform, so nothing is linked on your machine and a release carries none of the archives they are made of |
| `lib/held/<package>.<space>/` | The pages a package neojac carries serves of its own (stdjac's sign-in pages), compiled to JavaScript, so an app's build compiles none of them |

- **A unit of the runtime is taken as any unit is** ([below](#how-a-build-decides-what-to-make-again)): by its key, which is the compiler, the build's settings and the unit's own files, and by what it read of other units. A program's own modules are not among what a module of the runtime reads, so a program's classes, and its overrides of the runtime's methods, change none of the runtime's units, and the first build of a program makes its own units alone.
- **A unit is named by the compiler that made it, and a compiler by the code it runs**, not by its file: the same neojac before what it carries is sealed into it, after, and signed, is one compiler. So a release finds the units its own build made.
- **A build whose settings are not those** (`--lib`, `--monitor`, `--cpu`, `--memory rc`, another `--target`) makes the runtime's units the first time it needs them, and keeps them in the store for every later build with those settings. `neojac build --carried` makes them ahead of that, for the settings it is given, and builds no program:

```sh
neojac build --carried --target linux-aarch64
```

It takes `--target`, `--cpu`, `--memory`, `--monitor` and `--explain`, and nothing else. It is how a release's own build makes what the release carries: into an empty store, which the release then carries.

A neojac built from source reads what it carries from the directory [`NEOJAC_CARRIED`](../reference/environment.md) names: `lib/store/` there is written into the store as a release's is, and its units are taken only by the compiler that made them. The pages of `lib/held/` and the libraries of `lib/hosts/` are taken by the neojac they were made for alone.

## How a build decides what to make again

### Units

A program's modules are grouped into units: each module is a unit of its own, except that modules that depend on each other, directly or through others, are one unit together. A module depends, for this, on what its source imports and on every module the compiler has it import, the same in every program that holds it: the runtime's modules whose functions every module's code calls (allocation, lists, strings), the modules that hold the classes the compiler names itself, the module that carries a feature the module uses (`io` for one that opens a file, the threads runtime for one that holds a parallel loop, the runtimes of tasks, awaits, markup and `by`, a crossing's remote module), and the modules of stdjac that hold the words a program says without importing them (`llm`, `@job`). So the runtime's innermost modules, which call into each other that way, are one unit. A module that would bring a whole subsystem into every program that holds its dependent (the Python bridge, the codec registry, what `input()` reads from) is never a dependency: the dependent declares a hook, and that module, where a program holds it, fills the hook as it starts. A unit is named by its modules' keys joined with `+`. The runtime's and the standard library's modules are units like a program's.

The units are in one order, the same in every build: a unit comes after every unit it depends on. A unit reads only the units its modules reach through their dependencies, directly or through others, so everything a unit was made from is decided before it is, what one unit decides for another flows one way, and a unit is the same in every program that holds its modules. A read of any other unit is an internal error of the compiler's, which names the chain of uses that led to it.

A build makes a program in three steps:

1. **The declaration phase, over the whole program.** Every module is loaded and its declarations settled: names, imports, classes, the signatures of functions. This runs on every build, and is what the rest decides by.
2. **The units, in waves.** Each unit is either taken from the store, as an earlier build made it, or made: its bodies checked (types, ownership, what each function can raise and what it needs of the place it runs, the lint rules), the kernels its code asks for checked ([below](#kernels)), and its code generated. A unit that is taken is read only as far as its declarations: an annex that holds nothing but the bodies of its module's functions is not even read, when no file of the module changed since the project's last build.
3. **The program's step.** What only the whole program decides (the order its modules start in, its walkers' plans, where the fields of its classes lie, its entry), and the code that asks a question of the whole program ([below](#what-asks-the-whole-program)), are made into the program's own unit. It is a unit like the others: taken from the store while nothing it is made from moved ([below](#the-programs-unit)).

A unit's code is compiled in parts: its module's code, split into numbered parts when it is large (`shapes`, or `shapes.0`, `shapes.1`, ...), and its source positions, the files, lines and columns its tracebacks print, in a part of their own that holds no code (`shapes@positions`). When a build reuses a unit, the project keeps each part’s object file and the action record that maps the compiler input to that file. A later edit can reuse the unchanged parts even after `neojac store collect`. For example, adding a line above a function changes the positions without changing the code.

### A unit's entry

A unit made is kept in the store as an entry, under the unit's key: a digest of the compiler, the build's settings (the platform, the processor and its features, the memory profile, `--monitor`, `--lib`, `--release`, and whether the program is built apart), and, for each of its modules, its files' content, the modules it depends on ([above](#units)), and, where the [lint](lint.md) judges the module, the rules in force. The main module's unit is keyed also on whether the program is a test runner, and the unit of the module whose tests a check reads on that ([below](#check-build-and-the-editor)). The runtime's modules and a package's are not the lint's, so a project's `[check.lint]` changes none of their units. The entry holds:

- **what the unit read of other units**, each read with the fingerprint it had then ([below](#what-a-unit-reads-of-another));
- **its facts**: what its analysis decided that other units read (its summaries, [below](#what-a-unit-reads-of-another)), which of its modules' files hold only bodies, and what it asks of the program's unit ([below](#what-asks-the-whole-program));
- **what it reported**: its warnings, with their places named from the project's top or the runtime's, which a build that takes the unit reports again;
- **its objects** with each part’s digest, size and action record.
- **the fingerprint of each summary it defines**, which another unit's read is compared with, and the fingerprint of each of its bodies that an annex holds, so that a unit that read such a body is judged without reading the annex.

A unit made with an error of its own is not kept, so the next build makes it again and reports the error again. A unit with no error of its own that imports one with errors is kept: what it read of that unit moves when the error is mended.

A unit is made again only when its own source, the settings or something it read changed:

- **its own source or the settings changed**: its key is new, and no entry has it;
- **something it read changed**: an entry has the key, but a read it recorded has another fingerprint now.

Each key keeps up to eight entries, the newest first, each for what it read: a unit whose module is edited back and forth, or that is built beside another version of what it imports, finds the entry made for that. A project's plan, in `.jac/build/<builder>/state/units/`, keeps the settings of its last build, the last eight entries each unit of the project was made into, and which files of each module hold only bodies.

### What a unit reads of another

A unit's code and its analysis read other units through what they declare and decide. Each read is of one item (a function, a class, one member of a class, a global, a module, a name) and one aspect of it, and is recorded with the aspect's fingerprint. `--explain` names the aspect by its word ([below](#what---explain-says)):

| Aspect | A read of | Its fingerprint, which a change to it changes |
|---|---|---|
| `decl` | A declaration | A function's: its parameters' names, kinds, types and defaults, its result's type. A class's head: its declaration up to its first member, what the compiler records of the class itself, and its constructor, its special methods (`__eq__` and the rest) and its abilities, with their signatures. One member of a class, as the class or its nearest base declares it: a field with its type, a method's signature, a static's type. A global's, with its type. That a name is not declared at all. The text is taken word by word, so a line moved or a layout changed is no change. A declaration that asks a question of the whole program holds the answer ([below](#what-asks-the-whole-program)) |
| `name` | A name of a module | What one name of a module is: the item it names, an alias with what it names, or nothing |
| `names` | All of a module's names | A star import, a set of overloads and a name looked up among the builtins read every name of a module at once |
| `fields` | A class's fields | Each field's declaration, in order, along the class's bases. A constructor reads them, and so does code that reaches a field by its place in the class rather than by its name |
| `members` | A class's members | Its methods, properties and statics, each as declared: what code that goes through every member of a class reads |
| `layout` | Where a struct's or a C record's fields lie | Its fields, its size and alignment, its packing, and the layout of each struct it holds in place |
| `slot` | A virtual method and its defaults | A call reads the identity of the method, which parameters have defaults and how many bases the class has above it. In an incremental native build the class supplies each table offset by name. Inserting a method ahead of the one called can reuse the caller, including a call that omits arguments |
| `vtab` | A base's table of methods | The class's slots in order: one for each method, along its bases, and one for each of a method's parameter defaults. A class that derives from one of another unit reads it, and so does an instance of a generic class |
| `value` | An enum's values | Its members in their order, for a loop over the enum or `members()`; one member's written value |
| `sum` | A summary | What a function's body decides for its callers: what its check found (whether it is a generator, borrows, mutates `self`), what it owns and writes, whether it can raise, what it needs of the place it runs. Whether a global's value is inert. Whether a module starts on its first use. If a call can write any field, changing a specific field write leaves that part of the summary unchanged. A body edit that leaves the summary unchanged keeps the caller valid |
| `share` | What a function shares | What a parallel loop may share with it, and what `@reads` allows ([Parallel loops](../language/flow-for.md#what-the-body-may-touch)). Apart from `sum`, so that an edit that changes what a function calls moves no other read of it |
| `subs` | Who derives from a class | The classes that derive from it, or every class of a kind, each with its head, its fields and its members: for `visit ... by`, a walker's `report`, `callable()`, an attribute looked up as the program runs, a call dispatched among them, and a declaration that asks `subclasses()` |
| `holds` | What `holds()` answered | Whether a value of one type may hold a value of another, as a declaration asked it ([below](#what-asks-the-whole-program)) |
| `noted` | What `noted()` answered | The functions marked under one name, each with its value, as a declaration asked it ([below](#what-asks-the-whole-program)) |
| `rc` | How a class is counted | Its reference-counting facts |
| `body` | A body | The text of a function's body that a unit copies or runs: a generic function, or every method of a generic class it makes an instance of, an `@inline` function it calls, a `comptime` function it runs as it compiles, a function a kernel it asks for reaches |
| `input` | A file read at compile time | Its content; an app's plan, which the archwire and `jac.toml` make, is one |
| `face` | All of another unit | Its declaration files and every summary it defines: what a kernel's unit reads of the unit of a function the kernel reaches, when both are made in one build ([below](#kernels)) |

So an edit inside one function's body makes that function's unit again, and no other unit, unless the edit changes what the body decides for its callers, or the function is one another unit copies or runs (a generic one, an `@inline` one, a `comptime` one, one a kernel reaches). A function added that nothing reads makes its own unit alone.

A class's members are items of their own. A field added to a class makes the unit that declares it, and the units that construct the class or reach its fields by their place; a unit that reads one field of a plain class by its name reads that field alone, and is taken. One that reads a field of a struct or a C record, which is held in place, reads where its fields lie too, which the field added moves. A plain class's field is reached through a symbol of its own, which the program's unit defines, so a field added changes no reader's code either. A method added to a class makes its own unit, and of the units that read the class only those that read that name of it, every member of it, or the place of a method that moved: a method added after the others of its class moves none, and one added before others, or taken out, makes the units that call the methods declared after it, in the class and in those that derive from it.

A generic function's or class's instance, and an `@inline` function, are copied into each unit that uses them. An instance reads what it is made from (the template's head, its fields, its members and its methods' bodies, and the declaration and layout of each class it is made for), and every unit that uses it reads all of that: so a field added to a generic struct makes the units that make an instance of it, wherever in a body they make it.

### The program's unit

The program's own unit is kept in the store as any unit is, under a key of its own: the compiler and the build's settings, the main module, whether the program is a test runner, the app's plan, what the program exports to C or to Python, the programs it holds when several are built into [one executable](build.md#several-programs-in-one-executable), the text of what each plugin offers, the modules it loads, and the face of every unit: its modules, each with what it depends on and the names of its files; the declaration of each of its classes, with where its fields lie and its members, and of each of its globals; the declaration of each of its functions that the program's own code names (the runtime's, a test, a function exported to C, a copy the program's unit holds); and the summaries of those. Its entry holds its objects, what the code it compiles for the whole program read, with each read's fingerprint ([below](#what-asks-the-whole-program)), and what that code reported.

- **It stands while what it is made from does.** An edit inside a body that changes no summary of those moves none of it, in whichever file the body is, and so does a function added that nothing of the program's own code names: the program's unit is taken (`program took`), and its objects are linked as the store holds them.
- **Anything else it is made from makes it again**: a class's declaration, fields or members, a global's declaration, a module's dependencies, a file added to a module or removed from it, a summary of those that moved, a unit added or removed. Of its code, it compiles only the parts that changed, as any unit does.

### What asks the whole program

`subclasses()`, `noted()` and `holds()` ([Reflection](../language/reflection.md#as-the-program-compiles)) are answered as the program compiles, over every class of the program. So code that asks one depends on modules that may come after its own unit, and what is made again when the answer can move depends on where it is asked:

| Asked in | What is made again when a class is added that derives from the class asked about |
|---|---|
| A function's body, or a module's code (`with entry`) | The program's unit, which checks and compiles that code with the whole program's answer. The unit that holds the code stands like any other, and is taken |
| A global whose value the answer decides: its value asks, or it is a `comptime` global whose value asks, or its value reads such a global | The program's unit, which holds the global; its module's unit only declares it. Code that folds the global's value as it compiles (a `comptime` global's) asks the whole program itself |
| An instance of a generic function or class whose own body asks, made in a body | The program's unit, which makes the instance again from the request that every unit using it keeps in its entry: the template and what the instance is made for, by name. An instance whose body asks nothing is made where it is used, as any instance is, whichever code made it first |
| A declaration: a type (`has items: array[i32, N];`, where `comptime N: int = len(subclasses(Shape));`), a parameter's default, a decorator's argument | The unit that declares it, for its read of the answer (`subs` for `subclasses()`, `holds` for `holds()`, `noted` for `noted()`), and the units that read the declaration |
| An `@inline` function, or an instance made for a kernel's type or for a function made in a body | The unit that makes the copy, on every build, since nothing in its entry can name the copy for the program's unit to make: `made a copy that asks the whole program and that no request can name` |

`noted()` is answered once every decorator has run, and not while one runs (E0108 in a decorator's own code). A declaration may ask it; the unit that declares it reads the answer (`noted`) and is made again when the answer moves.

Other units read a promise of such code in place of its summary, one that holds whatever the answer is: that it may raise, that it needs everything a place can lack, and that it shares what it is given and may change its receiver. So the units that call it stand when the answer moves. A kernel that calls such code is refused, and a parallel loop's threads do not run it ([What code needs from the place it runs](../accel/requirements.md)); what it really needs is checked against the place the program runs, with the program's unit. Whether such a function is a generator is decided by its source: it is one when its body holds a `yield` of its own, whichever branches of its compile-time code the answer keeps, so one whose every `yield` sits in a `comptime` branch the answer drops yields nothing.

### Kernels

A [kernel](../accel/kernels.md) is the unit's that asks for it: the unit whose code names it in `kernel(f)` checks it for the device and holds its code, for the processor and for an accelerator, and what is wrong in it is that unit's to report, again whenever the unit is taken. Two units that ask for one kernel each check it, and a mistake in it is shown once. An `@inline` function that asks for a kernel asks for it in the unit that declares the function.

The asking unit reads the declaration, the summary and the body of every function the kernel reaches, and what those bodies read: an edit to a helper the kernel calls, in any module, or to a constant the helper reads, makes the asking unit again, and an edit to anything the kernel does not reach leaves it standing. Where a function the kernel reaches is in a unit made in the same build, the asking unit reads all that unit read, and its face.

### Waves

A unit cannot be judged against a summary whose unit is being made: what it read may change. So the units are made in waves. The first wave is every unit whose key is new or whose reads moved; a unit that read a summary of a unit in that wave, and read nothing else that moved, waits; a unit to be made that imports a unit that waits is made after it. When a wave is made, each waiting unit is judged again against the summaries it made: it is taken if none of what it read moved, and is in the next wave otherwise. An edit inside a body that changes what the function can raise is so made in two waves: its own unit, then its callers' units, those whose read of it moved.

### What makes every unit

A program whose analysis cannot be kept apart unit by unit is made whole: every unit is made, and none is taken from the store. A build of it keeps no entries, and its parts are still found in the store wherever their code is the same.

- **`--release`**, which optimizes the whole program ([build](build.md#--release));
- **a memory contract** judged over the whole program: `--memory nogc`, or `jac.toml`'s `[memory] enforce` ([Memory](../language/memory.md));
- **a program not built apart**: a bare program, one for WASI or for UEFI;
- **a space that is not native** (wasm, JavaScript, CPython), so `neojac emit-js` and `emit-py` make every unit of the space they write;
- **`--emit-ir`**, which writes the whole program's IR.

### Check, build and the editor

Every command that analyses a program decides its units this way and keeps what it made as entries in the store: a build, `build --carried`, a check of a program, of a space or of a project's app, a test module's runner, `neojac precommit`'s checks, the checks `neojac fmt --fix` makes, `emit-js` and `emit-py`, `neojac port`, `neojac query` and the language server. So a check after a build takes what the build made, and the language server takes what both made ([lsp](lsp.md#how-an-edit-is-checked)). A check's entry holds no code, so a build makes again a unit only a check made (`entry from a check`). A check of a main module reads that module's tests, which a build does not, so the unit of the main module is the check's own.

A unit taken from the store reports again what it reported when it was made, so a warning is shown by every command that takes it, as by the one that made it. A diagnostic that two units report at one place (two units that ask for one kernel with a mistake in it) is kept by each, and shown once.

## What `--explain` says

`neojac build --explain` and `neojac check --explain` end by printing, on stdout, what was made and why, one line each; so do `neojac emit-js` and `emit-py` with `--explain`, and `neojac test <file> -o <runner> --explain` for the runner's build. First, sorted, a line for each thing of C or Rust the build made or found in the store ([below](#c-and-rust-in-the-report)); then the units, in their order:

| Line | Says |
|---|---|
| `unit <unit> took here` | The unit was taken from an entry this project's builds made |
| `unit <unit> took elsewhere` | From an entry another project, or another working tree of this one, made |
| `unit <unit> took carried` | From an entry this neojac carries ([above](#what-a-release-carries-made)) |
| `unit <unit> made <wave>: <cause>` | The unit was made, in that wave, for that cause (below) |
| `part <part> compiled` | Under a unit made: a part of its code that the store did not hold, compiled now |
| `part <part> found` | A part of its code that the store held already |
| `program took` | The program's own unit was taken from the store: nothing it is made from moved ([above](#the-programs-unit)) |
| `program made: <cause>` | The program's own unit was made, for that cause (below), with its parts under it |
| `program made` | The program's own unit, with its parts under it, in a build that takes no program's unit from the store: a program made whole ([above](#what-makes-every-unit)), or `build --carried` |
| `oversized <part> <instructions> <function> <instructions>` | A part one function keeps larger than a part is meant to be: the part's size, and the function's |
| `units <units> made <made> waves <waves>` | How many units the program has, how many were made, in how many waves, the program's own unit apart |
| `unchanged <out>` | The build had nothing to do ([below](#when-a-build-has-nothing-to-do)), and printed nothing else |

A check, `emit-js` and `emit-py` print no `part` line and no `program` line: they compile nothing to machine code. A unit is made for one of these causes:

| Cause | What it means |
|---|---|
| `no entry` | The store holds nothing for the unit's key: it was never made with these files, settings and lint rules |
| `file <path> changed`, `added` or `removed` | A file of the unit is not what it was at the project's last build; the path is from the directory the command runs in |
| `settings changed` | The build's settings are not those of the project's last build |
| `read <item> <aspect> <was> <now>` | What the unit read of another unit moved: the item, the aspect of it read ([above](#what-a-unit-reads-of-another)), and the first digits of the fingerprint it had and has now (`absent` where there was, or is, no such item) |
| `entry lacks <digest>` | The entry names content the store no longer holds whole ([Nothing taken on trust](#nothing-taken-on-trust)) |
| `entry from a check` | The entry was made by a check or the language server, and holds no code |
| `made a copy that asks the whole program and that no request can name` | The unit holds an `@inline` function that asks a question of the whole program, or made an instance that asks one for a kernel's type or a function made in a body: it is made on every build ([above](#what-asks-the-whole-program)) |
| Why every unit is made | `a --release build optimizes the whole program`; `the memory contract is judged over the whole program`; `a bare program is not built apart, and is made whole`, `a program for WASI is not built apart, and is made whole` or `UEFI`; `a space that runs on <host> is not built apart, and is made whole`; `the program's IR is written whole` ([above](#what-makes-every-unit)) |

The program's own unit is made for one of these:

| Cause | What it means |
|---|---|
| `no entry` | The store holds nothing for the program's key: something it is made from changed ([above](#the-programs-unit)) |
| `entry lacks <digest>` | Its entry names content the store no longer holds whole |
| `read <item> <aspect> <was> <now>` | What the code it compiles for the whole program read of a unit moved |
| `unit <unit> holds its copy <function> and was made` | A unit that holds a function that asks a question of the whole program was made in this build, so the program's unit checks the function again |
| `unit <unit> holds its copy of <module>'s code and was made` | The same, for a module's code that asks one |
| `an instance <function>[<types>] that asks the whole program was made` | A body checked in this build made an instance of a generic that asks one, for those type arguments |

### A project's and an app's report

A project's or an app's build prints, after the paths of what it built, a block for each program it builds, in the order it builds them: a line `build <program> <out>`, then that program's lines as above. `<program>` is one of these:

| Program | What it is |
|---|---|
| `<app>` | The app's own program, which holds its native spaces |
| `<app>.<space>` | A space of it compiled to JavaScript or Python, or a wasm space's module |
| `<app>.<package>` | The pages of a package the app's pages hold |
| `<app>@runner` | The CPython or Node an app of a hosted space runs on |
| `<app>@setup` | A Windows app's setup program |

A program whose build had nothing to do has `unchanged <out>` alone in its block. A package's wheel has no block. A project's or an app's check heads each block `check <program>`, with no `<out>`, where `<program>` may also be a space no app holds, by its name, or a module no space holds, by its path. Each program is built or checked by a command of its own, which writes its lines to a file the build names to it ([`NEOJAC_EXPLAIN_TO`](../reference/environment.md)), and the build prints them.

`neojac test <file> -o <runner> --explain` explains the runner's build, which is a program's build. A test run that builds runners to run them refuses the option.

### C and Rust in the report

Each thing of another language a build makes through the store, or finds there, is one line, `<what> <name> <made>` or `<what> <name> found`, before the units' lines and sorted, so that compiles finishing in another order print the same report. A thing looked up twice in one build is one line, made if either lookup made it. A program of C, C++ or Rust alone, which has no units, prints these lines alone, or `unchanged <out>` when it is up to date.

| Line | What it is |
|---|---|
| `c <module>/<file> compiled` | A C or C++ source of a C module, or one neojac writes for it |
| `source <module>/<file> made` | The C neojac writes for a C module (`neojac-inline.c`) |
| `interface <module> read` | What Clang or rustdoc reads of a C module, a Rust module, or of the C++ standard library (`libcxx`) |
| `uses <module>/<file>:<platform> read` | What Clang reads of what a C file of the project uses of the others |
| `host <file> linked` | The CPython or Node neojac links for a program |
| `build <program>@runner <out>` | A Python program's runner, the program neojac builds to run it, with its units' lines under it, or `unchanged <out>` |
| `std <target> compiled` | Rust's standard library for a target |
| `crate <package> compiled` | A crate; `<package>.build` is its build script, `<package>.<name>` a program or another target of it, `<package>@host` the crate compiled for this machine, for a build script or a procedural macro |
| `script <package> ran` | What its build script wrote |
| `cargo <package>:<target>:<command>:<key> planned` | The Cargo plan for the package, target and command. The key is the first 16 hexadecimal digits of the plan cache key. Cargo can plan the build in a new source directory even when the next line says `std <target> found`. |
| `rust <module> planned` | A Rust module that cargo planned; `found` where it stands as its last build left it |
| `archive <module> made` | The archive a Rust module is linked from; `archive std`, its standard library's |
| `library <file> linked` | The shared library a plain build's Rust is ([build](build.md#--release)) |

Each is `found` in place of the verb when the store held it already.

### An edit, and what it reports

What a build makes, for a program of four modules: `shapes.jac` declares `obj Point { has x: int = 1; }` and `def scale(n: int) -> int`, `uses.jac` reads `Point`'s field in `def shown(p: Point) -> int`, `far.jac` calls `scale` in `def grown(n: int) -> int { return scale(n) + 1; }`, and `main.jac` prints `shown(Point())` and `grown(2)`.

```sh
neojac build main.jac -o main
# far.jac: return scale(n) + 2;
neojac build main.jac -o main --explain
```

The body of `grown` changed, and nothing it decides for its callers did, so the second build makes `far` alone, and takes the other units of the program and the runtime's. Among the runtime's lines (`unit rt.<module> took carried`, for a neojac that carries them) it prints:

```text
...
unit shapes took here
unit uses took here
unit far made 1: file far.jac changed
part far compiled
part far@positions found
unit main took here
program took
...
```

It ends with `units <units> made 1 waves 1`. The edit moved no line, so `far`'s positions are found; a line added above `grown` would have compiled `far@positions` alone, and found `far`'s code. The program's unit is taken: a body is not among what it is made from, and nothing `grown` decides for its callers moved. Undoing the edit makes nothing: `unit far took here`, from the entry the first build made.

Adding a field to `Point` (`has x: int = 1, y: int = 2;`) makes `shapes` for its file, and `main`, which constructs a `Point`, for what it read of `Point`'s fields: `unit main made 1: read shapes.Point fields <was> <now>`. `uses` reads the field `x` alone, which is as it was, and is taken, and so is `far`, which reads only `scale`. The program's unit is made too, since the class's fields are among what it is made from: `program made: no entry`. Adding a method to `Point` makes `shapes` alone among the units.

Had `shapes.jac` also declared `obj Shape` and a fifth module asked `subclasses(Shape)` in a function's body, a class added to `shapes.jac` that derives from `Shape` would make `shapes`, for its file, and the program's unit, which compiles that function with the new answer (`program made: no entry`), and would take the unit that holds the function.

## What an edit compiles again

- An edit makes again the units it changed and the units whose reads of them moved ([above](#what-a-unit-reads-of-another)), and the program's own unit where what it is made from moved ([above](#the-programs-unit)); of what those make, it compiles only the parts whose code changed.
- A plain build copies into a unit only what is made for its use: a generic function's or class's instance, a function specialized for the compile-time arguments the unit gives it, and an `@inline` function ([build](build.md#--release)). So an edit to a function's body compiles no other unit's code unless the function is one of those, or one that a kernel another unit asks for reaches ([above](#kernels)). A `--release` build also copies functions small enough to inline.
- A unit's source positions are a part of their own. A line added above a function compiles that part again, and none of the unit's code: every part of code is found in the store. A traceback prints the path the build was given for the file, as before.
- An enum's members are read through the enum's own unit, so a member added or a `str` member's text edited compiles no reader's code; a written member of an `int` enum is a constant in its reader, and an edit to its value makes its readers again.
- A plain build's unit of a module is the same in every program that imports the module, so one program's build takes what another's made: the runtime and the standard library are made once for all of them.
- The units an edit replaces stay in the store until a collection takes them out, so an edit undone before then finds them.
- A program deleted, or built with other options, leaves what it was made from in the store until a collection. Alternating `neojac build main.jac -o main` and `neojac build main.jac -o main --release` compiles each of the two once, while no collection runs between them.

Apps follow the same rule, step by step: a space is compiled again only when something its compile read changed, bundled again only when a file its bundler read changed or a path it looked for appeared, and the program rebuilt only when its sources changed ([Building apps](../apps/building.md)).

## What holds a thing

A thing in the store is kept while something holds it, and by nothing else:

- **A project's latest builds and checks, and its other successful commands.** The project keeps
  a file in `.jac/roots/` naming everything a command used or made in the store. A build has a
  file for each output (`build <out>`, `build --carried`, `emit-js <dir>`, `emit-py <dir>`). A check
  has one per program, as do the language server and `neojac query`. The Rust tools keep a file
  for each tool and target. The latest completed `port` and `port --check` reports each hold
  the readings they used, including readings for sources the command refused. A partial
  translation or a refusal leaves the last successful translation's file in place.
  Other commands keep one file per command.
  Each neojac has its own set of files, identified by its executable, what it carries and its store.
  A successful run replaces the file for that run. For example, a `--release` build of `-o main`
  replaces what a plain build of `-o main` held. The TypeScript a `neojac port` fetched stays
  held until the next successful port that writes files in that project. A check that stops
  before it completes leaves the previous file as it was, as does a failed build or translation.
- **You.** The Rust standard library sources and the most recent library for each target stay in the store across projects. A new library for the same target replaces that entry. The browser `neojac browse` drives, each agent fetched from the registry and the JDK an Android build fetched are held in `kept/`, for whichever project uses them; removing an agent lets it go. So is what the last successful run of each command outside a project used or made, for each neojac.
- **Rust tools and targets.** Inside or outside a project, `neojac rustc`, `neojac rustdoc` and
  `neojac cargo` each keep a separate record for every target. Without `--target`, the tool
  uses the host target. Asking `rustc --print sysroot` for a second target leaves the first
  target's standard library available after collection.
- **A neojac that stands as it was.** Each neojac holds what it wrote out of itself (`carried/<id>/`), its `names/<id>/`, the store it carries, which it wrote into yours, and the CPython and Node it linked of its parts. Replaced (by `neojac update`, or an install over it) or deleted, it holds nothing.
- **A program built with a path into the store, while it stands as it was built**, by its size and time: a plain build's program that loads its Rust modules' library from the store ([build](build.md#--release)), and one that reads Python's standard library where neojac wrote it out. Deleting the program, or building another over it, lets them go. An app's program is recorded where the build placed it: in its artifact, or at what `-o` names. A copy of the program, or the program moved elsewhere, holds nothing: once what it reads is collected it does not start until it is built again. A program built with `--release` or for a place holds what it needs itself, and reads nothing here.
- **A command running now**, for everything it has named in the store, from the moment it names it.

When a project holds an action, it also holds the outputs that action names now. Two projects can share an index of compiled units. If the second build adds a variant to that index and you then delete the second project, the first can still find its variant through the updated index.

### Collecting what nothing holds

`neojac store collect` takes out of the store what nothing holds, and says how much:

```text
$ neojac store collect
Collected 1834 entries of the store /home/me/.cache/neojac, 912.4 MB, and forgot 1 projects that are gone.
```

- A project is gone when its `.jac/roots/` is: a project deleted, moved, or whose `.jac/` was removed. The collection forgets it, and what only it held goes. `neojac store` lists such a project as gone until then.
- A neojac or a program that no longer stands as it was is forgotten the same way, and so is the directory of a command that ended without removing it (one that was killed).
- A collection can run while builds and other commands do. It takes nothing from under them: it keeps everything a running command has named, and a command names a thing before it looks for it or makes it.
- A thing that a build needs and a collection took out is made again by that build, or fetched again.

A neojac run for the first time (a new release, or one built again) starts a collection by itself where the store holds anything that is not its own: another neojac's, a project's, a program's or yours. If several commands start the same new compiler at once, one records it and starts the background collection. The other commands reuse that record. Commands can overlap the scan and cleanup, and can wait briefly while the collector verifies which entries it can take. That is the only collection that happens without `neojac store collect`: between collections the store keeps what builds left behind, and each new neojac's first run takes out what nothing holds any more.

Deleting the whole store when no command is running is safe too: the next command makes it again, and compiles everything once more. A program that reads from the store (above) does not start until it is built again.

### Nothing taken on trust

- **A thing is whole or not there.** It is written under a name of the command's own, written through to the disk, and only then renamed into place, so a machine that stops keeps a thing whole or does not have it at all.
- **Its size is checked every time it is taken.** Each thing an action's record names must have the size the record says, and each object a unit's entry names the size the entry says.
- **Its digest is checked the first time a project takes it**, when it is not among what the project's `.jac/roots/` already names. A command that runs for no project checks the size alone. A unit's facts and what it reported are checked against their digests whenever its entry is judged.
- **One that fails either check is taken out and made again.** No build fails for it: a unit whose entry names what the store lost, or holds short, is made again (`entry lacks <digest>`).

## Builds running at once

Builds share the store, and no command holds a lock on it for the time it runs: a thing in `content/` is never replaced, so it is read and written with no lock at all.

- **Collections and commands.** A command takes a shared lock on `collect.lock` to record a name in its own directory under `runs/`. The collector first reads the records of what projects, programs and users hold and lists entries it might remove. Commands can keep naming entries during that scan.
  - Linux watches the directories of project roots, program holdings and action records during the scan. A directory whose identity and contents stayed the same needs no second walk. The collector still follows newly held actions in that directory. If a watch cannot be set, events are lost or the platform lacks these notifications, the collector verifies the records again.
  - With the lock held exclusively, the collector reads the running commands' names and checks for new or changed records, including roots replaced since the first read. It moves each candidate that is still unclaimed into its own scratch directory by renaming it. A command that needs to record a name during this step waits for the lock.
  - The collector releases the lock before it counts the bytes and removes those files and trees. A command can use the original names again immediately. An entry added during collection, or one that loses its last reference during the scan, can remain until the next collection.
- **Builds starting at once into an empty store** all succeed: each makes the directories it needs, and every thing is placed whole under its digest.
- **Rust crates.** Builds that compile Rust crates run side by side, in one store. A build claims a crate, or a build script's run, while it makes it (a file of `claims/` it holds a lock on, which the system releases if the build is killed). Another build that needs the same one leaves it and does its other work; with nothing else to do it waits, and says so: `neojac: waiting for the crates another build is compiling`. Then it reads what the first made, or makes it itself if the first failed.
- **A directory `NEOJAC_STORE_DIR` names** may hold other files: neojac adds its tag and its own directories beside them, and neither a collection nor the installer's `--uninstall` touches anything else there ([Install](../start/install.md#uninstalling)).

## When a build has nothing to do

A build also records what it read, in the project's `.jac/build/` ([Projects](projects.md)), one record for each output. The next build of that output has nothing to do, and does not touch the output, when all of these are as they were:

- the compiler: the same neojac executable, by whatever name it was run, with the same toolchain (what it carries, or what `NEOJAC_CARRIED` names);
- the command line: the same arguments, with the paths in it made absolute, but `--diagnostics` and `--explain`, which change nothing a build makes;
- the output: as the last build left it;
- every file the build read: each module, annex, `jac.toml`, C source and header, package declaration;
- every path the build looked for and did not find: a platform variant (`main.linux.jac`) or an annex that did not exist then makes the build stale once it does;
- every directory it scanned for annex parts (`main.<part>.impl.jac`): a new part makes it stale;
- every environment variable it read: changed, set where it was unset (even to an empty value), or unset. For a family of variables read by prefix, a new member counts too. The record keeps a digest, never a value;
- the project's wiring: its `archwire.jac` judged whole and found right, with nothing of it changed since ([below](#the-archwires-record)).

A file the build never looked for (notes, the program it wrote, `.jac/`) changes nothing, whatever it does to the directory's time. A build with `--emit-ir` always runs. With `--explain`, a build that has nothing to do prints `unchanged <out>`.

When a build does run, it makes only the units whose source or reads changed ([above](#how-a-build-decides-what-to-make-again)), and links. A module rewritten with the same content makes nothing.

### The archwire's record

Every command judges the project's `archwire.jac` whole: every file under it, whichever program the command was run for ([What a command judges](../language/modules-wiring.md#what-a-command-judges)). That judgment is of the project and not of a program, so it is made once and recorded once, in `.jac/build/` beside the builds' records. It stands while these are as they were:

- the compiler, `archwire.jac` and `jac.toml`;
- the wiring of every Jac module under it: the imports it writes, its `__all__`, and which of the names wired into it it spells;
- what its own engine read of every Python, JavaScript and TypeScript file under it: its imports and the names it gives;
- every file of a crate or a C module `jac.toml` holds;
- which source files and folders each of its directories holds.

So an edit is judged for what it changes:

| An edit | What the next command does |
|---|---|
| A function's body, a comment, a file that is no source | Nothing for the archwire. A program that loads the module is built, with no judging; any other is up to date |
| An import, a wired name no longer spelled, a file added or removed, `archwire.jac` itself | Judges the archwire once, whichever program it was run for. A program that reads nothing of what changed is then up to date, and its build does nothing more |
| Something that breaks the wiring | Every command reports it, for every program, until it is mended |

`neojac check` reads the same record: a check of a program whose project's wiring stands judges none of it again.

Commands started together on a project whose wiring changed judge it once between them: the first judges, and the others wait for what it finds, their status line saying so. `neojac test`, which builds its test modules together, pays for one judgment and not one for each.

## The same bytes

A build is a function of its sources: a plain build of the same sources to the same output path writes the same bytes from an empty store as from a store any earlier builds and edits left, whatever units it took and whatever it made. A plain build's program names the store where it runs with a library there (its Rust modules' library), and on macOS its debug map names the store's object files by where they are on the machine that built it; a `--release` build is linked with neither, so it is the same bytes wherever it is built ([build](build.md#--release)).

## What goes wrong

| Message | Cause |
|---|---|
| `waiting for the crates another build is compiling` | Not an error: another build in this store is compiling Rust crates this one needs, and this one reads them once they are made |
| `cannot take the lock of the store <dir>` | The store's `collect.lock` cannot be opened or locked: check the directory's permissions, and that its file system takes locks |
| `cannot collect the store <dir>` | `neojac store collect` could not take the store alone |
| `it takes collect or nothing, not '<word>'` | `neojac store` was given a word that is not `collect` |
| `--carried makes what neojac carries, and takes no program` | `neojac build --carried` was given a program, or `--carried` given to another command |
| `--carried makes units a build takes one by one, and <why>` | `--carried` with a setting that makes the program whole (`--memory nogc`, a target that is not built apart) |
| `cannot write out the store this neojac carries: <why>` | The store a release carries could not be unpacked into the store's scratch: check the disk's space and the store's permissions |
