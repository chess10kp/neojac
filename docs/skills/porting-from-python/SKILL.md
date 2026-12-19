---
name: porting-from-python
description: Use when translating a Python module or script to Jac for neojac, or rewriting Python code as Jac: the mechanical rewrites, typing what Python left untyped, native standard library versus a dependency kept on CPython, what to do with Python features Jac refuses, and checking that the port behaves the same.
---
# Porting Python to Jac

## When to use this

Use it to turn Python source into Jac that neojac compiles to a native program. It assumes `writing-jac`. To call a Python package from Jac without porting it, use `using-python-packages`. For code written for the reference design, use `porting-from-the-reference-design`.

## Before you start

```sh
neojac docs start/primer               # the language, once
neojac docs start/coming-from-python   # every Python form beside Jac's, with the code it gets
neojac docs library                    # which standard modules are native
```

Preview the translation with `neojac port --check stock.py`, then run `neojac port stock.py`
to write it. See `neojac docs port` for the full command. A complete translation keeps
Python's behavior. In a CPython space the port keeps the Python objects named by
annotations and uses `any` where needed.

If the command exits with status 3, keep `stock.py` as the working source. Open the draft
at `.jac/port/stock.py/stock.jac` beside it. Each `__port_unresolved__` call records
the original code and the reason it needs a translation. Implement that behavior in
Jac, then check the result and compare it with Python before adopting it. A remaining
marker blocks checking and building with E4057, even inside an unused function.
Keep `stock.jac.host` beside the draft so the editor and
`neojac check .jac/port/stock.py/stock.jac` use CPython. Run the completed
module in its CPython space.
Port preserves edits to the draft. Use `--strict` to refuse unsupported constructs
without writing a draft.

For a file governed by `jac.toml` and `archwire.jac`, port reads the file as the project builds it. Where standalone modules are allowed, port keeps the Python source in place and applies the destination project’s lint rules to the translation. Review the output and any `annexes` with `neojac port --check --json <file>`.

**Never write `human_mode = true`** (`writing-jac`, step 1).

