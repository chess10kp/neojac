---
name: writing-jac
description: Use when writing or changing Jac code that neojac compiles, in any project or file: the loop of looking up, writing, checking, formatting, building and testing, and the rules that prevent most first-try errors.
---
# Writing Jac with neojac

## When to use this

Use it for any Jac you write or edit: a new module, a fix, a feature. Every other neojac skill builds on it. For narrower tasks continue in the sibling skill:

| Task | Skill |
|---|---|
| An error you do not understand | `resolving-diagnostics` |
| Data as nodes, edges and walkers | `modelling-with-graphs` |
| A new project from an empty directory | `starting-a-project` |
| A new or redesigned interface | `designing-interfaces` |
| Tests, formatting, lint rules | `testing-and-formatting` |
| Code written for the reference design | `porting-from-the-reference-design` |
| A Python module to translate | `porting-from-python` |

## Before you start

What you know of Python and of the reference design (jaseci's jaclang) is partly wrong here. neojac's documentation ships with the binary and describes the neojac you run. Read the overview once per session, then look up each construct before you use it:

```sh
neojac docs start/primer               # the language in one page: read it once
neojac docs start/coming-from-python   # what a Python habit gets wrong here, with its code
neojac docs                            # the map: every section and its pages
neojac docs section <heading>          # a section's pages, each with what it covers
neojac docs <word>                     # the section or page that defines a keyword, builtin, module or code
neojac docs search "<text>"            # pages and sections that mention a text
```

Look up, do not guess: `neojac docs lambda`, `neojac docs glob`, `neojac docs init`, `neojac docs import`, `neojac docs os.path`.

## Steps

1. **Find the project's root.** The nearest directory at or above your file that holds `jac.toml`. Its settings (lint rules, test directories, memory profile) apply to your code. `neojac docs toolchain/projects`. Never write `human_mode = true`; if a project's `jac.toml` has it, follow `neojac docs human_mode` before writing anything.
2. **Write the code** by the rules below. Keep docstrings within 88 columns, counting quotes and indentation. Annotate every parameter and field, and the return type of every function that returns a value. In a project, each module's file opens with a docstring that says what the module owns, its first paragraph 120 characters at most (E2377), and holds no other docstring and no comment (W3050, W3051): why the code is as it is goes in the commit message, or in `notes/<module>.md` where `jac.toml` says `notes = true` under `[fmt]`. Every body goes in an `impl` in `impl/<module>.impl.jac` (W3055); `neojac fmt --fix` moves bodies there and deletes comments.
3. **Fix and format what you changed:** `neojac fmt --fix <files>`. It moves bodies into `impl/`, deletes comments, rewrites old spellings (W3004, W3005) and lays the code out, even in a file that still has type errors; it leaves a file that does not parse as it was, and prints its errors. Never hand-format.
4. **Check it.** `neojac check <main.jac>` checks that module, everything it imports, and the main module's own tests. It prints nothing and exits 0 when the program is right.
5. **Resolve every error**, first to last, with `neojac docs <code>` for each code you do not know. Run `check` again until it is quiet. The skill `resolving-diagnostics` has the method.
6. **Build and run.** A project is built by its apps: its `archwire.jac` declares the app whose space starts at the main module (`starting-a-project`). `neojac run <app>` builds it and runs it; `neojac build <app> -o main && ./main` keeps the executable. A module of a project is not built by its path (E5153). A file no project holds is: `neojac run main.jac`, `neojac build main.jac -o main`.
7. **Test:** `neojac test <module.jac>` for the module you changed (`testing-and-formatting`).

A program that shows most of the rules at once:

```jac
import from math { sqrt }

glob runs: int = 0;

obj Point {
    has x: float,
        y: float,
        norm: float postinit;

    def postinit {
        self.norm = sqrt(self.x * self.x + self.y * self.y);
    }

    def scaled(k: float) -> Point;
}

impl Point.scaled(k: float) -> Point {
    return Point(self.x * k, self.y * k);
}

def farthest(points: list[Point]) -> Point | None {
    runs += 1;
    best: Point | None = None;
    for p in points {
        if best is None or p.norm > best.norm {
            best = p;
        }
    }
    return best;
}

with entry:__main__ {
    pts = [Point(3.0, 4.0), Point(1.0, 1.0)];
    far = farthest(pts + [pts[1].scaled(10.0)]);
    if far is not None {
        print(far.x, round(far.norm, 2));
    }
    names: dict[str, int] = {};
    for (i, p) in enumerate(pts) {
        names[f"p{i}"] = int(p.norm);
    }
    (first, second) = (pts[0].norm, pts[1].norm);
    print(names, first > second, runs);
    print(sorted(names, key=lambda (k: str) -> int { -names[k] }));
}

test "farthest picks the longest" {
    far = farthest([Point(1.0, 0.0), Point(0.0, 2.0)]);
    assert far is not None and far.y == 2.0;
}
```

```output
10.0 14.14
{'p0': 5, 'p1': 1} True 1
['p0', 'p1']
```

## The rules

1. **Statements end with `;`, blocks are in braces.** `if x > 0 {`, never `if x > 0:`. Indentation means nothing.
2. **A module's top level holds declarations only.** Code that runs goes in an entry block. A program's main code goes in `with entry:__main__ { ... }`, which runs when the module is the program, and not when it is imported or under `neojac test`; a plain `with entry { ... }` runs in all three, before the tests, so keep it for setup the tests rely on. A module variable is `glob name: T = value;`, and a function assigns it directly: there is no `global` or `nonlocal`. Names bound in an entry block are locals of that block, not globals.
3. **No empty parentheses in a declaration:** `def total -> int`, `obj Cart {`, `lambda { ... }`. A call keeps them: `cart.total()`.
4. **Methods do not list `self`.** It is there in every method; write it only to state how the receiver is taken.
5. **Data types are `obj` with `has` fields.** The constructor comes from the fields, positional or by name. The generated constructor calls `postinit` after setting the fields. A written `def init(...)` replaces the generated constructor and calls `self.postinit()` explicitly if needed. Write ordinary methods of these names as `` def `init `` and `` def `postinit ``.
6. **A local has one type,** its first binding's. A local that may hold two kinds of value is declared with a union where it is first bound: `best: Point | None = None;`.
7. **Unpacking takes parentheses:** `(a, b) = pair;`, `for (k, v) in d.items() { ... }`.
8. **Many everyday words are reserved.** The type words (`list`, `str`, `type`, `dict`, `bytes`, `any`, the number types) and `root`, `node`, `edge`, `walker`, `graph`, `entry`, `exit`, `here`, `visitor`, `test`, `obj`, `enum`, `match`, `case`, `switch`, `default`, `report`, `visit`, `spawn`, `skip`, `wait`, `flow`, `set`, `by` cannot name a variable, a parameter, a field, a function, or an app, space or layer in `archwire.jac` (E0013): choose another word, or keep the name with a backtick before it where it is bound and wherever the bare word would be read as the keyword (`` `by = 2; ``, ``print(`by);``). After `.` and in a keyword argument it is written bare. `neojac docs keyword` lists them all.
9. **A lambda is typed and braced:** `lambda (x: int) -> int { x * 2 }`. A body of one expression, with no `;`, is its value.
10. **A declared return type is returned on every path.** Falling off the end is an error, unless the type admits `None`.
11. **Bodies may live in impl blocks.** Declare `def scaled(k: float) -> Point;` and write `impl Point.scaled(k: float) -> Point { ... }` with the same signature, in the module or in its annex `impl/<module>.impl.jac` (`neojac docs language/impl`). A walker's ability repeats its trigger: `impl Payroll.at_team with Team entry { ... }` (W3010 without it).
12. **Imports are declarations at the top:** `import os;`, `import from os.path { join, basename }`, `include util;` for every name. An import resolves to neojac's runtime, then the native standard library, then CPython's (`neojac docs library`); in a file no project holds, to a module beside it first. Python packages are `using-python-packages`. A module of a project never imports another module of the project: `archwire.jac` wires it (E1144; `starting-a-project`, "Wire the modules").
13. **`int` is 64 bits** and raises `OverflowError` past that. A decorator is a compile-time call, not a run-time wrapper.

