---
description: Translate C, C++, Rust, Python, JavaScript and TypeScript into Jac. Preview the plan, resolve draft markers and migrate checked modules with their project wiring.
keywords: port, porting, transpile, transpiler, translate source, neojac port, --mapping, --strict, port plan, partial, draft, replaced-by-neojac
---
# port

`neojac port` translates source files and directories into Jac. It checks complete
translations before installing them. When only part of a source can be translated,
port keeps the source in use and writes a separate **draft** with the missing work marked.

```sh
neojac port --check src             # preview the plan and unresolved sites
neojac port --check --json src      # get the report for a script or agent
neojac port tools/gcd.py            # translate one file
neojac port --strict vendor/shelf    # skip drafts and refuse incomplete sources
neojac port src/half.c -o build/jac # choose an output directory outside a project
```

## Read the result

| Exit | JSON `status` | What happened |
|---|---|---|
| 0 | `complete` | All selected sources that need translation passed. |
| 3 | `partial` | At least one source has a draft, or some sources completed while others were refused. |
| 1 | `failed` | No source could complete or produce a draft, or a strict run had a refusal. |

`--check` reports the same outcomes without installing translations or writing drafts.
`--strict` disables draft generation. In either mode, independent completed steps
can still succeed when another step fails. Check the report before retrying a batch.

## Finish a draft

For example, a `debugger;` statement in `tools/read.js` can leave the rest of a
function translatable. Run `neojac port tools/read.js` and open
`tools/.jac/port/read.js/read.jac`. Drafts live under
`.jac/port/<source filename>/` in the directory of the intended Jac output.
One source can produce several files, including target variants.

When a standalone translation needs a module that only has a draft, port saves
the translated consumer as a draft too. It can have no unresolved calls of its
own. Follow the dependency named in the report and complete that module first.
Check both modules together in their intended locations before using them.

For a draft meant for a non-native host, port records the host alongside the Jac
file, for example in `read.jac.host`. Keep both files in the draft directory while
you edit. The editor and `neojac check tools/.jac/port/read.js/read.jac` use that
host even after the last marker is gone. The draft directory does not contain
the project's wiring or dependencies. To run the completed module, place it in
its intended space and check the project first.

1. Follow the reported draft lines to each `__port_unresolved__` call. Its arguments
   record the source location and diagnostic code, the reason and the original lines.
   A marker can cover an enclosing statement or declaration. Check the surrounding
   logic and any markers in a separate `with entry` block.