- `neojac port --check <dir>` prints the plan: each module after the modules it imports, and modules that import each other as one group. Port in that order, a step at a time, and run the project's tests after each.
- A complete `neojac port shop/use.py` writes `shop/use.jac` as the project's lint rules want it (its bodies in `shop/impl/use.impl.jac`, with no comment and no docstring but the module's own, which is the Python module's docstring: the others are removed; a module of a `cpython` space keeps its docstrings, which are Python's `__doc__`), moves `use.py` to `replaced-by-neojac/shop/use.py`, writes its imports of the project's modules as wires in `archwire.jac`, and does all of it only if the project then checks (E4008). A partial translation leaves the Python source and its wires in place.
- Port keeps the Python module's docstring as the Jac module's own. Where the `.py` has none, the Jac module opens with `"""Ported from use.py."""`, which names its source and nothing more: write what the module owns in its place.
- A module of the project imported by a script in no space is refused (E4009): put the script in a space, or port it too.
- A class Python makes (a `NamedTuple` or SQLModel base, `@dataclass`, a run-time `if` in its body, a class in a function) and a decorated function stay Python's in a `cpython` space; natively they are E5174, E5175 and E5176 (`neojac docs interop/python-classes`).
- A Python project's tests and scripts (files of its tree its wheel does not list) are its space's clients: they import the package as the space builds it, so the modules they import port. A module the wheel ships ports too: port lists its `.jac` in `[wheel."<dir>"] files`, and the wheel holds it as Python's own module.
- A port is Python's in a `cpython` space, down to what Python does wrong: a name read before the code binds it is Python's `NameError` or `UnboundLocalError`, an object with no `__repr__` prints as Python's does, and `from __future__ import annotations` stays Python's: in such a module each annotation is written as the source's text, which `check` reads as `any`.
- In the opening import group, `from typing import TYPE_CHECKING` or its alias can guard imports and bare annotations. Port omits those imports and their wires for a single binding under the standard `typing` contract. External import hooks must preserve the flag's runtime value. If a Python dependency writes the flag or passes the module to a call, port keeps the test. The same applies after executable code or a wildcard import and for a rebound name or an attribute like `typing.TYPE_CHECKING`.
- A re-export of a project module's name, an import of a name as itself (`from .registry import get_encoding as get_encoding`) or of a name `__all__` lists, is an `include`, and its wire an include wire (`neojac docs modules`, "include").
- A Python builtin used as a value (`_min=min`, `zip(*rows)`) is `builtins.min`, Python's own; an import of a module that is not installed is E4016 at the module's top only: in a function or a `try` it is Python's `ImportError` where it runs.
- If `neojac check` or `neojac build` says E4013, a port was killed part-way: run `neojac port --check` on a path of the project, which undoes that change first.
- A comparison whose value is kept where an operand is a Python object (`kept = a == b`, SQLModel's `User.email == email`) is written as Python's own, `operator.eq(a, b)`, since Jac's `==` on an `any` is a `bool`; one only tested (`if a < b`) stays an operator.
- A `def` in module code (under `try`, an `if`) is written where it stands, assigning the module's `glob` of its name, as Python binds it. So is an import in module code (`try: import json` falls back to `json = None`): `import json;` alone, which binds the module's `glob json` where it runs.
- A parameter the source leaves unannotated stays so (`def f(a, b=1)`): in a `cpython` space it is `any` to `check` and has no entry in `__annotations__`, as in the source. Natively a parameter has a type (E0052): give it one, or `any`.
- Python's `__init__` and `__post_init__` become `init` and `postinit`. Call the base constructor with `super.init(...)`. Ordinary Python methods named `init` or `postinit` keep their names. Write their calls as `` x.`init() `` and `` x.`postinit() ``. Keep the original strings in `getattr(x, "init")` and `getattr(x, "__init__")`.
- A module that only another platform's `comptime if` branch imports (`_pswindows` on macOS) is not loaded for this platform, so what it uses of that platform alone is not checked here. Port checks it for the platform that loads it; one only a system neojac builds for no target of loads (`_pssunos`) stays Python (E4017), and so does one whose Jac fails its own platform's check (E4018, with that check's errors): the rest of the run is written, and the importer imports it as Python does.
- An `except (ValueError, OSError) as err` binds `err` to their common base; `isinstance(err, ValueError) or err.errno == 2` reads `errno` of the `OSError` the right side is narrowed to.

Record what the Python does before you change it: run it on inputs that exercise each path and keep the output (`python3 stock.py > py.out`). That file is the port's acceptance test.

## Steps

### 1. Decide where each import comes from

For each `import` in the Python module, look it up with `neojac docs <module>` (`neojac docs json`, `neojac docs os.path`):

| The import is | Then |
|---|---|
| A native module (`os`, `sys`, `json`, `re`, `math`, `random`, `datetime`, `collections`, `itertools`, `functools`, `pathlib`, `subprocess`, `argparse`, `decimal`, ...) | Keep the import; it is compiled into the program |
| CPython's standard library only (`pickle`, `tkinter`, `unittest`, ...) | Keep it: it runs on the CPython neojac embeds, and gives Python values |
| A PyPI package | Keep it through CPython (`using-python-packages`), or port its use if it is small |
| A name the native module leaves out on purpose (E5142, E5143) | Do what the message says: usually a declared `obj`, or `importlib.import_module(...)` for CPython's |

A program that imports no Python module has no CPython in it. Prefer native code for the core of the port and keep CPython for what has no native counterpart.

### 2. Rewrite the forms

Mechanically, top to bottom: braces and `;`, `class` to `class` with `has` fields (or `obj` for a dataclass), `def __init__` to fields with defaults or `def init`, no `self` parameter, `from m import a` to `import from m { a }`, `if __name__ == "__main__":` to `with entry:__main__ { }`, tuples and unpacking in parentheses, `lambda` to a typed, braced lambda, `pass` to `{}`, `@dataclass` and `field(default_factory=list)` to plain `has` fields (a default is made anew for each object). The full table is in `neojac docs start/coming-from-python`.

Use `for shared x in xs` when a closure in a Python comprehension or generator
expression captures `x`. For example, `[lambda: x for x in range(3)]` becomes
`[lambda -> int { return x; } for shared x in range(3)]`. All three functions
return 2. Ordinary Jac `for x in xs` gives each item a fresh variable.

### 3. Type what Python left untyped

- Every parameter, field and return type gets a type. Read the callers to find it.
- Name the elements of a container, as in `dict[str, Item]`.
- Use `xs + ys` for a fresh list that accepts either input type. Use `xs += ys`
  for an in-place extension that aliases should observe. A typed list checks a
  `list[any]` before extension. In a CPython space, a Python iterator may add
  some items before it raises, and a custom `__iadd__` may replace the receiver.
- `Optional[T]` is `T | None`; a variable that holds two kinds of value is declared with the union where it is first bound.
- A value from a Python module is a `PyObject`; annotate the local where it should become a Jac value (`words: list[str] = shlex.split(...)`).
- `any` exists, but every use of it gives up checking: prefer a union or an interface.

### 4. Resolve the remaining Python constructs

| Python | Jac |
|---|---|
| Run-time decorators (`@lru_cache`, `@wraps`, your own) | Call the wrapper: `glob fib = lru_cache(maxsize=None)(fib_of);` |
| Attributes added to an object at run time | Declare every field with `has` |
| Integers past 64 bits | `i128`/`u128` when they fit, else `decimal` through CPython |
| `namedtuple`, `type(...)` making classes | A declared `obj` (or a `struct`) |
| A generator | Declare it `-> Iterator[T]`, or `-> Generator[Y, S, R]` where it is sent values (`x = yield v`) or returns one |
| Monkey-patching, `exec`, `eval` (W2001: there are none) | Restructure: code is all compiled ahead of time |

### 5. Check, build and compare

```sh
neojac check stock.jac
neojac fmt stock.jac
neojac build stock.jac -o stock && ./stock > jac.out
diff py.out jac.out
```

Then move the Python tests into `test` blocks (`testing-and-formatting`).

## A port, start to finish

The Python, `stock.py`:

```python
from dataclasses import dataclass, field


class OutOfStock(Exception):
    pass


@dataclass
class Item:
    name: str
    price: float
    tags: list = field(default_factory=list)


class Store:
    def __init__(self):
        self.items = {}
        self.stock = {}

    def add(self, item, n=1):
        self.items[item.name] = item
        self.stock[item.name] = self.stock.get(item.name, 0) + n

    def take(self, name):
        if self.stock.get(name, 0) <= 0:
            raise OutOfStock(name)
        self.stock[name] -= 1
        return self.items[name]

    def value(self):
        return sum(self.items[k].price * n for k, n in self.stock.items())


if __name__ == "__main__":
    s = Store()
    s.add(Item("pen", 1.5, ["office"]), 4)
    s.add(Item("ink", 3.0))
    s.take("ink")
    try:
        s.take("ink")
    except OutOfStock as e:
        print("out of", e)
    print(f"{s.value():.2f}", sorted(s.stock, key=lambda k: -s.stock[k]))
```

The Jac, `stock.jac`, which prints exactly what the Python prints:

```jac
obj OutOfStock(Exception) {}

obj Item {
    has name: str,
        price: float,
        tags: list[str] = [];
}

obj Store {
    has items: dict[str, Item] = {},
        stock: dict[str, int] = {};

    def add(item: Item, n: int = 1) {
        self.items[item.name] = item;
        self.stock[item.name] = self.stock.get(item.name, 0) + n;
    }

    def take(name: str) -> Item {
        if self.stock.get(name, 0) <= 0 {
            raise OutOfStock(name);
        }
        self.stock[name] -= 1;
        return self.items[name];
    }

    def value -> float {
        return sum(self.items[k].price * n for (k, n) in self.stock.items());
    }
}

with entry:__main__ {
    s = Store();
    s.add(Item("pen", 1.5, ["office"]), 4);
    s.add(Item("ink", 3.0));
    s.take("ink");
    try {
        s.take("ink");
    } except OutOfStock as e {
        print("out of", e);
    }
    print(f"{s.value():.2f}", sorted(s.stock, key=lambda (k: str) -> int { -s.stock[k] }));
}
```

```output
out of ink
6.00 ['pen', 'ink']
```

## Mistakes to expect

| Code | Python habit | Fix |
|---|---|---|
| E0001 | `if x:`, `for k, v in` | Braces; `for (k, v) in` |
| E0002 | `a, b = ...`, `global x`, `except:` | `(a, b) = ...`; delete `global`; `except Exception` |
| E0005 | `x = 1` or `from m import a` at the top level | `glob x = 1;`; `import from m { a }` |
| E0001 | `class P:` | `class P { ... }`, or `obj P { ... }` for a dataclass |
| E1490 | `@dataclass`, `@lru_cache` | A plain `obj`; call the wrapper |
| E1036, W1051 | `xs: list`, `x = None` | Name the element types; annotate the first binding with a union with `None` |
| E1030 | `obj.new_attr = 1` | Declare the field |
| E1110 | `"a" == 1`, comparing unrelated types | Compare values of one type |
| E0013 | `list`, `type`, `str` as names | Rename |
| E2225 | `pass` | `{}` |
| W2001 | `eval` | Restructure |
| E1202 | A generator with no declared type | `-> Iterator[int]` |

Watch for meanings that differ with no error: `int` raises `OverflowError` past 64 bits; a default is evaluated at each call (Python's shared mutable default is gone); an `obj` compares by fields, so two equal objects are `==`.

## Where to look things up

| Question | Command |
|---|---|
| Python's forms and Jac's, with codes | `neojac docs start/coming-from-python` |
| What the native library has | `neojac docs library`, `neojac docs <module>` |
| Python values in Jac | `neojac docs PyObject` |
| Calling CPython and PyPI | `neojac docs interop/python` |
| Types, unions, `any` | `neojac docs language/types` |
| Generators | `neojac docs language/generators` |
| Big integers | `neojac docs language/numbers-128` |