## Mistakes to expect

| Code | What it means | Fix |
|---|---|---|
| E0002 | A `;` (or `}`, `,`) is missing | Add it at the place shown |
| E0001 | Python's `if x:` or `for k, v in` | Braces; `for (k, v) in` |
| E0005 | A statement at the top level, or `from x import y` | Move it into `with entry`; `import from x { y }` |
| W3005 | `def f()`, `obj A()` | `def f`, `obj A` |
| W3004 | `def __init__`, `def __post_init__` | `def init`, `def postinit` |
| E5090 | A `class` deriving from an `obj` | Make it an `obj` too |
| E1452 | A local bound to a second type | Declare the union where it is first bound, or use a second name |
| W1051 | A type that cannot be inferred: `x = None`, `{}` never used, `defaultdict(list)` | Annotate it; `defaultdict(list[int])` |
| E0013 | A keyword or type word used as a name | Rename it |
| W2001 | An unknown name, often a `with entry` local read from a function | Make it a `glob`, or pass it |
| E1004 | A function may end without returning its declared type | Return on every path |
| E1003 | A function returns a value and declares no return type | Declare `-> T` |
| E1002 | A `return` value, or a bare `return;`, does not fit the declared return type | Return a value of that type, or widen it (`-> int \| None`) |
| W1100 | No module of that name | Check the spelling and the project's root |
| E1490 | A run-time decorator such as `@lru_cache` | Call it: `glob fib = lru_cache(maxsize=32)(fib_of);` |
| W3035 | `x is 1`, `s is "a"` | `==` |

Every `W` code is an error here. `neojac docs <code>` gives the entry, its example and its fix.

## Where to look things up

| Question | Command |
|---|---|
| The language in one page | `neojac docs start/primer` |
| Variables, scope, `glob`, unpacking | `neojac docs language/variables` |
| Types, unions, `any`, inference | `neojac docs language/types` |
| Functions, parameters, lambdas | `neojac docs language/functions` |
| `obj`, fields, `init`, properties | `neojac docs language/archetypes`, `neojac docs language/fields` |
| Impl blocks and annexes | `neojac docs language/impl` |
| Imports and how a module is found | `neojac docs language/modules` |
| The standard library | `neojac docs library` |
| A command's options | `neojac docs toolchain/check`, `toolchain/test`, `toolchain/fmt` |
