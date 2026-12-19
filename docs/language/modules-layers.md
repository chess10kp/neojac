---
description: How an archwire.jac places a project's modules in its graph layers block: a small project names each module at the top, a larger one groups them in named layers, and every module is placed exactly once; the docstring each layer and module has; the shape a project's size asks of its layers (two to ten boxes in a layer, ten at most on a level, no deeper than its boxes need); an edge rule where a wire goes into or out of a layer, at each level it crosses; and no boxes of a level that take from each other.
keywords: graph layers, layer, layers, layering, layer cycle, nested layers
grammar: graph_layers, layer_decl
---
# Layers

A project's architecture is a picture of **boxes**, and a box is a module or a **layer**, a named
group of boxes. The `graph layers` block of `archwire.jac` places every module it governs exactly
once: by its name, as a box of its own, or in a layer. A wire that goes into or out of a layer
needs an [edge rule](modules-wiring.md#edge-rules) that admits it.
[`neojac arch`](../toolchain/arch.md) draws the boxes, and the wires between them are the arrows.

## A project with no layers

A project of up to ten modules may name each at the top of `graph layers`, with no layer: layers
are never required until the eleventh. `neojac create` writes `graph layers { main; }`; add each
new module to that line when you write its file, since a name with no module is E2098:

<!-- example: not checked: a graph layers block is valid only in a file named archwire.jac, beside the modules it groups -->
```jac
graph layers {
    main | store | report;
}
```

- **A module is named by its path** from the archwire's directory, with dots, as a wire names
  it: `lib/money.jac` is `lib.money`. A file in another language is named so too, without its
  extension: `helper.py` is `helper`, `web/kit.ts` is `web.kit`. A stem that holds a dot is
  quoted: `"web/twice.gen"`
  ([A module whose name is no identifier](modules.md#a-module-whose-name-is-no-identifier)).
- **`|` and `;` both separate names**: `main | store;` and `main; store;` place the same boxes.
  `neojac fmt` writes names that follow each other as one `|` line.
- **Patterns stand only in a layer**: `lib.*` at the top is E2374, so a project with no layers
  names each module.
- **A wire between two modules side by side needs no edge rule**, and a rule there is E2375.
- **The top holds ten boxes at most** (E2380). A project of more modules groups some in layers.
- An `archwire.jac` with no `graph layers` block has each module as a box at the top, under the
  same limit. Once the block is there, it places every module (E2201).

## A project with layers

From five boxes, a project may group its modules in layers, and from eleven it must. A layer is
`layer <name> { ... }`, holds two to ten boxes, and opens with a docstring that says what it
holds. A wire into or out of a layer needs an `edge` rule:

<!-- example: not checked: a graph layers block is valid only in a file named archwire.jac, beside the modules it groups -->
```jac
graph layers {
    """What the shop keeps: its items and the stock."""
    layer store { data.items | data.stock; }

    """What the shop shows: its pages."""
    layer screen { app.view | app.menu; }

    main;
}

graph import {
    edge Kept: store --> screen | main;
    edge Shown: screen --> main;

    data.items ++> data.stock | app.view { Item }
    data.stock ++> main { count }
    app.view ++> main { render }
    app.menu ++> main { menu }
}
```

- `data.items ++> data.stock` stays inside `store`, and needs no rule.
- `data.items ++> app.view` goes from the layer `store` into the layer `screen`: `Kept` admits
  it.
- **A module is a box like a layer.** `data.stock ++> main` goes from `store` into
  `main`, so it needs a rule too: `Kept` names `main`. With `main` left out of `Kept`, the wire
  is E2099, and the message gives the rule to add: `edge Store: store --> main;`. A wire from a
  module into a layer beside it needs one the same way, also when a wildcard placed the module.
- One rule names all of a box's targets: `edge Kept: store --> screen | main;`. Write it with
  its first wire, and add each target with the first wire that needs it: a rule no wire uses is
  E2205, and a target no wire reaches is E2206.

## The shape of a project

A level is the top of `graph layers`, or what one layer holds. Each level is one picture in
[`neojac arch`](../toolchain/arch.md), and the rules below keep each picture one a reader takes
in: enough boxes to be worth a level, few enough to read, and no level the project is too small
to need.

- **A layer groups at least two boxes.** A single module or a single child layer is E2378.
  This includes `layer screen { app.*; }` if only one module matches.
- **A layer cannot be the project's only box** (E2379). Move its contents to the top.
- **A level holds at most ten boxes** (E2380). Count each direct child layer once and each
  direct module once. A wildcard matching eleven modules exceeds the limit on its own.
  Boxes drawn for dependencies outside the layer do not count toward its size.
- **The number of modules determines how deeply layers can nest** (E2381). Count every
  module once across the entire project, including wildcard matches. The top is level 1, and
  the contents of a top-level layer are at level 2. The table gives the most levels a project
  may have, not the number it must have:

  | Boxes | Levels at most | What may stand where |
  |---|---|---|
  | 1 to 4 | 1 | Modules at the top only |
  | 5 to 16 | 2 | Modules and layers at the top |
  | 17 to 64 | 3 | Layers inside those ([Nested layers](#nested-layers)) |
  | 65 to 256 | 4 | Layers inside those |

  Each level more is four times the boxes.

A [project of fixtures](../toolchain/projects.md#a-project-of-fixtures) is held to none of this
page's shape rules: its layers and modules need no docstring, its summaries no limit, and its modules
may take from each other.

## Rules where an end is a layer

**An edge rule is stated where a wire goes into or out of a layer.** The wires say which modules
take from which; a rule says which layers may feed which boxes, and which boxes may feed a layer.
A module is a box as a layer is: a wire between it and a layer needs a rule
([A project with layers](#a-project-with-layers)).

- **A rule names layers or individual modules** (E2210). A wildcard in a layer gives each
  module the same standing as an explicit placement. An edge can name `core.clock` even if
  `core.*` placed it. The wildcard itself cannot be a local edge endpoint.
  A [rule over an import from outside the project](modules-wiring.md#rules-over-imports-written-in-modules)
  names the package as its source.
- **A rule between modules alone is E2375.** Between two modules the wire already says what may
  flow, so a rule could only repeat it.
- **A layer in a rule is that layer as one box.** `platform --> screen` says that something in
  `platform` may feed something in `screen`. It does not say what: the rules between the boxes
  inside them do.
- **A scoped block states no rule.** In `graph import core { ... }` every name is a module of
  `core`. A rule there raises E2375 for two module endpoints or E2210 for an invalid endpoint.
- **A wire that crosses nested layers needs a rule at each level** (E2099):
  [A rule at every level](#a-rule-at-every-level).

## What a box says it is for

A layer and a module each open with a docstring that says what it is for, and an edge rule may.
From the archwire in [Nested layers](#nested-layers):

<!-- example: not checked: a fragment of the archwire in Nested layers -->
```jac
graph layers {
    """What the program stands on: the clock, and the machine it runs on.

    Nothing here prints or draws. A module goes in `machine` when what it does
    differs from one system to another."""
    layer platform { ... }
}

graph import {
    """The program and its view read the platform, and the platform reads neither."""
    edge Core: platform --> screen | main;
}
```

- **Every layer has one** (E2376), **and every Jac module** (E2377). A module in another language
  is a box that says what language it is in, and has none to write. An edge rule's is its
  author's to give.
- **Its first paragraph is its summary**: the lines up to the first blank line, joined into one.
  Each source line fits in 88 columns, including indentation and quotes (W3058).
  The summary is 120 characters at most (E2373). It is what the box shows in
  [`neojac arch`](../toolchain/arch.md) and [`neojac code`](../toolchain/code.md).
- **What follows a blank line is Markdown**, and has no limit. `neojac code` shows it where the
  summary leaves off ([The picture and the code](../toolchain/code.md#the-picture-and-the-code)).
- **A module's docstring opens its declaration file**: the string `main.jac` opens with, before
  anything else, which is also the module's `__doc__` ([Docstrings](modules-docstrings.md)). Its
  annexes and its declarations carry none (W3051). A module is described in its own file, never
  in `graph layers`.
- Nothing else in an `archwire.jac` has one. A string before a module's name in `graph layers` or
  in a layer is E0001, `expected a layer after a docstring`. A string before a wire is E0001 too,
  before a space or an app E0115, and one that opens the file E2089.

## A box is a module or a layer

What `graph layers` holds, and what a layer holds, is boxes, in the order written:

- **A module written by its name is a box of its own**: `main;` at the top of the block,
  `core.clock;` inside a layer ([A project with no layers](#a-project-with-no-layers)). A quoted
  path the dotted name could say is E2310.
- **A layer** is `layer <name> { ... }`. It holds modules by name, patterns of many modules and
  other layers, in any mix, and nests as deep as the project's size allows
  ([The shape of a project](#the-shape-of-a-project)).
- **A wildcard places each matching module in the layer.** `app.*` covers the package and its
  descendants. `*` covers everything the archwire governs. If the package contains only
  `app.view` and `app.menu`, then `layer screen { app.*; }` means exactly
  `layer screen { app.view | app.menu; }`. Each module gets its own box. A wildcard at the
  top of the block is E2374. If the package path needs quotes, put `.*` after the closing quote.
  For example, `"typing-examples".*` selects modules under `typing-examples/`.
- Each name and each pattern matches at least one module (E2098).
- A layer holds something: one with no module and no layer is E2203. One that holds a single
  box is E2378.

## Every module is placed exactly once

Each module an `archwire.jac` governs is placed exactly once: by its name, or by a pattern of one
layer.

- **A module placed nowhere is E2201.** It is reported by every command for every module under
  the `archwire.jac`, whether the program at hand loads it or not, and for a file in Python,
  JavaScript, TypeScript, Rust, C or C++ as for a Jac module
  ([What a command judges](modules-wiring.md#what-a-command-judges)). An `archwire.jac` with no
  `graph layers` block places every module itself, each as a box, and reports none.
- **A module placed twice is E2202.** For example, `core.*` and `core.clock` both place
  `core.clock`, even inside the same layer. When splitting a package, replace the broad wildcard
  with disjoint subpackages or list the individual modules.

## The boxes of a level do not take from each other

**A cycle among the boxes of a level is E2204.** If any module of one box takes from another box,
no module of the second takes from the first, directly or through other boxes. That holds for the
boxes at the top of `graph layers` and for the boxes inside each layer. Two modules matched by
the same wildcard are separate boxes, so a cycle between them is E2204 too.

For this check, the files of one C++ module count as a single box. The module's build
table determines which sources, headers and ported Jac files belong to it. For example,
`duo.change` can take `send` from `duo.transport` while `duo.transport` takes
`Store` from `duo.change` when both belong to `[c.duo]`. Keep both wires. A cycle
that crosses into another module still reports E2204, even if it returns through
a different file of `duo`.

For sibling modules in one `cpython` space, E2204 checks **module initialization**.
For example, `orders` can import `catalog` in a function while `catalog` imports
`Order` from `orders` at module level. Keep both wires. The architecture shows
both dependencies and checks the names and visibility of each import.

- A module-level import counts, including one in a class body, a conditional
  or a `try`. Repeating the import inside a function keeps the module-level
  dependency.
- A function-local import runs when that call reaches it. A call made during
  startup can still encounter a partially initialized module. CPython can
  supply an attribute already bound there and raises its normal exception if
  a requested name is still missing.
- In Python source a direct `if TYPE_CHECKING:` in the opening imports can
  guard a type-only import. The reader follows aliases of the flag imported
  from the standard `typing` module. Local shadowing, rebinding or a detected
  change to the flag in the project's dependencies prevents that proof.
  This assumes the standard module and normal Python import machinery.

A cycle crossing a layer or a space, or involving an unhosted module, still
counts every dependency. This applies to function-local and type-only imports
as well.

The message gives the cycle as the wires that make it:

```text
archwire.jac:13:14: error[E2204]: the boxes of a level take from each other in a cycle: low --> main (core.clock --> main); main --> low (main --> core.util)
```

A cycle can pass through both modules and layers.

```text
archwire.jac:22:22: error[E2204]: the boxes of a level take from each other in a cycle: low --> tools.first (core.clock --> tools.first); tools.first --> tools.second (tools.first --> tools.second); tools.second --> low (tools.second --> core.base)
```

Each cycle is reported once, at the wire that closes it.

## A layer's name

- **A layer's name is its own across the project** (E0077), whatever its depth: `machine` in
  [Nested layers](#nested-layers) is named `machine` in a rule, not `platform.machine`.
- **It may be the name of a package or module it holds**: `layer core { core.*; }`. In a rule, a
  word that is a layer's name is the layer.
- **It is not a keyword** (E0013), the archwire's own among them: the layer that holds `app.*` is
  `apps`, or `` `app ``. `layers` and `layer` are keywords only in an `archwire.jac`, and a module
  is listed by its name whatever the word, so one named `layer` is still written `layer;`.

## Nested layers

A project of 17 boxes or more may put layers inside layers:

<!-- example: not checked: a graph layers block is valid only in a file named archwire.jac, beside the modules it groups -->
```jac
graph layers {
    """What the program stands on: the clock, and the machine it runs on.

    Nothing here prints or draws. A module goes in `machine` when what it does
    differs from one system to another."""
    layer platform {
        core.clock;

        """What differs from one system to another."""
        layer machine { core.host | core.posix | core.shared | core.win | core.wasm; }
    }

    """What the shop keeps: its items and their prices, the stock, the carts and the orders."""
    layer store { data.items | data.prices | data.stock | data.carts | data.orders; }

    """What the shop shows: its pages, and what they are drawn with."""
    layer screen { app.view | app.menu | app.cart | app.search | app.theme; }

    main;
}

graph import {
    """The program and its view read the platform, and the platform reads neither."""
    edge Core: platform --> screen | main;
    edge Time: core.clock --> machine;
    edge Machine: machine --> main;

    core.clock ++> app.view | main { now }
    core.clock ++> core.host { now }
    core.host ++> main { host_name }
}
```

Here `main` is a box of its own at the top, beside the layers `platform`, `store` and `screen`.
Inside `platform`, `core.clock` is a box of its own beside the layer `machine`, whose five modules
are each a box of their own too. The project has 17 boxes, which is what lets `machine` stand
inside another layer; with `core.wasm` gone it would have 16, and `machine` would be E2381.

`main.jac` of this project:

<!-- example: not checked: a module of the project above, wired now and host_name by its archwire.jac -->
```jac
"""Where the program starts: it prints the time and the name of the machine."""

with entry {
    print(now(), host_name());
}
```

### A rule at every level

A wire into or out of a layer needs a rule **at every level of the layers it crosses** (E2099).
Lift each end of the wire to the boxes that hold it, from the top down, and leave out the layers
the two ends share: what is left on each side are the layers the wire leaves and the layers it
enters, outermost first. Each level pairs one from each side, and exactly one rule admits the wire
at each. Where one side has fewer layers, its innermost stays while the other descends. A side
with no layer left uses its module as the endpoint.

| Wire | Level | From | To | Rule |
|---|---|---|---|---|
| `core.clock ++> main` | The project's own boxes | `platform` | `main` | `Core` |
| `core.host ++> main` | The project's own boxes | `platform` | `main` | `Core` |
| | Inside `platform` | `machine` | `main` | `Machine` |
| `core.clock ++> core.host` | Inside `platform` | `core.clock` | `machine` | `Time` |

`core.clock` is placed by name inside `platform`, and no layer of `platform` holds it, so a wire
out of it crosses one level fewer than one out of `core.host`, which `machine` holds.

- **Each level is its own rule.** `Core` does not admit `core.host ++> main` inside `platform`,
  and `Machine` does not admit it at the top. A lower rule with no rule above it is E2099 at the
  level above; an upper rule that no wire reaches is E2205.
- **One rule admits a wire at a level** (E2208): two that both do are two names for one arrow.
- **A wire between sibling modules needs no rule.** A wire from a module into a sibling
  layer needs a rule even when a wildcard placed the module.

[`neojac arch`](../toolchain/arch.md) draws each level as its own picture, and the rule of that
level is the name on the arrow.

## Layers and spaces

A layer says what part of the design a module belongs to. A [space](../apps/archwire.md) says where
it runs. They are independent, and a module has one of each.

## What is rejected

| Code | Condition |
|---|---|
| E0164 | Anything but a layer or a line of module patterns in a `graph layers` block |
| E0165 | Anything but layers and module patterns in a layer |
| E0077 | A layer named as another layer |
| E2098 | A name or a pattern that matches no module |
| E2310 | A quoted path to a module whose path is all identifiers |
| E2374 | A pattern that names many modules, at the top of `graph layers` |
| E2201 | A module placed nowhere |
| E2202 | A module placed twice |
| E2203 | A layer that holds nothing |
| E2376 | A layer with no docstring |
| E2377 | A Jac module with no docstring |
| E2373 | A docstring whose summary is longer than 120 characters |
| E2378 | A layer that holds a single box |
| E2379 | A layer that is the project's only box |
| E2380 | A level of more than ten boxes |
| E2381 | A layer deeper than the project's boxes need |
| E2204 | Boxes of a level that take from each other |
| E2099 | A wire into or out of a layer that no rule admits, at any level it crosses |
| E2210 | A rule's end that is neither a layer nor an individual module |
| E2375 | A rule between modules alone |

Grammar: `neojac docs graph_layers` and `neojac docs layer_decl`.
