---
description: How an archwire.jac declares the imports between a project's modules as wires in graph import blocks (an include wire for a name only the module's tests use), restricts them with edge rules that say only what the wires do, and limits the packages a module may import.
keywords: graph import, wire, import wiring, edge rule, graph, stale rule, archwire, archwire.jac, include wire
grammar: archwire, graph_import, wire_module_path, import_rule, import_wire, module_pattern, wire_payload, wire_target, wired_name
---
# Import wiring

A module of a project writes no import of another module of the project. `archwire.jac` holds
each such import as a **wire**, in a `graph import` block, and the names a wire gives a module are
in scope there as if the module had imported them. Imports of anything else (`import os;`, a Python
or npm package) stay in the module. **Edge rules** say which [layers](modules-layers.md) may feed
which boxes.

`archwire.jac` holds `graph` blocks and nothing else: no statement and no comment, inside a block
or out (E2089), and a `graph import` block anywhere else is E2088. A docstring opens only a layer
or an edge rule ([What a box says it is for](modules-layers.md#what-a-box-says-it-is-for)): one
outside the blocks is E2089, and one before a wire E0001. A
module of no project, and one of a [project of fixtures](../toolchain/projects.md#a-project-of-fixtures)
that no `archwire.jac` governs, writes ordinary `import` statements ([Modules](modules.md)).

## Wires

A wire is `provider ++> consumer`, read "the provider feeds the consumer".

| Wire | Equivalent import, in the consumer |
|---|---|
| `core.clock ++> main { now }` | `import from core.clock { now }` |
| `core.clock ++> main { now as current }` | `import from core.clock { now as current }` |
| `core.clock as clk ++> main;` | `import core.clock as clk;` |
| `core.clock ++> main;` | `import core.clock;` |
| `include core.shared ++> main;` | `include core.shared;` |
| `include core.shared ++> main { pad, trim as strip }` | `include from core.shared { pad, trim as strip }` |
| `lazy core.clock ++> main;` | `lazy import core.clock;` |
| `lazy include core.shared ++> main { pad }` | `lazy include from core.shared { pad }` |

A `lazy` wire in a cpython space defers the module or the listed names until first use.
A second wire from the same module can still load a different name eagerly.

A CPython import inside a function, a class or module code can look up a
member that might be absent. Write `shop ++> shop.use { token? as value }`
for a matching `import from shop { token as value }` in that body. The
`?` belongs to the wire. CPython performs the lookup when execution
reaches the import. If the member is missing, Python raises its usual
exception and selects a handler at runtime.

The wire still requires the provider, the matching import and its exact
binding. It grants no other names. It counts toward layer, edge and cycle
checks. A fallible member cannot supply a static binding or appear on a
lazy wire, a reexport or a type import. A regular named wire requires the
member as before.

- **Unsure of a wire? Write the import** as in a loose file: E1144 rejects it and prints the exact
  wire. Add the wire, delete the import.
- A payload `{ ... }` binds each local name once (E0090), and is never empty (E0044). One export
  may be bound under several names: `view ++> main { render, render as draw }`. A wire without a
  payload binds the module and ends with `;`.
- **`|` names several consumers** that take the same payload, and each uses every name in it
  (E1146): `core.clock ++> main | app.view { now }`. Where they take different names, a bracketed
  list gives each consumer its own: `core.clock ++> [main { now }, app.view { Tick }]`. A wire
  names one provider (E0087).
- `as` on the provider aliases the module, on a wire without a payload (E0089); a name is
  aliased inside the payload.
- **Every name a wire binds is used where it lands** (E1146). A wire that binds a module with no
  alias need not be. In a JavaScript space `registry ++> main;` runs the provider's `with entry`
  code before the consumer starts, and is the wire for `import from registry {}`; in native and
  Wasm programs, call `registry.start();` to start a module for its side effects
  ([module startup](modules.md#module-code-with-entry)).
- **Every name a module uses from another needs a wire**, also a type written only in an
  annotation (`xs: list[Spot]`), and an edge type written only in an edge operator
  (`a +>:Link:+> b`, `[a ->:Link:->]`).
- **A name only the module's tests use is an `include` wire.** The annex (`main.test.jac`) sees
  what is wired into its module, but a build leaves the annex out, so a plain wire of a name only
  the tests spell is E1146 when the program is built. `include store ++> main { reset }` gives
  `main` the name as its own, which it need not use (no E1146), and which modules that import
  `main` take from it, as [`include from`](modules.md#include-and-a-re-export) does.
- The provider may be a `.py` file of a [cpython space](../apps/hosts.md): `helper ++> api { shout }`
  binds what `from helper import shout` binds, and `helper ++> api;` the module. It may be a
  JavaScript or TypeScript file of the project, for a module that can import JavaScript, one of a
  browser or node space or of a native program
  ([A project's own JavaScript](../interop/npm.md#a-projects-own-javascript)): an export
  (`kit.loud ++> page { shout }`), the default export (`kit.loud ++> page { default as pick }`),
  or the namespace (`kit.loud as loud ++> page;`). A Jac module in a JavaScript space can
  re-export a JavaScript file's names: `include kit.loud ++> page { shout as say }` exports `say`
  from `page`, and readers of `page.say` see `shout`'s new value when `kit.loud` changes it.

Less common forms: `comptime` and `type` before the provider are `comptime import` and
`import type`. A dotted wire whose head is a Python package, `fastlib.api ++> checks.run;` where
`fastlib/__init__.py` is Python and `fastlib/api.jac` Jac, is Python's `import fastlib.api`: it
binds `fastlib`, the package as Python imports it, with the Jac module `fastlib.api` as its member.
E5090 covers a payload of `*`, an `include` of a Python module, a whole-module `include` of
JavaScript, a JavaScript `include` on a native host, and a wire whose consumer is a function or
method.

## Example

A project laid out as:

```text
jac.toml
archwire.jac
main.jac
app/view.jac
app/impl/view.impl.jac
core/clock.jac
core/impl/clock.impl.jac
core/shared.jac
core/impl/shared.impl.jac
```

`archwire.jac`:

<!-- example: not checked: a graph import block is valid only in a file named archwire.jac, beside the modules it wires -->
```jac
graph layers {
    main | app.view | core.clock | core.shared;
}

graph spaces {
    space cli: native { entry main; }

    app cli { run cli; }
}

graph import {
    core.clock ++> app.view { Tick, now as current }
    core.clock as clk ++> main;
    include core.shared ++> main;
    app.view ++> main { render }
}
```

Each of the four modules is a box of its own, placed by name: a project of four boxes has no
layer ([Layers](modules-layers.md)), and a wire between modules placed by name needs no edge rule.
Each opens with its docstring. A provider may feed one consumer by more than one wire, such as
an `include` wire for its tests beside a plain one.

`core/clock.jac`:

<!-- example: not checked: a module of the project above; its bodies are in core/impl/clock.impl.jac -->
```jac
"""The program's clock: a tick, and the time now and later."""

obj Tick {
    has n: int = 0;
}

def now -> int;

def later -> int;
```

`core/impl/clock.impl.jac`. Each body is in the module's impl annex (`neojac docs impl`), and the
other two modules' annexes are written the same way:

<!-- example: not checked: an impl annex of core/clock.jac above -->
```jac
impl now -> int {
    return 1;
}

impl later -> int {
    return 2;
}
```

`core/shared.jac`, whose `helper` returns `"shared"`:

<!-- example: not checked: a module of the project above; its body is in core/impl/shared.impl.jac -->
```jac
"""What every part of the program shares: the helper that names it."""

def helper -> str;
```

`app/view.jac`, which writes no import of `core.clock`; its annex's `render` returns
`str(current() + Tick(n=n).n)`:

<!-- example: not checked: a module of the project above; its body is in app/impl/view.impl.jac -->
```jac
"""The view: a tick drawn as text."""

def render(n: int) -> str;
```

`main.jac`. It imports `os` itself, since `os` is not a module of the project:

<!-- example: not checked: clk, helper and render are wired in by archwire.jac -->
```jac
"""Where the program starts: it prints the time, the shared helper and the view."""

import os;

with entry:__main__ {
    print(clk.now(), clk.later(), helper(), render(4), os.sep);
}
```

The `graph spaces` block declares the app `cli`, whose space starts at `main`, and the project is
built by it:

```sh
neojac build cli -o main && ./main
```

```text
1 2 shared 5 /
```

## What an archwire.jac governs

An `archwire.jac` governs the modules in its directory and in every directory below, down to the
next directory that has its own `archwire.jac` or `jac.toml`. Modules are named by their path from
the `archwire.jac`'s directory: `core/clock.jac` is `core.clock`, and `main.jac` beside it is
`main`.

For the modules it governs:

- **An import of another governed module is a wire, never written at the module's top.** Writing
  it there is E1144, and the message gives the wire to add.
- **An import in a code body is admitted by its wire.** With `units ++> shapes { label }`, a
  function of `shapes` may write `import from units { label }`: the wire names what may be
  taken, and the import binds it in that body, starting `units` where it runs
  ([Modules](modules.md#an-import-in-a-code-body)). One the wires do not admit is E2094, whose
  message gives the wire to add.
- **Imports of anything else stay in the module:** the standard library, Python and npm packages,
  C libraries, and modules outside the governed tree.
- **A name listed in the consuming module's `__all__` counts as used** (E1146): `__all__` is the
  module's public surface. A wire for another target is held to E1146 too, in that target's file,
  whichever system the check runs on.
- The file is checked when the first module it governs loads. If it has syntax errors, the wires
  that parsed still apply and E2093 says the wiring may be incomplete.

### What a command judges

Every command that loads a program (`neojac check`, `build`, `run` and `test`, and the editor)
judges the whole `archwire.jac` of its project, as
[`neojac arch`](../toolchain/arch.md#the-whole-project-is-checked) does, whatever the program at
hand loads: every module under it is placed (E2201), every import between the project's files, in
any language, is held to its wire both ways, and every edge rule, layer and docstring is judged.
So a mistake in a module is reported by every command, whichever program it was run for. A module
no program loads is read, not compiled. The judgment is recorded, and made again only when the
wiring changes. A project has an `archwire.jac`, or says in `jac.toml` that it has none
([Projects](../toolchain/projects.md#archwirejac), E2231).

## Edge rules

An edge rule `edge Name: sources --> targets;` permits wires from its sources to its targets.
Rules inject nothing; they are checked against the wires.

- **Which wires need a rule, and at which level**, is on the layers page
  ([Rules where an end is a layer](modules-layers.md#rules-where-an-end-is-a-layer)): a wire
  between two modules side by side needs none (a rule there is E2375); one into or out of a
  layer needs one at each level it crosses (E2099). A rule's ends are layers and individual
  modules, also those a wildcard placed (E2210). A rule may open with a docstring
  ([What a box says it is for](modules-layers.md#what-a-box-says-it-is-for)).
- **A rule with a payload admits only the names it lists** (E2091). Its payload lists names without
  aliases (E0096).
- Each rule has its own name (E2092).

### A rule says only what the wires do

Every rule, every end of a rule and every name in its payload is reached by some wire or import
(E2205, E2206, E2207), and one rule admits each flow (E2208). Write a rule with its first wire, and
take it out with its last. Every command judges these over every module the `archwire.jac`
governs; an `archwire.jac` with other errors is not judged at all, since what its rules admit is
not known yet.

An edge rule can name a module by the same quoted path as its wire. For example,
`edge Types: "lib/types.gen" --> screen;` admits imports from the module placed as
`"lib/types.gen"` in `graph layers`. A separate rule using `lib.types.gen` names
`gen` inside the `lib/types` directory. A quoted path with a non-identifier part
that resolves to a local module takes precedence over an external package of the same name.

### Rules over imports written in modules

An import of something that is not a module of the project stays in the module that needs it. A
rule may still limit it: its source names the package as the import spells it.

<!-- example: not checked: a graph import block is valid only in a file named archwire.jac, beside the modules it wires -->
```jac
graph import {
    edge Files: os --> kept;
    edge Drawn: "react" --> screen;
}
```

- `os` is `import os;` and `import from os { ... }`. A quoted source is a quoted import, as an npm
  package's is: `"react"` is `import from "react" { ... }`, and `"@radix-ui/*"` every package whose
  name begins so.
- The rule's targets are layers, or modules placed by name, as every rule's are, and its source
  is the package. One rule admits the import, whatever the depth of the layer it names.
- Once a rule names the package, a module of a layer no rule admits may not import it (E2090), and
  a payload admits only the names it lists (E2091).
- A source that names no module of the project is not checked to exist. A rule over a package
  nothing imports is E2205.

### A rule for every import from outside

A project may ask that **nothing** from outside it is imported without a rule. `jac.toml` says so:

```toml
[check]
imports = "ruled"
```

Every import of a standard-library module, a package, or a C or Rust library then needs an edge
rule that admits it into the module that writes it (E2211), and the message gives the rule. The
default is `"open"`: an import from outside needs a rule only once some rule names its package.

## Other wires

### Declared wires: `-->`

`provider --> consumer { names }` injects nothing: it declares an import that the consumer's own
source writes. That is the wire of a file in another language, which cannot take its imports from
`archwire.jac` and so keeps them:

<!-- example: not checked: a graph import block is valid only in a file named archwire.jac, beside the modules it wires -->
```jac
graph import {
    words --> helper { loud }
    marks --> helper;
    helper ++> api { shout }
}
```

`helper.py` holds `from words import loud` and `import marks`; `api.jac` holds no import, since its
`++>` wire is one.

- The wire mirrors the source's import: the names the statement lists, or no names where the
  source takes the module whole.
- The file's own language reads it, and holds wire and source to each other. An import the source
  writes and no wire declares is E1575; a `-->` wire that no file of the consumer writes is E1147;
  a name the provider lacks is E1145. How the headers of one library of headers (a C module whose
  table lists no sources) include each other is that library's inside: no wire is asked for it,
  and `neojac fmt --fix` writes none. What a module of the project takes from the library's
  headers is a wire as any other.
- A `++>` wire into such a file, and a `-->` wire into a Jac module, are E1142. A Jac module
  writes no import of a project module, so a wire into it is the import, `++>`.
- Edge rules and layers apply to a `-->` wire as to any other.
- `neojac fmt --fix archwire.jac` mends the declared wires to the sources: it writes the wire an
  import lacks and removes the wire, or the name, that no source writes
  ([fmt](../toolchain/fmt.md#--fix)).
- Every command judges every such file under the archwire, whether a Jac module is wired it or
  not ([What a command judges](#what-a-command-judges)).
- Only imports between the project's own files are wires. An import of a package, or of the
  language's own library, stays in the file and is no wire.

For a retained Python file that uses `from shop import token as value`,
the corresponding fallible wire is `shop --> shop.use { token? }`. The
alias stays in Python. When adding a missing wire, `fmt --fix` uses this
form if every lookup of that name is in the body of a `try` with handlers.
A function declared inside that body starts its own exception context.

When `from shop import mathx` can also load a child module, both `shop`
and `shop.mathx` are dependencies. The package can supply the value
directly or through `__getattr__` before Python tries the child. For
example a caller in `shop/use.py` needs `shop --> shop.use { mathx }`
and `shop.mathx --> shop.use;`. The initializer itself needs only the
child wire when it imports a sibling from its own package.

Each language is read by its own engine, the one that runs or compiles the file:

| Files | Read by | An import is | The wire's names |
|---|---|---|---|
| `.py` | CPython | `import m`, `from m import a`, `from . import m`, resolved from the file's package and from the project | the names `from` lists. `import m` takes the module whole: a wire with no names, `m --> file;` |
| `.js`, `.mjs`, `.cjs`, `.jsx`, `.ts`, `.mts`, `.cts`, `.tsx` | TypeScript | `import`, `export ... from`, `require("./m")`, `import("./m")`, resolved as the file's `tsconfig.json` says (its `paths`, its `baseUrl`) | the names the statement lists, `default` for a default import. `import * as m`, `import "./m"`, `require` and `import()` take the module whole: a wire with no names, `m --> file;` |

C and C++ files of a C module are read by Clang, and Rust files of a crate by rustc, each with
its own rules: [A C module's files](../interop/c-modules.md#a-c-modules-files),
[A crate's files](../interop/rust-modules.md#a-crates-files). A C source and the header of its
name are one module, and so are the Jac module a source is ported to and that header. A Rust wire names each item by its
name in its file, a variant by its enum's, and none where the file takes a module whole
(`use crate::util::*;`).

A module a build makes from native code, which `jac.toml` declares as an
[extension](../reference/jac-toml.md#extensionspath) (`[extensions."spamlib/_tally"]`), is a
module too, though no file is: a Python file that imports it is wired from it,
`spamlib._tally --> spamlib.core;`, and any name is taken of it.

A file's module name is its path from the archwire, without its extension, so two files of one
name and two languages in one directory (`util.py`, `util.ts`) are refused (E2224). Where a part
of the name is no word, quote the path, with `/` between its parts:

<!-- example: not checked: a graph import block is valid only in a file named archwire.jac, beside the modules it wires -->
```jac
graph import {
    lib.tools --> "lib/paint-brush" { default, brush }
    "lib/paint-brush" --> "routes/_layout" | main;
}
```

`lib/paint-brush.ts` holds `import pick, { brush } from "./tools"`. A payload of a `-->` wire may
name any word the other language exports, a keyword of Jac's such as `default` among them.

A stem that holds a dot is quoted too, as is every file under a directory whose name is no word:
`"web/twice.gen"` is `web/twice.gen.ts`, where `web.twice.gen` would name `gen.ts` in a
directory `twice`. A quoted name that a dotted one could say is E2310: `"lib/tools"` is
`lib.tools`.

A name the provider lacks is E1145 where the file states all it gives. CommonJS modules and
files that export another module's names with `*` can provide additional names at run time.
So can Python files that use `from m import *`, define module `__getattr__` or access the global
namespace through a Python builtin. For example, `globals().update(State.__members__)` publishes
enum members. Python resolves those imports when the module runs. A local variable called
`globals` does not by itself open the module's namespace.

### A scoped block

`graph import <package> { ... }` holds wires between modules of one package, written relative to
it. Inside `graph import core`, `clock ++> host { now }` is `core.clock ++> core.host { now }`. The
scope must name a package under the `archwire.jac` (E2097).

### Wires for one target

A module with target variants (`host.jac`, `host.windows.jac`; see [Modules](modules.md)) may need
different imports on different targets. A wire's consumer then ends in the target the wire is for,
named as a variant file names it: an operating system, an architecture, or one of each.

<!-- example: not checked: a graph import block is valid only in a file named archwire.jac, beside the modules it wires -->
```jac
graph import core {
    libc ++> host.darwin | host.linux | host.wasi { c_stat }
    win ++> host.windows { wide }
    clock ++> host { now }
}
```

- A wire for a target lands in the module only when the program is built for that target, in
  whichever file is the module there: `host.jac` on Linux, `host.windows.jac` on Windows. Its names
  must be used there (E1146), and every check says so: a check on Linux reads `host.windows.jac`
  and its annexes for the names a Windows wire brings it.
- A name every target's file needs is a plain wire, as `clock ++> host { now }` is.
- A target the module has no file for is E1142: `win ++> host.windows { wide }` needs a
  `host.windows.jac`, and a wire for the targets the plain `host.jac` serves names each of them.
- No variant file writes an import of a project module. One that does is E1144, and the fix it
  gives is the wire with the targets its file is for.

## What is rejected

| Code | Condition |
|---|---|
| E2088 | `graph import` in a file not named `archwire.jac` |
| E2089 | Anything but `graph` blocks in `archwire.jac`, a comment included |
| E2093 | `archwire.jac` has syntax errors (reported once) |
| E1144 | A governed module writes an import of another governed module |
| E2094 | An import in a code body that no wire admits |
| E1146 | A wired name is never used in the consumer, on any target |
| E1147 | A `-->` wire whose import no file of the consumer writes |
| E1575 | An import a file in another language writes of a file of the project, that no `-->` wire declares |
| E1141 | The provider is not a module under this `archwire.jac` |
| E1142 | The consumer is not a Jac module under it, or is named twice in one wire |
| E1143 | A wire from a module to itself |
| E1145 | The provider has no such name |
| E2097 | A scope or a consumer that names no module |
| E2099 | A wire into or out of a layer that no rule admits, at any level it crosses |
| E2210 | A rule's end that is neither a layer nor an individual module |
| E2375 | A rule between modules alone |
| E2373 | A rule's docstring whose summary is longer than 120 characters |
| E2091 | A name crosses that the admitting rule's payload does not list |
| E2090 | An import from outside the project that no rule admits, when a rule names its package |
| E2211 | An import from outside the project that no rule admits, under `[check] imports = "ruled"` |
| E2092 | A rule named twice |
| E2205, E2206, E2207 | A rule nothing uses; a pattern of one nothing matches; a payload name nothing carries |
| E2208 | A flow two rules admit |
| E0086 | A wire not written `provider ++> consumer` or `provider --> consumer` |
| E0087, E0089, E0090, E0044, E0095, E0096 | Malformed wires and payloads |

A `graph import` block written in an ordinary module:

```jac
# expect: E2088
graph import {
    util ++> main { now }
}

with entry {
    print(1);
}
```

A module that writes an import its `archwire.jac` should hold gets the fix in the message:

```text
main.jac:2:1: error[E1144]: the import of 'core.clock' is written in 'main', which takes its imports of the modules under its archwire.jac from wires: add `core.clock ++> main { Tick }` to the `graph import` block and delete this import
```

Grammar: `neojac docs graph_import`, `neojac docs import_wire`, `neojac docs import_rule`.