2. Implement the missing behavior in Jac. A draft parses but has not passed the checks
   for a finished translation. Any remaining marker blocks checking and building with
   [E4057](../reference/diagnostics/e40.md#e4057), even in unused code.
3. Check the completed module in its intended space and compare it with the original.
   Review imports, project wiring and build tables before replacing the source.
   Alternatively, change the original to use supported constructs and run port again.

A rerun translates the **original source**. It never promotes or overwrites an edited
draft. Save your work elsewhere before moving a draft aside to generate a fresh one.
A source its reader cannot parse, a missing prerequisite or a failed project check
can leave no draft at all. Fix the reported problem before retrying.

## Supported sources

| Language | Files | Read by | Mapping |
|---|---|---|---|
| C | `.c`, `.h` | Clang: in a project for every target its C module compiles it for, else for every target neojac builds C for | [Porting C](../interop/port-c.md) |
| C++ | `.cc`, `.cpp`, `.cxx`, `.hpp` | Clang, the same way | [Porting C++](../interop/port-cxx.md) |
| Rust | A standalone `.rs` program or a Cargo library or binary target | rustc, for [every Rust target by default](#preview-the-plan) | [Porting Rust](../interop/port-rust.md) |
| Python | `.py` | CPython | [Porting Python](../interop/port-python.md) |
| JavaScript, TypeScript | `.js`, `.mjs`, `.cjs`, `.ts`, `.mts`, `.cts`, `.jsx`, `.tsx` | TypeScript | [Porting JavaScript and TypeScript](../interop/port-javascript.md) |

Each language is read by its own compiler, the one neojac ships, so port sees a source exactly as
a build of it does: its types, what every name refers to, its macros expanded. A language's
mapping page lists the constructs it translates and the limits of that translation.

## A port

`gcd.py`:

```python
"""Greatest common divisors."""


def gcd(a, b):
    # Euclid's algorithm.
    while b != 0:
        a, b = b, a % b
    return a


if __name__ == "__main__":
    print(gcd(1071, 462))
```

`neojac port gcd.py` writes `gcd.jac`, a module of a `cpython` space, whose parameters are as
the source left them, unannotated:

<!-- example: not checked: a module of a cpython space, where a parameter may have no annotation -->
```jac
"""Greatest common divisors."""

def gcd(a, b) -> any {
    # Euclid's algorithm.
    while b != 0 {
        (a, b) = (b, a % b);
    }
    return a;
}

with entry:__main__ {
    print(gcd(1071, 462));
}
```

- **The Jac is in neojac's one layout**, as [`neojac fmt`](fmt.md) writes it. Outside a project
  the source's comments and docstrings are in it, at the declarations and statements they belong
  to. When C or Rust declarations differ by target, port uses the source location of
  each leading comment to print it once, even if a target omits the following declaration.
  Identical comments at different locations remain separate.
  A project's source carries none, so there they go as [`fmt --fix`](lint.md#fmt---fix) has
  them go: they are removed, or, where the project's `jac.toml` says `notes = true` under `[fmt]`,
  kept in the module's notes annex, `notes/<module>.md`, under the declarations they belong to
  ([The notes annex](lint.md#the-notes-annex)). A module of a `cpython` space keeps its
  docstrings, which are the `__doc__` Python reads.
- **A complete translation is checked before installation.** Port runs everything [`neojac check`](check.md) runs on
  what it made, and writes it only when that finds nothing: outside a project, a Python file's
  Jac as a module of a `cpython` space and a `.tsx` or `.jsx` file's as one of a browser space,
  other JavaScript's and TypeScript's as one of a node space, and C's, C++'s and Rust's natively,
  where what they use runs; in a project, the project as the port leaves it, a file a C or C++
  module's `jac` list now holds as the module's program builds it (`neojac run <module>`),
  through the reading of its unit.
- **The same source gives the same Jac.** Nothing in a port is a guess: every fact comes from the
  source's own compiler.

## Same behavior

A complete translation prints what its source prints, exits as it exits and raises where it raises. Where Jac
means something else than the source, port writes the Jac that keeps the source's meaning, even
when no one would write it by hand. C's `/` rounds toward zero and Jac's `//` toward negative
infinity, so `n / 2` of a signed `n` is written with a test of its sign:

```c
static int half(int n) {
    return n / 2;
}
```

```jac
def half(n: i32) -> i32 {
    return n // 2 + 1 if n % 2 != 0 and n < 0 else n // 2;
}

with entry {
    print(half(7), half(-7));
}
```

```output
3 -3
```

- **What the source leaves undefined may become defined.** A signed overflow is undefined in C,
  and the Jac raises `OverflowError`.
- **A port checks at run time no more than its source does.** TypeScript's types are erased, so
  JavaScript holds a TypeScript program to none of them. A place a port writes (a parameter, a
  variable, a field, a property, a return, an element) keeps the type TypeScript gives it only
  where every value that reaches it has that type with no conversion from `any`. A value TypeScript
  took on trust (an `any`, a cast that is no upcast such as `v as string` of an `unknown`, `v!` of
  what may be null) is `any`, and so is every place it reaches, through every file of the run; no
  run-time check is written that the source did not write as a test. What TypeScript did check is
  kept, so typed code stays typed where its types are true. A Python annotation is carried as the
  Python object it names, which Jac reads as `any` ([Porting Python](../interop/port-python.md)).
- **Closures keep the source language’s binding rules.** In Python,
  `[lambda: x for x in range(3)]` returns three functions that all read the last value, 2.
  Port uses [`for shared x in range(3)`](../language/functions.md#nested-functions-and-closures) for this target. An ordinary Jac
  comprehension gives each iteration a separate variable.
- **Port flags translations that would change the meaning.** A Python integer literal
  keeps its full precision in a CPython space. Port reports E4005 for a literal outside
  the signed 64-bit range when the target uses native Jac integers.

## What a path names

CPython reads each distinct Python source once for its syntax, scopes, constants, definitions
and guarded imports. The store can reuse this reading for identical bytes in another directory
with the same compiler and reader. Port resolves the imports from the current location. For
larger sets of new sources, batches run in parallel as CPU and memory allow. Diagnostics
follow the order of the sources.

- **A file** is known by its extension, and one port does not translate is E4004.
- **A directory** is every source under it that port translates.
- **A C or C++ source is ported with the header of its name**: `geom.c` and `geom.h` are the
  module `geom`.
- **A directory with a `Cargo.toml`** uses Cargo’s library and binary targets. Cargo supplies
  the names and paths, including explicit `[[bin]]` paths. A file such as `src/main.rs` selects
  the binary even when the same package has a library. Run its Jac entry point with
  `neojac run src/main.jac`. Port refuses a module shared by multiple targets because each
  target can give it a different meaning.
  Cargo also selects integration tests, including tests with a declared path. For a library
  in `src/lib.rs`, their `#[test]` functions join `src/lib.test.jac` and call the ported library.
  Run them with `neojac test src/lib.jac`. When you select a test by its path, include the
  source it joins in the same command, for example
  `neojac port --check checks/contract.rs src/lib.rs`. The order of the paths does not
  matter. If you omit the parent, [E4056](../reference/diagnostics/e40.md#e4056) names it.
  In a package with only binary targets, the tests
  join the first binary's annex. Use `neojac test commands/tool.jac` for a binary declared
  at `commands/tool.rs`. Tests that use `CARGO_BIN_EXE_*` to launch a compiled binary
  still require Cargo.
- **A `.rs` file outside a Cargo project** is a standalone program. Its entry point runs only
  when the Jac file is the main module.

For a source governed by a [project](projects.md) manifest and an `archwire.jac`, port
can update the project's wiring and move the original source. If the project requires an archwire and lacks one, the check fails with E2231.
Where a module can stand alone, port keeps the original and writes a
[standalone translation](#outside-a-project).

## In a project

Port reads a wired project's sources as the project builds them and moves each module
from its language to Jac in one change.

**What a path names is what `jac.toml` says.** When a command names paths in several
projects, each project's own manifest determines its exclusions.
A directory is every source of the trees
`jac.toml` describes under it, in every language, and not what `[project] exclude` leaves out
nor what neojac set aside in `replaced-by-neojac/`. A directory with an `archwire.jac` of its own is
read as that archwire describes it. A path `exclude` leaves out is E4006, one under a directory
neojac never reads as source (`node_modules`, `replaced-by-neojac/`) E4044, and one into a C module
or a crate `jac.toml` holds no table of, which its own manifest builds as a dependency, E4045: the
module nearest the path, where one holds another. A C, C++ or Rust source that no table builds, in
no C module's `sources` and in no crate, is E4046. A C module whose table says `vendored = true` is another project's code kept in this one
([C modules](../interop/c-modules.md#the-manifest)): it is built as it is, port reads
none of it, and a path into it is E4011.

**A header is the project's when it is a file of the project.** One under the project's
directory that `[project] exclude` leaves out, under a directory neojac never reads as source, or
under the store's `lib/` (what a table names through `{lib}`, wherever the store stands, in a
checkout of neojac too) is a system's, as one outside the project is: what it declares is a
system's, and its `static inline` functions are bound, where one of the project's that no C
module holds is E4030.

A C++ source can use classes and methods from headers installed outside the project. When a
module or a wired dependency supplies the include directory, port resolves those names through
the source file's own C++ interface, with its headers and flags for each target. For example,
a source that includes `v8-locker.h` can call `v8::Locker::IsLocked` even if the module's public
headers expose only a C API. The installed header stays in place.

**Each file is read as its build reads it.** Python with its package, so a relative import names
a module of the project; C with its module's table in `jac.toml` (its includes, its defines, its
own file's flags), for the platforms the module compiles it for (one compiled for none is E4007);
JavaScript and TypeScript in the program of the nearest `tsconfig.json` or `jsconfig.json`
(`tsconfig.json` wins in the same directory), with its libraries, module resolution and
inherited `paths` and the packages of its space's npm tree, where a package it imports is found wherever
the file stands (a relative import stays its own directory's); Rust with the features the project builds the crate
with: those of the `[extensions]` row whose `cargo` is the crate, else its defaults (two rows
naming it with different features refuse it). In a project, port groups a Cargo package's
library and binary crate roots, their modules and the active integration test targets.
A refusal keeps the package together. [E4056](../reference/diagnostics/e40.md#e4056)
names each affected file and its role in the package. Independent sources can still port.
When a whole crate ports and its Jac code still imports Rust dependencies, the
`[cargo."<directory>"]` table in `jac.toml` keeps the package name, version and edition.
The library path names the translated module (for example, `src/lib.jac`), even when
only its test annex imports a dependency. The table keeps the dependencies the module
imports (`bstr`) and the dev-dependencies its tests import (`expect-test`), each as the
crate's manifest gave it, with their pins in `jac.lock`. Features and dependencies the
port lowered away (`pyo3`) go. If no dependencies remain, the Cargo table goes too.
Each `[extensions]` row built from it names the Jac instead, `jac = "src/py.jac"`,
the port of the file that holds its `#[pymodule]`, its features dropped
([Extension modules](packages.md#extension-modules)). The `Cargo.toml` and `Cargo.lock` neojac
writes from the table are written again from what it keeps; a run that is refused or stopped
puts all of it back, as it puts back the rest.

When a crate no longer needs a Cargo manifest, port removes the crate from its workspace's
`members` and `default-members`. If a member glob such as `crates/*` still matches the
directory holding the translated Jac, port adds that directory to `exclude`. The glob still
picks up other crates, including new ones. When only a `default-members` glob matches a
directory removed from the explicit members, port lists the remaining matches by name.

A C file a unity build compiles only through another source's `#include` is read in that
source's translation unit, and ports with it: the source and
the files it includes port together or not at all (E4010 for such a file ported alone or held
back, E4043 for the source held back).

**What calls a ported C file is checked with it, and says at each call what the C interface did.**
A Jac module wired to a C file, or importing it, is checked with the Jac the file ports to, and
an error of it refuses the step (E4008, with the error shown). When the C interface narrowed
an argument, port makes that conversion explicit in the caller. For example, a Jac `int`
passed to a C `int` parameter becomes `i32(n)`. An out-of-range value still raises
`OverflowError`. A Jac `float` passed to a C `float` parameter becomes `f32(v)`, preserving the
rounding at the call. Port uses the function and parameter the original call resolved to.

Through the C interface a
`const char *` parameter took a `str` and a result gave one, `None` for `NULL`
([C modules](../interop/c-modules.md#what-jac-binds-from-the-headers)); the ported function takes
and gives the `ptr[i8]` its C did. So port writes, at each call of the function where the Jac
gave a text or took one, what the interface did there: an argument that is a `str` is
`ptr[i8](s)`, the same bytes, NUL-ended and alive for the call, and one that may be `None`
passes the null pointer for it; a result is
`do { c_text = name_of(k); None if c_text.is_null() else str(c_text) }`, the text copied, or
`None` for a null, under a name the module uses nowhere else. A result a statement discards is
left as the pointer. What is no such call (a function passed as a value, a `bytes` given for
the text) is left as it was, and the check refuses it.

**Checking reuse.** Run `neojac port --check --explain src` to see what changed for C, C++,
Rust, JavaScript and TypeScript. For example, `tree app/show.cpp:linux-x86_64 read` means Clang read that
translation unit for that target. When the source, flags and headers match a stored reading,
the line ends in `found`. A `uses merged C:` line identifies the combined import graph by
digest. It can be reused in another checkout when the inputs and file ownership agree.
The report includes any interfaces the check used.

For JavaScript and TypeScript, `tree src/main.ts found` means the TypeScript program's
stored readings were reused. A line ending in `read` means the reader ran again. The
reader checks the inputs of every program in a batch before reusing it. A change
to a declaration, an inherited configuration, the files matched by a glob or a
previously missing module can make the reader run again for the batch.

The first time a checkout reuses a reading from another directory, TypeScript
constructs the program to check resolution and module format. The reader also
compares the declarations it would emit for a project. A successful check
still reports `found`. Later runs in that directory can recheck the recorded
inputs without constructing the program again. This includes missing files,
such as a `package.json` above the checkout that could change strict mode.

For Rust, each `cargo` line names a package, target, command and plan identifier.
It ends in `planned` when Cargo resolved the build graph and `found` on reuse.
A matching `cargo-metadata` line ends in `read` or `found`. Targets can share
the same workspace metadata while each resolves its own dependencies and features.
Cargo expands `members` and `default-members` again before reuse. A new matching
directory or an edit to a member manifest invalidates the metadata and dependent
plans. A function body edit can reuse both while rustc reads the new source.

A `rustc-cfg` line reports how many build scripts in a Cargo plan shared one
query for target settings. The compiler, target and flags must agree. Each
script still receives its package's [features and profile](../interop/rust-modules.md).

A `uses Rust:` line identifies an import graph for a crate. Reuse depends on the
source files, Cargo configuration, environment and dependency inputs.

A `metadata dep checked` or `metadata dep found` line reports Rust type
information used to read a dependency. Build scripts, procedural macros and
the crates they execute still need compiled code. The same dependency can
therefore appear under both `metadata` and `crate` in one run.

A `rust-modules` line names a crate whose source directory port scanned for
module files. Port shares that file list across source discovery and import
checks for the rest of the run. It checks each output layout separately.

A `rust-facts` line names the input, target and build mode. `decoded` means port
read and validated the facts from rustc. `reused` means the same bytes had
already been decoded for a module or target in this run. For example, a crate's
integration tests can reuse its ordinary library facts while reading their own
test facts. Port drops decoded data once the next set of readings no longer
needs it.

Each `rust-lower` line names the source file and the target for its Jac output.
`lowered` means port translated that file for the target. `absent` means the crate
omits it on that target. A line ending in `shared linux.x86_64` means port used the
same result as Linux x86-64 in this run. It still asks rustc for every target.
Sharing requires identical compiler output and dependency information for both
the normal build and the test build. Even a difference confined to a test can
require distinct Jac output.

A port that writes files also accepts `--explain`. With `--check --json`, the lines are
in the `explain` array.

The [store](store.md) keeps the readings used by the latest completed `port` report
and the latest completed `port --check` report separately. This includes partial results
and refusals, so retrying after collection can reuse unchanged sources. An edit causes
the reader to check the new input. Neither a preview nor a refusal displaces the
readings from the last successful translation.

### Preview the plan

`neojac port --check` lists each module after the project modules it imports.
Modules that import each other form a single step. Add `--json` for a single JSON
document on standard output. Diagnostics go to standard error.

To investigate one Rust configuration, run
`neojac port --check --target linux-aarch64 --json my_crate`. Choose
`linux-x86_64`, `linux-aarch64`, `macos-aarch64`, `macos-x86_64` or `windows-x86_64`.
The preview checks the selected platform's normal and test configurations.
It checks Rust interfaces and generated adapters using crate metadata. Build
scripts and procedural macros still run on the host. The preview skips linking
for the target, so it cannot verify that every native library or symbol will
resolve. Its status, counts and plan cover **only that platform**. A skipped
target might work or fail. Run again without `--target` to check the full
translation before installing it.
The option requires `--check` and Rust sources.

| Field | Contents |
|---|---|
| `status`, `summary` | The [outcome](#read-the-result) and counts of `complete`, `partial` and `refused` sources and `source_gaps` (unresolved source sites). |
| `configuration` | Only with `--target`. Names the selected `target`, `skipped_checks` (currently `target-link`), `skipped_targets` and any `skipped_sources` outside the active modules in a crate directory. |
| `ports` | Completed `source` and `out` pairs. When formatting produces implementation or notes files, `annexes` lists their paths. Test annexes have their own pairs and may combine several sources. |
| `partial` | One record per draft source, with `source`, `outputs`, `preserved`, `unparseable` and `sites`. If a required module has a draft, `blocked_by` names the source holding back an otherwise translated consumer. Its `sites` is empty. |
| `refused`, `declarations` | Source paths without a translation or draft, and TypeScript declarations kept in place, respectively. |
| `plan` | Each step's `modules`, `files`, dependencies (`after`), whether it `ports` and whether it can go `now`. |
| `notices`, `explain` | Additional notices when present and reuse details when requested with `--explain`. |

Each site records `code`, `reason`, `help`, `kind`, `original` and `source`, with
`line`, `column`, `end_line`, `end_column` and `column_unit`. Use the reported units
(`utf8-byte`, `utf16` or `unicode`) when mapping columns to source text. `facts` holds
reader details by target or under `source`. Each entry in `locations` gives a draft
`file` and `line`. A single source issue can appear in several outputs.

`preserved` lists existing drafts that differ from the new translation. Marker lines
reflect the files you have edited. A removed marker can leave `locations` empty.
`unparseable` lists preserved drafts whose syntax prevents locating markers. The
source issues still appear in the report. Agents can use the
[`port_preview` tool](code.md#neojacs-tools-for-an-agent) to read the same report.

A check leaves the project as it found it. What it tries in
place (`jac.toml`, `archwire.jac`, and every manifest written from `jac.toml`: a crate's
`Cargo.toml`, a C module's `cmodule.toml`, a tree's `package.json` or `pyproject.toml`) is put back with its text and its times of
change, so a build or another check after it finds nothing changed, and a second check of a
crate takes cargo's plan of it from the project's `.jac/build/<builder>/state/`.

```text
$ neojac port --check shop
the plan, each module after those it imports; a group ports together:
  1. shop: now
  2. shop.mathx: now
  3. shop.ping, shop.pong (together): now
  4. shop.report, after shop.mathx
  5. shop.use, after shop.mathx
port: 6 sources would port
port: complete. 6 checked.
```

**A run follows the plan.** Each step of it is one change, made in the plan's order: a module
that imports one the run refuses, or does not port, is held back with it (E4012), unless its Jac
can import the one left behind as it stands (a module of the language its space's host runs, a
JavaScript module in a JavaScript space and a Python module in a `cpython` space, which a Jac
module of the space imports as any module of its space), and every other step that checks is
written. Where a module of a group is refused for its own code, each other module of the group is
E4012 too, naming that one: modules that import each other port together.

**A step is one change.** Porting a file in a project:

- writes its Jac beside it, under its name, laid out as the project's lint rules want it: the
  declarations in the module and the bodies in its annex, `impl/`, with no comment and no
  docstring but the one the module opens with (a module of a `cpython` space keeps its
  docstrings). That one is the source's own, a Python module's docstring; where the source has
  none, it names the source, `"""Ported from use.py."""`, for its author to write what the module
  owns in its place. Where the project says
  `notes = true` under `[fmt]`, what its comments and docstrings say is written whole in its
  notes annex, `notes/<module>.md`;
- moves the source to `replaced-by-neojac/`, at its path in the project;
- writes its imports of the project's modules as wires in `archwire.jac`: a module that
  `shop/use.py` imported, `from .mathx import gcd`, is the wire `shop.mathx ++> shop.use { gcd }`,
  naming what the Jac reads, and the module's Jac imports nothing of the project at its top level.
  For a CPython space, `port` records the local names that top-level Python imports
  bind on these wires in `jac.toml`. The key is the importer's Jac path from the project root.

  ```toml
  [port.python]
  "shop/use.jac" = ["gcd"]
  ```

  Keep this table with the translated modules. When renaming a module or a binding, update
  its path or local name here too. A listed name uses [Python binding rules](../interop/python-classes.md)
  even when its provider is now Jac. Removing a name restores Jac's live binding for
  an imported global.

  Keep the names in source order. A nested list holds the names bound by
  one `from` statement. For example, `from stock import cost as price, size`
  followed by `from stock import sku` gives this entry.

  ```toml
  [port.python]
  "shop/use.jac" = [["price", "size"], "sku"]
  ```

  Python calls the import hook with `("cost", "size")` together and then
  `("sku",)` separately, even if the wire lists all three names. If you move
  a name to another provider, change it to a whole-module import or give it
  different lazy timing, that change splits the group. The current wires
  determine the module and original name Python reads. Each local name
  may appear only once.

  A Python body import stays at its execution point. If every lookup
  of a named member is in a `try` suite with handlers, the port can write
  a [fallible wire](../language/modules-wiring.md) such as
  `shop ++> shop.use { token? as value }`. Python decides whether a
  raised error reaches a handler. A package member with a possible child
  module keeps both dependencies and Python's package lookup order.

  If a Python import from outside the project precedes a project import, the
  table also records that order. For example, `import fractions as ratios`
  followed by `from .mathx import gcd` gives this entry.

  ```toml
  [port.python]
  "shop/use.jac" = { bindings = ["gcd"], after = { gcd = "ratios" } }
  ```

  `bindings` is the same list of names as above. Each key in `after` names a
  wire binding and the value names the inline import it follows. If loading
  `fractions` fails, Python never reaches the import of `mathx`. When editing
  imports, keep the names in `after` in sync. A pair with a missing name
  has no effect. Imports that follow executable code or rebind a name run
  at their original position in the module's code.

  When the source has no docstring or its first paragraph exceeds the
  [summary limit](../language/modules-layers.md#what-a-box-says-it-is-for),
  the Jac module opens with a generated summary. In a CPython space the
  original value stays in the leading `glob __doc__: any` declaration.
  The table marks this with `doc = true`.

  ```toml
  [port.python]
  "shop/use.jac" = { bindings = ["gcd"], doc = true }
  ```

  A dependency can read the original docstring, or `None`, as soon as it
  starts importing. The declaration does not run again after the imports,
  so changes made by the dependency survive. Edit the string literal or
  `None` in the Jac file to change the value. Set `doc = false` to give the
  declaration ordinary Jac assignment order. An invalid flag or a missing
  declaration with `doc = true` is E5158.

  An import in a function stays where it loads ([an import in a code body](../language/modules.md#an-import-in-a-code-body))
  and gets its wire too; a re-export (`export { total as summed } from "./total"`) is an `include`
  wire, `include web.total ++> web.gives { total as summed }`, naming every name it gives.
  The provider can stay in JavaScript in the same space. For example, after porting just
  `gives.js`, its re-export of `total` still refers to the binding in `total.js`. A
  path alias from the project's `paths` (`import { total } from "@/total"`) is the
  wire of the module the alias resolves to, `web.total ++> web.halve { total }`. A Jac
  module keeps its source's stem as written, so a source whose stem is no identifier
  (`web/twice.gen.ts`, `lib/tally-error.js`, CPython's `clinic/funcobject.c.h`) ports to
  `web/twice.gen.jac`, a module named by its quoted path
  ([modules](../language/modules.md#a-module-whose-name-is-no-identifier)): every import of it
  is `import from "./twice.gen" { twice }`, and the archwire names it as it named the source,
  `"web/twice.gen" ++> web.show { twice }`. A source whose stem's last part would make its Jac
  something else is refused (E4052), to be renamed first: an annex's (`impl`, `test`:
  `sum.test.js` would be the test annex of `sum`), or a variant's (an operating system, a
  processor, a space's host) where the project names the source as a module of its own and not
  as that variant of the module the rest of its stem names. A JavaScript or TypeScript source
  whose stem ends in a JavaScript host's tag and whose base (a source or a Jac module of the
  rest of its stem) stands beside it is that base's variant: it ports to one
  (`lib/_sys_platform.hermes.js` to `lib/_sys_platform.hermes.jac`), read and checked in a space
  of that host. A variant ports after its base: while the base is JavaScript or TypeScript and
  not in the run, the variant is refused before it is lowered, naming the base (E4012), and in
  one run the base is lowered first and the variant's step of the plan comes after the base's;
- keeps the wires of the files that stay in their language and use it: a `-->` wire declares an
  import their own source writes (C's `#include` and calls, JavaScript's `import`), and it now
  names what they take of a Jac module; a name such a wire gives from a C source that the Jac
  module no longer gives (a macro the source set before a header that reads it, as CPython's
  getargs.c sets `PY_CXX_CONST` for `pyport.h`) leaves it; a C source leaves its module's table
  in `jac.toml`, and a module that builds a program is still that program: once its `main` is
  Jac, `neojac run <dir>` runs it by its name as it ran the C
  ([C modules](../interop/c-modules.md#the-manifest)); a crate the project wires whole into a C
  module (`user ++> caller;`) is rewired the same way: its Jac module is wired to each file of
  the C module that declares what the module gives, by those names
  (`user.src.lib --> caller.caller { db_close, db_open, db_use }`), the crate's own wire goes,
  and a layer pattern that named the crate is widened (`user` becomes `user.*`). A Jac
  module can call the same crate directly. Its wire follows the translated function
  (`user ++> main { twice }` becomes `user.src.lib ++> main { twice }`).
- and makes all of it only if the project then checks. Otherwise nothing of that step is
  written (E4008, at its first source, after the errors the check found): its sources stay, and
  `archwire.jac`, `jac.toml` and every manifest written from it are as they were for it.

```text
$ neojac port shop/use.py
shop/use.py -> shop/use.jac
shop/use.py -> replaced-by-neojac/shop/use.py
port: complete. 1 checked.
```

- **The C that stays calls the Jac.** A C source of the module that is not ported, and called a
  function of the ported file or read its data, calls the Jac module's function and reads its C
  data through its wire, by the header beside the Jac module or the module's own headers
  ([C modules](../interop/c-modules.md#calling-jac-from-c)). Which module gives a name is a fact
  of each target: of two parts of a source that define one function, each for the platforms
  that include it (CPython's `thread_pthread.h` and `thread_nt.h`), the C of a target calls the
  one its own build has.
- **A C++ header can declare a function implemented in a different source file.** When the
  function and its caller move to Jac, the header still connects the definition to any C++
  callers. The implementation takes native types declared by that header from its C module.
  For example, if `change.h` declares `count(const Range*, int)` and `bump.cpp` defines it,
  the port of `bump.cpp` can use the native `Range` while `change.jac` calls `count`.
- **Port keeps a header while another translation unit still needs it.** A header beside a
  source of its stem (`count.h` beside `count.c`) is, once the source is Jac, the Jac module's
  face to C, which the C that stays includes to call it. It moves to `replaced-by-neojac/`,
  beside its source, in the run in which nothing that stays reads it: the run that ports its
  last reader, or any later run, since every run judges every header whose source is Jac. What
  reads it:
  - a C or C++ source a C module's table lists, on each platform the module is recorded for,
    whose compile opens it, through another header too;
  - a C or C++ source in the module's directory that no table lists: another system's file, which
    no record of this copy has read, so it cannot be said not to include the header. Every
    ported header of its module stays until a record of its platform reads it, and the next run
    moves those nothing reads;
  - a Jac module listed in `jac` whose translation unit opens the header, directly or through
    another header. For example, after porting `one.cpp`, the table
    `[c.duo.files."one.jac"]` can list `headers = ["stock.h", "tag.h"]`. If `one.jac` reads
    `tag.h` for `Tag`, port keeps it after `tag.cpp` moves. Clang reads each translation unit
    with its own flags on each recorded platform. An include active on just one of those
    platforms still keeps the header in place.

  A table's `headers` naming the header is not a read of it (a face is no C module's header,
  [C modules](../interop/c-modules.md#the-manifest)), and a face written by hand, with no
  source of its stem in `replaced-by-neojac/`, never moves. The move is one of the step's
  changes: journalled, and put back with the sources where the project would not check. For a
  header whose source ports in this run and that stays, port says why, in one of three forms:

  ```text
  native/count.h stays beside native/count.jac: native/unity.c, which stays C, includes it
  native/count.h stays beside native/count.jac: 1 source of its C module that no record has read (native/beos.c) may include it, until a record of their platform reads them
  duo/tag.h stays beside duo/tag.jac: duo/one.jac, a Jac module of its C module, reads it through its files table
  ```

  The run that moves it says so as it says a source's move,
  `native/count.h -> replaced-by-neojac/native/count.h`.
- **A C module's ported sources stay its code.** Port takes each off the module's `sources` and
  lists its Jac in the table's `jac` ([C modules](../interop/c-modules.md#the-manifest)): native
  code the module is built from, never an npm tree's space, even in a directory the tree's
  `files` names. The Jac module's files table keeps the flags the source was compiled with, and
  holds the headers its source included, in their order, with the macros it set before them:
  the Jac binds what its source's translation unit declared, read as the source read it. A
  module all of whose C++ sources are ported keeps `language = "c++"`. A header
  library under `node_modules` the module includes (node-addon-api's) is wired to the Jac as any C
  module is (`node_modules.kit.kit ++> addon.twin { Tally }`). So a Node addon built from the
  module is built from the Jac and loads in Node as the C++'s did
  ([Extension modules](packages.md#extension-modules)).
- **A Python project's tests and scripts are its space's clients.** A file of the project's tree
  that its wheel does not list (`tests/`, `scripts/`, a `setup.py`) imports the package as the
  space builds it, so it holds no module back, and its Python import of a ported module reaches
  the Jac. A module the wheel ships ports too: port lists its Jac in the project's `[wheel]`
  `files` in its source's place (`fastlib/api.py` becomes `fastlib/api.jac`), and the wheel
  holds it as Python's own module ([Building and testing a Python project](packages.md#building-and-testing-a-python-project)).
- **A JavaScript file reads a ported module as its JavaScript stood.** A later run ports a file
  that imports or requires a module an earlier run made Jac: the reader takes the Jac module's
  names, its `default` and, in a CommonJS directory, its exports as the JavaScript module gave
  them. Node keeps the original CommonJS path (`./db.js` or `./db.cjs`) even after the last
  caller in the project ports. An external caller can still require a class by that path and
  use it with `instanceof`. For a standalone Node space, `emit-js` also writes the project's
  `package.json` that governs each shipped module at the same relative path. Node reads the
  package type and resolves a call like `require('../package.json')` there.
  A module ported from TypeScript gets a face beside it, `<stem>.d.ts`, with TypeScript's own
  declarations of the source, which the reader and the TypeScript files that stay read of the
  Jac module ([A project's own JavaScript](../interop/npm.md#a-projects-own-javascript)); the
  journal records it with the change. Port keeps an existing declaration file. When
  `view.js` and `view.d.ts` share a directory, a wire names `view` both before and after
  port. A standalone declaration file such as `env.d.ts` holds no code and stays in place.
  `--check` lists it in `declarations`.
- **A ported module keeps its JavaScript format.** In `jac.toml`, port records each
  Jac path relative to the project root and the source extension it replaced. For example,
  after migrating `lib/counter.mts`, the manifest contains this entry.

  ```toml
  [port.javascript]
  "lib/counter.jac" = ".mts"
  ```

  Node builds expose `lib/counter.mjs` and check its matching `lib/counter.d.mts`.
  An unrelated `lib/counter.d.ts` stays in place. The mapping travels with the
  project even if you leave `replaced-by-neojac/` behind. When you move a Jac file
  within the project, update its path here too.

  For a Node `.js` file, port asks Node to classify the source without running
  it. When the package has no explicit `type` or there is no `package.json`,
  this preserves the difference between a CommonJS value returned by
  `require("./lib/store.js")` and the namespace of an ES module.

  ```toml
  [port.javascript]
  "lib/store.jac" = { extension = ".js", format = "commonjs", exports = ["get"] }
  "lib/view.jac" = { extension = ".js", format = "module" }
  ```

  An explicit `"type": "commonjs"` or `"type": "module"` in the governing
  `package.json` takes precedence when you build.
- **ES imports of CommonJS keep Node's static names.** For a CommonJS `.js` or
  `.cjs` file, `exports` lists the names Node detects in the source. For example,
  `exports.get = get` allows `import { get } from "./lib/store.js"`. A key added
  dynamically may be present on the default export alone. `reexports` records
  module specifiers such as `"./store.js"` in `module.exports = require("./store.js")`.
  If you change the public API in Jac, update those lists to match what you
  want ES importers to see.
- **CommonJS can load a file that stays in JavaScript.** A generated wire such
  as `lib.half as required_2 ++> lib.twice;` connects the two modules. In the
  `[port.javascript]` entry for `lib/twice.jac`, `requires = ["required_2"]`
  tells Node to load that dependency when the binding is read. A load inside a
  function waits for the call. An earlier local assignment keeps the value it
  captured even after cache eviction. If you rename the alias on the wire,
  update its entry in `requires` too.
- **Node scripts keep their interpreter.** If a source begins with a hashbang
  such as `#!/usr/bin/env node`, port saves that line and the file's execute bits
  alongside its extension. A script executable by everyone has this mapping.

  ```toml
  [port.javascript]
  "bin/tool.jac" = { extension = ".js", format = "commonjs", exports = [], hashbang = "#!/usr/bin/env node", execute = 73 }
  ```

  `emit-js` writes the hashbang at the start of `bin/tool.js` and on POSIX restores
  the requested execute bits. The value `73` is octal `0111`. Use `0` to keep the
  interpreter line without making the file executable.
- **A ported npm tree keeps its source paths.** For tools that read the declarations
  themselves, see [file-based code generators](../interop/npm.md#a-projects-own-javascript).
  The project's tests, scripts and build run
  on what its space emits, laid out as a tree of the source's shape: at each ported source's
  place a forwarder of the source's own name and extension that gives the module (`main.tsx`,
  `auth.setup.ts`, `counter.mts`), a TypeScript module where the source was one, and what the
  space emits apart in the laid tree's `.jac/`, each module's face beside its emission. No face
  stands among the tree's own files. The Jac file stands at the source's place too, a link to
  the project's file, and the source maps name it there: a test runner reports a ported test's
  failure at `tests/login.spec.jac:24:5`, where it reported `tests/login.spec.ts:24:5`, and its
  file filter names a ported test by its stem (`login.spec`). `neojac test`, `neojac npm run build` and `neojac npx vite
  build` run there, with the tree's configuration as it is, so a tool that matches a file by the
  source's name (a test runner's pattern, an `index.html`'s script) finds its forwarder ([A
  project's own suites](test.md#a-projects-own-suites)). A file that stays and imports a source
  by its TypeScript extension (`import { bump } from "./counter.mts"`) reaches its forwarder. The
  laid top stands for the project's top: a path that leaves the tree (`../../.env`) reaches the
  project's own file, as it did from the source tree.
- **A module imported by a file of no space** (a script outside every space and every Python
  project's tree) is refused (E4009): that file would have nothing to import.
- **`-o` is for standalone translations.** A wired module's Jac goes beside its source.
  When `-o` names a directory, a file named on the command line goes directly into it.
  A directory named on the command line keeps the relative paths of the files inside it.
  C and C++ files outside a project import one another relative to their Jac outputs.
  A name that needs quoting keeps its spelling. For example, `main.c` calling a function
  from `parts/stock-items.c` can produce `import from "./parts/stock-items" { item_take }`.
  Python files keep the package directories whose `__init__.py` files are part of the
  translation. For example, naming `shop/__init__.py` and `shop/prices.py` together puts
  both outputs under `shop/`, so `from shop.prices import price_of` still names the module.
  JavaScript and TypeScript imports between the translated files follow their output
  paths. If two sources would write the same Jac file, port refuses both (E4003).
- **Port protects existing files, including during `--check`.** Before moving a source, port
  checks the new Jac files, their annexes and the destinations under `replaced-by-neojac/`.
  A C++ header generated for a class that stays in C++ (`<stem>.kept.h`) has the same protection
  from the moment the reader first needs it.
  An occupied destination, a file where a directory would go or a symbolic link in the
  destination path within the project stops that change (E4003). Review the existing file
  and move it somewhere safe before retrying.
- **One writer at a time.** A run that can change the project holds an exclusive claim
  (`.jac/port/claim`). This includes an in-place `--check`, which tries changes and then
  undoes them. A second run that needs the project is refused until the writer finishes.
  Runs that only read the project can share the claim. Give each its own `-o` directory
  outside the project. If a previous run needs recovery or the project needs generated
  manifests, the run still needs an exclusive claim. A run that dies releases its claim.
- **An interrupted port can be recovered.** Before changing the project, port records
  the files it replaces, creates or moves in `.jac/port/journal.json`. This includes the
  manifests it generates from `jac.toml` while reading the project. A dry run or a
  wholly refused port restores those files and removes directories it created that
  are still empty. A successful step keeps its headers and updated manifests.
  Ctrl-C restores the project immediately. If the process is killed, run
  `neojac port --check` on the original path. Port first undoes the interrupted
  change and reports which files it restored.
- **Recover before using the project.** Until recovery, `check`, `build`, `run` and
  `test` report E4013, even if the interrupted run already moved the source.
  The same guard applies to parsing, formatting, precommit checks, project queries,
  architecture views, development builds and space emitters. You can still pass a
  path in the interrupted project as an argument to an unrelated program after
  `neojac run other.jac --`.
- **Edits after a stop are protected.** The journal records the digest of each planned
  output before port writes it. Recovery checks the whole change first. A file that differs
  from both its original contents and the recorded outputs, or a source recreated alongside
  its moved copy, blocks recovery with E4013. Move the named file somewhere safe, rerun
  `neojac port --check` on the original path, then reapply your edits. Keep the journal in
  place until recovery succeeds. An older journal without output digests may require you
  to set aside generated files as well.

## The runtime

neojac's runtime (`rt/`, what a release carries) is no project's code, wherever it stands
([Projects](projects.md#the-projects-root)), and port reads it as the place it ports when it is
run on a path in it: `rt/archwire.jac` describes its modules, as a project's archwire does. A C or C++
source under a `cmodule.toml` of the runtime is read by that table, as a project's is read by
the table `jac.toml` holds, with the include path the runtime's wires give its module (`cpython
++> cpython.embed` gives `rt/cpython/embed` CPython's headers), for the platforms its table
builds it for. For C and C++, port puts system library declarations such as `fprintf` in
`rt/pal` and wires the translated module to them. The runtime's layer rules must allow that
dependency. A port that needs a new edge reports E2099 and leaves the files unchanged.
The Jac is held to the rules a project that names none keeps. A C module of the
runtime is a dependency's, one module whole, so a ported file and the C its module still holds
are wired as such a module is, whole, never by one of its C files: what the Jac uses of the C by
`cpython.embed ++> cpython.embed.monitoring { ... }`, through the module's interface, its
`headers`.

A native runtime file can keep calling a translated function with external C linkage. Port
writes `def:pub` for the entry point and keeps the C name. For example,
`neojac port rt/cpython/embed/monitoring.c` leaves `embed.c` calling
`pyembed_mon_version_word`. Building the [host](../interop/c-modules.md) from the changed
runtime needs its native inputs. If a definition has no matching C entry point, port the
caller in the same run. Otherwise E4002 names the caller and the missing name.

A C module
ported whole leaves no module of the runtime naming it: each wire from it and each import of it
names the Jac module that now gives the name, and the modules that call it are checked with the
port and say at each call what the C interface did, as a project's are
([In a project](#in-a-project)). A file of the runtime's JavaScript host that takes names from its
core, `rt/hosts/js/core.js`, ports with the core or after it: what it takes is Jac's only where the
core is Jac, so while the core is JavaScript and not in the run, the file is refused before it is
lowered, naming `core.js` (E4012): `neojac port --check rt/hosts/js/lib/sys.js` alone is. The
runtime is no project's and installs no package, so a file of it that imports one
(`rt/hosts/js/mobui.js` and `rt/hosts/js/lib/_sys_platform.hermes.js` import `react-native`) is
refused there before it is lowered, naming the package (E4016): it stays JavaScript, which a
space whose packages hold it runs as it is.

To port a checkout's runtime, set `NEOJAC_CARRIED` to the directory containing `rt/`. Port
writes the Jac beside the source, sets the source aside and updates the module's `cmodule.toml`
and `rt/archwire.jac` together. A check undoes those changes. The runtime is claimed and journalled as a project is, in `rt/.jac/port/`:
a run on any path of it that a kill stopped is undone by the next `neojac port` on a path of it,
and until then `check`, `build`, `run` and `test` refuse its files (E4013). The runtime a
release's store wrote out into the cache is never changed: a path in it is E4051, with
`--check` too.
The runtime's `node_helpers` space names the scripts neojac runs to read JavaScript, TypeScript,
imports and npm locks. Porting one of these scripts while using that runtime is E4053. To port
them, point `NEOJAC_CARRIED` at the parent of a different runtime. This restriction applies to
the helper scripts. Native modules such as `rt/node/embed` have their own C module tables.

## Outside a project

A project that permits modules without an archwire, such as a project of
fixtures, also supports standalone translation. Port leaves the original source in place. The nearest `jac.toml`
above the **output** supplies the lint and formatting rules, including when you
choose a different destination with `-o`. For example, with the clean rules, a
function in `app/use.cpp` can produce a declaration in `app/use.jac` and a body
in `app/impl/use.impl.jac`. Port checks the files together and refuses the
translation if a destination is occupied. Preview the paths with
`neojac port --check --json app/use.cpp`.

A source outside any project is read as `neojac build` reads it alone, for every target neojac
builds its language for, and its Jac is written beside it, under its name: `tools/gcd.py`
becomes `tools/gcd.jac`. Directories whose names start with a dot, and `node_modules`, `build`,
`target`, `dist` and `__pycache__`, are left out. A C source is read with the flags of the C
module it is in (the `cmodule.toml` above it). A standalone C or C++ port takes the values of
those flags where it reads the source. For example, a string defined as `"{dir}"` keeps that
directory's name in the generated Jac. Inside a project the migrated Jac module can instead
read its table at build time with `define()`.

When you port a Python package by itself, its initializer keeps the directory name in the
module path. For example, `neojac port --check shop` checks `shop/__init__.py` as `shop` and
`shop/prices.py` as `shop.prices`. The same names apply with a separate output directory.

When a standalone C++ file uses the standard library in a different standard from Clang's
default, its Jac import records the standard Clang selected. For example, both `-std=c++2a`
and `-std=c++20` produce `import from libcxx.cxx20 { ... }`. The output keeps that choice
when built separately. A file migrated into a C++ module keeps its standard in the table.

| `-o` | Writes |
|---|---|
| A name ending in `.jac` | That file, for one source |
| Anything else | A directory: a file's port in it, and a directory's sources under it as they are under the directory |

- **An output that is already there is refused** (E4003), so a port someone has edited is never
  written over. Remove it to port again.
- **The source is never changed**, and neither is a `cmodule.toml`, a `Cargo.toml`, an
  `archwire.jac` or a `jac.toml`.
- **Include the native callers of a C function.** Outside a project, port cannot add a
  wire from the translated module to a remaining C caller. If you port `stock.c` and
  `main.c` still calls its functions, E4002 names each call's target. Include `main.c`
  in the same command or port the directory. Independent sources can stay in C.
  Functions defined with `...` use the C ABI for
  [variadic arguments](../interop/c-libraries.md#functions-of-cs-variadic-arguments).

## Platforms

**One source file is one module**, whatever differs in it by platform: C, C++, Rust, Python and
JavaScript alike. Where the targets agree the Jac is written once. A statement that differs is
written under `comptime if` on `target()` in its body, and a declaration that differs (a
function whose head differs, a global, a record, an import), among the module's declarations
([comptime if](../language/compile-time.md#among-declarations-and-members)), each group of
targets that agree in a branch of its own, the largest in the `else` where every target takes
a branch; a function in a branch has its `impl` in a branch of the annex. Pieces keep the
source's order, a branch standing where its first piece stood. Port writes a module's
[target variant files](../language/modules.md) (`geom.windows.jac`) only where the source is
itself a file for one platform, named so. Python's tests of `sys.platform` and `os.name` port to
`comptime if` the same way. JavaScript and TypeScript host variants keep their host tags.
For example, `_sys_platform.hermes.js` becomes `_sys_platform.hermes.jac` and is checked
for Hermes, while `_sys_platform.js` supplies the base module.

For named imports in C, C++ and Rust, port compares each imported name and its local
alias across targets. If every target uses `item_take` but only Windows uses `item_worth`
from the same module, the import of `item_take` appears once outside the guard. Only the
import of `item_worth` goes inside the Windows branch.

For C, C++ and Rust, port chooses a name for the platform query that is free across all
target variants. For example, if a function is named `target` and its parameter becomes
`target_2`, the module imports `target as target_3` and its guards call `target_3()`.
Generated imports of `math` and `sys` can also use aliases so that source calls keep their
original meaning.

A Python `if` whose test joins a platform test to tests made as the program runs, where the
platform test comes first and guards them (`if not (WINDOWS and err.winerror == 6):`), is split:
`comptime if` on the platform, and in each arm what the platform leaves of the test, so that
`err.winerror`, which only Windows gives, is checked only for Windows:

```text
comptime if target().os == "windows" {
    if not err.winerror == 6 { return "raise"; }
} else {
    return "raise";
}
```

A platform test that guards nothing after it (`if err.errno == 2 and WINDOWS:`) stays part of
the test as the program runs: Python evaluates what stands before it on every platform.

A Python module that another imports only under a test of the platform (`if sys.platform ==
"win32": from . import _windows`) is in the plan's group of its importer, and ports with it: the
group is checked for each target, and the module only for the targets whose test picks it, as
Python imports it only there. Python's test of what such a module has, `if hasattr(_psplatform,
"getloadavg"):`, ports to `comptime if` on [`hasattr` of the
module](../language/compile-time.md#hasattr-of-a-module) where the module is one the run ports or
is Jac already; `if hasattr(m, "x") and rest:` is `comptime if hasattr(m, "x") { if rest { ... }
else { ... } } else { ... }`. A test of a module that stays Python is Python's, as the program
runs.

Such a module that no target loads, only a system neojac builds for no target of (`if
sys.platform.startswith("sunos"):`), has nothing to check its Jac against: it stays Python
(E4017). One whose Jac fails the check of the one system that loads it stays Python too, with
that check's errors shown (E4018). In both, the importer imports it as Python does where its test
picks it, and the rest of the run is written.

**Complete translations are checked across targets.** Port checks the Jac first as the
host builds it, then for one target of each group whose readings of a source differ from the
host's, under that target's operating system and architecture: the Windows branches are checked
with Windows' system headers. So a C record a system header declares with other fields on
another target (`struct stat`) is that target's record in that target's check, and meets no
other declaration of it ([one record across the program](../interop/c-libraries.md#one-record-across-the-program)). A module only another platform's C table holds (a Linux source, from macOS) is checked under
that platform, with its C module's interface read for it. A C or C++ source read for several
targets is one module, and the C module's `jac` names its file. If the generated Jac fails a target's check,
port reports the affected platforms and keeps the original source (E4015). The same rule
applies to Rust files in a crate.

**A source is read for the platforms its libraries are built for.** Where the include path of a
source's C module holds a library's headers (another C module, such as LLVM's of headers and
archives), and that library's archives hold another platform's objects (an archive of ELF x86-64
objects is `linux-x86_64`'s), the source is not read for the platform: no build of it there
could link. A library whose archives are not there yet, or that has none, is no such limit.

## What is refused

Port reports each issue at its source location. For example, module code following
Python's main guard can run in a different order in Jac. By default, port marks that
gap in a draft. To require the entire source to translate, use `--strict`.

```text
$ neojac port --strict tail.py
tail.py:3:1: error[E4005]: port writes no Jac yet that keeps the meaning of module code after `if __name__ == "__main__":`: a Jac module's `with entry` code runs before its `with entry:__main__`
 3 | print("after")
   | ^
    = help: Move the code above the `if`.
```

| Code | Issue |
|---|---|
| E4001 | A construct outside the language's mapping |
| E4002 | A native caller would lose its entry point outside a project or in the runtime |
| E4003 | An output that is already there |
| E4004 | A file that is no source port translates |
| E4005 | A construct whose Jac would mean something else |
| E4006 | In a project, a path its `[project] exclude` leaves out |
| E4007 | In a project, a C source its module compiles for no platform |
| E4008 | In a project, a port after which the project would not check |
| E4009 | In a project, a module a file of no space imports |
| E4010 | A file a unity build compiles only inside a source not ported with it |
| E4011 | In a project, a path into a C module its table says is another project's code (`vendored = true`) |
| E4012 | A module that ports after one the run does not port (one it imports, or a host variant's base), held back with it |
| E4013 | An interrupted project migration still needs recovery |
| E4015 | A C file only another platform compiles, whose Jac fails that platform's check: it stays C |
| E4016 | A Python source importing a module neojac cannot find, or a runtime file importing a package |
| E4017 | A Python module only a system neojac builds for no target of loads: it stays Python |
| E4018 | A Python module whose Jac fails the check of the one system that loads it: it stays Python |
| E4030 | A C file calling a header's `static inline` function, where no C module holds the header |
| E4043 | A unity build's source, held back because a file it includes is refused |
| E4044 | In a project, a path under a directory neojac never reads as source (`node_modules`, a name beginning with `.`, `replaced-by-neojac/`) |
| E4045 | In a project, a path into a C module or a crate `jac.toml` holds no table of: a dependency |
| E4046 | In a project, a C, C++ or Rust source no table of `jac.toml` builds: in no C module's `sources` and no crate |
| E4048 | A construct Jac has no form for |
| E4049 | A C file a header gives a name, where the header is no part of the file and no module (its path holds a dot but for its extension): it stays C |
| E4051 | A source of the runtime this neojac carries, as its store wrote it out into the cache: port changes nothing the store wrote out |
| E4052 | A source whose stem, kept as written, would make its Jac an annex or a variant: it is renamed first |
| E4053 | A runtime script the current neojac process uses |
| E4054 | A source that shares a module or annex with a refused source stays in place |
| E4055 | A file that port needs to change is a symbolic link or lies under one |
| E4056 | A Rust source stays in place because another file in its Cargo package could not port |
| E4057 | A module being checked or built still contains an unresolved translation marker |

- **C++ object lifetime and storage are separate.** For a class defined by a retained
  C++ header, port can translate standard placement `new` and explicit destruction.
  For example, `new (at) Box(n)` constructs a `Box` at the supplied address and
  `p->Box::~Box()` ends its lifetime. The caller still controls the storage.
  Port refuses these operations on a class translated to a Jac `obj`, a user-defined
  placement allocator and use of a class object whose lifetime never began.
  See [Porting C++](../interop/port-cxx.md#what-is-refused) for the array cases.
- **A source its own compiler rejects** is reported by that compiler, under its own code
  (`error[cpython SyntaxError]`, `error[tsc TS2322]`, Clang's and rustc's own messages).
- If a purportedly complete translation fails to parse or check, port reports the error
  and leaves that source in place. Report a translation defect with the original source
  and diagnostic. For E4016, install or port the missing module first.

## Reading a mapping

`neojac port --mapping <language>` prints a language's mapping page: `c`, `c++`, `rust`, `python`
or `javascript`. The pages under [Using other languages](../interop/index.md) are those, printed
from the tables the translations read.
