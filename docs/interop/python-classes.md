---
description: What a cpython space makes as Python does - a class with a Python base, a Python decorator or a run-time if or a try in its body, and a class in a code body, made where its statement runs; decorators that run as a function is made; annotations Python reads; doc strings; imports in a code body; the names a module's imports bind; generators and raise of any object - and what each is refused as elsewhere.
keywords: host-made class, class body try, Python base, NamedTuple, dataclass, total_ordering, class decorator, run-time decorator, staticmethod, classmethod, annotations, inspect.signature, __annotations__, Annotated, typing.Any, Python class in Jac, importlib.reload, __spec__, spec_from_file_location, module start order, cls static, __qualname__
grammar: members_try
---
# Classes and decorators in a cpython space

A space whose host is `cpython` is Jac lowered to Python and run on neojac's CPython
([Hosts](../apps/hosts.md#cpython)). There, Python's own machinery runs on Jac's declarations: a
class can be made by a Python base or a Python decorator, a function's decorators run as Python
runs them, and Python reads a function's annotations and doc string. This page says what Python
makes in such a space, and what the same program is in a space of another host.

The examples on this page are the module `main` of a project whose `archwire.jac` says

<!-- example: not checked: a project's archwire.jac, which names main.jac beside it -->
```jac
graph spaces {
    space s: cpython { entry main; }

    app s { run s; }
}
```

and each prints what is shown under it with `neojac run s`, written in `main.jac` below the
docstring that every module of a project opens with.

## Classes Python makes

A class is made by Python, as its `class` statement runs, when it has any of these:

- **a base that is a Python name** (`NamedTuple`, `enum.Flag`, a SQLModel or pydantic model), or
  a base that is such a class;
- **an import in the class body**. Python executes it when the class is created.
  For example, after `import math as numbers;` the class can define
  `answer = numbers.isqrt(1764);`. The alias is a class attribute. A function
  imported with `import from helpers { display }` binds the instance when
  called through it, just like a method.
- **a subscripted base in a `class` statement**, such as `typing.Generic[T]` or
  `Visitor[builtins.int]`. Python evaluates the subscription and resolves the bases.
  The class retains the original generic argument in `__orig_bases__` when Python
  replaces a generic alias with its origin.
- **keywords** after its bases (`class Item(Base, table=True)`);
- **a decorator that is not a compile-time function of the program**: a Python callable
  (`@dataclass`, `@functools.total_ordering`), a decorator produced by nested calls
  such as `@factory()()`, or a function of the program's own
  (`@retry_on_failure()`, [below](#a-class-decorated-by-a-function-of-the-program));
- **an `if` among its members that is not `comptime`**, whose test is known only as the program
  runs, or **a `try` among its members** ([below](#a-class-bodys-try)).

Each base expression keeps its own binding and its position. For example,
`class Mixed(collections.UserDict, UserDict) {}` takes the first base from
`collections` and the second from the surrounding scope. The two classes
can share a name.
- **an assignment to names in a `class` body**, including a chain such as
  `first = second = make();`. The class namespace receives the same value under each
  name, from left to right. The second store needs no lookup of the first name.
  An assignment can also replace a value in the class namespace. For example,
  `second = second + [7];` reads the previous value and changes only `second`.
  A method that retained the earlier value as a default keeps it.
- **a static field whose value reads a global its module's code makes** (`glob POSIX: any;`
  set in `with entry`, then `static has kinds: any = ["a"] if POSIX else [];`): made where its
  statement stands, after that code has run, as Python would. Natively, the class's statics are
  set before the module's code runs, and the read raises `NameError`
  ([Variables](../language/variables.md)).

Such a class is Python's, from its body:

- **Its `has` fields are the class body's annotated names**, with their values, evaluated once as
  the class is made, and its annotations as written (`any` is `typing.Any`). A subclass can
  annotate a name without giving it a value. Its inherited constructor need not set that name.
- **Its static fields are the body's plain assignments**, and its keywords are the class
  statement's.
- **Its methods are as written.** An override of a method on a Python base keeps its own
  signature and annotations. Python binds arguments to the method selected at run time.
  Jac generates no constructor, `__eq__`, `__hash__` or
  `__repr__` for it: its base's or its decorator's machinery reads the fields. Its `init` is
  Python's `__init__`, its constructor, and `super.init(...)` calls the base's `__init__`: a
  class Python makes is constructed as Python constructs it.
- **It is made where its statement stands**, in order with the module's `with entry` code, as
  Python makes a class where its `class` statement runs.
- **Its comparisons, arithmetic and attributes are Python's.** A call of the class, and a member
  it does not declare (one its base gives it), are dynamic to the checker; an operator no Jac
  method of the class defines is too (`total_ordering`'s `>=`). An instance takes any attribute:
  `self.pid = pid` in an `__init__` adds one. Python looks up inherited item and
  membership operations too. A subclass of `dict` can use `key in self`,
  `self[key] += 1` and `del self[key]`. A subclass of `list` can read, assign
  and delete slices in the same way.
- **Python calls its copy hooks.** The `copy` module passes the memo dictionary to
  `__deepcopy__`. Both `__copy__` and `__deepcopy__` can return `any`, including an instance
  constructed with `type(self)` at run time.

<!-- example: not checked: runs in a cpython space -->
```jac
import builtins;
import functools;
import from dataclasses { dataclass, field }
import from typing { NamedTuple }

@functools.total_ordering
@dataclass(frozen=True)
class Ver {
    has major: int;
    has minor: int = 0;
    has tags: list[str] = field(default_factory=builtins.list);

    def __lt__(other: any) -> bool {
        return (self.major, self.minor) < (other.major, other.minor);
    }
}

class Pair(NamedTuple) {
    has left: int;
    has right: str | None = None;

    def both -> str {
        return str(self.left) + "/" + str(self.right);
    }
}

with entry {
    print(Ver(1) < Ver(1, 2), Ver(2) >= Ver(1, 9), Ver(1, 2) == Ver(1, 2), Ver(3));
    p = Pair(1);
    print(p, p.both(), p._replace(left=2));
}
```

```text
True True True Ver(major=3, minor=0, tags=[])
Pair(left=1, right=None) 1/None Pair(left=2, right=None)
```

`Ver(1).major = 2` raises `dataclasses.FrozenInstanceError`, as Python's does.

An `init` of a class with a Python base:

<!-- example: not checked: runs in a cpython space -->
```jac
import from collections { UserList }

class Stack(UserList) {
    def init(first: int) {
        super.init([first]);
        self.top = first;
    }
}

class Pair(Stack) {
    def init(a: int, b: int) {
        super.init(a);
        self.append(b);
    }
}

with entry {
    p = Pair(1, 2);
    print(p, p.top, "__init__" in (Stack as any).__dict__);
}
```

```text
[1, 2] 1 True
```

### A class decorated by a function of the program

A decorator of the program's own that is not a compile-time function (a function that takes the
class and gives one back, a call that makes such a function, or a global of the project bound to
one, `skipif = pytest.mark.skipif;` then `@skipif(...)`) is Python's too: it runs as the
class is made, as `@retry_on_failure()` runs on a test class in Python. The class is then made by
Python, as with a Python decorator, so Jac generates no constructor for it.

<!-- example: not checked: runs in a cpython space -->
```jac
def tagged(label: str) -> any {
    def mark(cls: any) -> any {
        cls.label = label;
        return cls;
    }
    return mark;
}

@tagged("slow")
obj Probe {
    has n: int = 0;

    def twice -> int {
        return self.n * 2;
    }
}

with entry {
    p = Probe();
    p.n = 4;
    print(Probe.label, p.twice());
}
```

```text
slow 8
```

A class inside a function can take its decorator from an argument or a local
definition. A nested class can use a callable from the enclosing class namespace.
Python evaluates the decorator expressions from top to bottom before executing the
class body. It then applies them from bottom to top and binds the last result to
the class name. If one raises, an enclosing handler can catch the exception.

In a native or JavaScript space the same decorator is E1490: a decorator there is a
compile-time function.

### A class body's run-time `if`

An `if` among a class's members runs as the class is made, and the members of the arm it takes are
the class's. A member is declared once, but for a static declared again in another arm of the
same `if`, with the same annotation: it is one attribute, which the arm that runs sets. Any other
member declared twice is E0077.

<!-- example: not checked: runs in a cpython space -->
```jac
import math;

glob HAS_EXTRA: bool = math.pi > 3;

class Proc {
    def __init__(pid: int) -> None {
        self.pid = pid;
    }

    if HAS_EXTRA {
        def extra -> int {
            return self.pid * 2;
        }
    } else {
        static has kind: str = "none";
    }
}

with entry {
    print(Proc(3).extra(), hasattr(Proc, "kind"));
}
```

```text
6 False
```

An `if` that tests the platform is a `comptime if`, which every host decides as the program
compiles ([comptime if](../language/compile-time.md#among-declarations-and-members)).

A static's value in a class Python makes reads the class's statics declared above it by their bare
names, as a Python class body reads them: `static has big: int = small + 1;` after
`static has small: int = 1;` reads the class's `small` ahead of any global of that name.
Natively a class's statics are not names in its body (W2001).

An unannotated assignment in a Python class body, such as `names = ["base"];`,
creates the attribute before the next statement runs. A later augmented assignment
to that name, such as `names += ["extra"];`, runs in place, including inside an
`if` or `try`. CPython stores the result of the operation back into the class
namespace, even when `__iadd__` returns a different object. This form requires
an earlier plain assignment to the name in the class body.

A class body can remove temporary names after using them. For example, after
`static has small: int = 1;` and `static has big: int = small + 1;`, the statement
`del small;` leaves `big` equal to 2 and removes `small` from the class namespace.
CPython executes the deletion where it appears. A later bare read can see a global of
the same name. Separate multiple names with commas.

### A class body's `try`

```ebnf
members_try ::= "try" members_block ("except" expression members_block)* ("else" members_block)? ("finally" members_block)?
```

A `try` among a class's members runs as the class is made, as a `try` in a Python class body does:
its block declares members until a statement raises, a handler whose class matches declares its
own, `else` declares its members where nothing raised, and `finally` always does. A static
declared in two arms of the `try`, with the same annotation, is one attribute, whose value is that
of the arm that ran last. A handler does not name the exception: `except E as e` would make `e` an
attribute of the class.

<!-- example: not checked: runs in a cpython space -->
```jac
import os;

class Limits {
    try {
        static has source: str = "env";
        static has limit: int = int(os.environ.get("LIMIT", "none"));
    } except ValueError {
        static has limit: int = 4;
    } else {
        static has parsed: bool = True;
    } finally {
        static has read: bool = True;
    }
}

with entry {
    print(Limits.limit, Limits.source, hasattr(Limits, "parsed"), Limits.read);
}
```

```text
4 env False True
```

### A class inside a class

In a cpython space a `class` can declare another `class`. Python builds the inner class when
it reaches the declaration. The next member can use it by name, including as a base. Outside the
body, qualify it with the enclosing class. The module gains no name for the inner class.

<!-- example: not checked: runs in a cpython space -->
```jac
import builtins;
import enum;

class Props(builtins.object) {
    class Option(`enum.Enum) {
        static has YES: any = "yes";
        static has NO: any = "no";
    }

    static has default_option: any = Option.YES;

    def picked -> any {
        return Props.Option.YES;
    }
}

with entry {
    print(Props.Option.YES, Props.Option.__qualname__, Props().picked(), Props.default_option);
}
```

```output
Option.YES Props.Option Option.YES Option.YES
```

### A class in a code body

A class declared in a function, a method or a `with entry` block is made by Python where its
statement runs, each time it runs, as a Python `class` statement in a function is: two calls make
two classes. An `obj` there with no Python base is a Jac `obj` still, whose fields are its
constructor's parameters (`Local(n=k)`); one over a Python base is a Python class.

<!-- example: not checked: runs in a cpython space -->
```jac
import reprlib;

def shower -> any {
    class Short(reprlib.Repr) {
        has kind: str = "short";

        def repr_str(x: any, level: any) -> str {
            return x[:3];
        }
    }
    return Short;
}

with entry {
    first = shower();
    print(first().repr("abcdef"), first.kind, first is shower());
}
```

```text
abc short False
```

A class there may read the names of the body it is in, a parameter or a local, as Python's
closure does: each read sees the name's binding when the read runs, so a name the body binds again
after the class statement is read with its new value.

<!-- example: not checked: runs in a cpython space -->
```jac
import reprlib;

def made(n: int) -> any {
    class Shown(reprlib.Repr) {
        def repr_int(x: any, level: any) -> str {
            return str(x + n);
        }
    }
    n = n * 10;
    return Shown;
}

with entry {
    print(made(2)().repr(1));
}
```

```text
21
```

Its bases and its attributes' values are evaluated where the statement runs, as Python evaluates
them, so they may read the body's names too: a base an import in the function gives
(`import ctypes;` then `class iovec(ctypes.Structure) { ... }`), or an attribute made from a local
(`static has wide: any = width;`). A base that names a class of the program is that class.

On a JavaScript host the base may also be a local value of type `any`. Each evaluation of
the statement uses the current value of the base. A method or field that captures a local
of the enclosing body is refused (E5177).

### In a space of another host

A native or JavaScript program's classes are known as it compiles, so these are not made there:

| Code | In a native or JavaScript space |
|---|---|
| E5174 | A class or a function decorated by a Python callable |
| E1490 | A class or a function decorated by a function of the program that is not compile-time |
| E5175 | An `if` among a class's members that is not `comptime` |
| E5220 | A `try` among a class's members |
| E5176 | Natively, a class in a code body: declare it at the module's top level. On a JavaScript host JavaScript makes it where its statement runs, a new class each time, as Python does ([Hosts](../apps/hosts.md)) |
| E2101 | Keywords after a class's bases |

A class whose base is a Python class is, natively, a subclass of it in the embedded interpreter
([Python](python.md)).

## Decorators

In a cpython space, a decorator that is not a compile-time function of the program
([Decorators](../language/decorators.md)) runs as Python runs it: on the function as it is made,
the nearest the `def` first, and its result is what the name holds. A function decorated so is
made where its `def` stands; a method, as its class is made.

<!-- example: not checked: runs in a cpython space -->
```jac
import functools;

def twice(f: any) -> any {
    @functools.wraps(f)
    def wrapper(*args: any) -> any {
        return f(*args) * 2;
    }
    return wrapper;
}

@twice
def area(w: int, h: int) -> int {
    return w * h;
}

obj Box {
    @functools.cache
    static def made(n: int) -> int {
        return n + 1;
    }
}

with entry {
    print(area(3, 4), area.__name__, Box.made(1), Box.made.cache_info().misses);
}
```

```text
24 area 2 1
```

A `static def` is Python's `staticmethod` and a `class def` its `classmethod`, made one after
its decorators run. Where Python would apply the wrapper among other decorators, the method names
it in its place: `@builtins.staticmethod` on a `static def`, `@builtins.classmethod` on a
`class def`. A function marked `@python_function` can also take an explicit
`@builtins.classmethod`. Other mismatches give E2241.

A plain Python function in a class can have no positional parameters at all.
With `import from jaclang.comptime { python_function }`, put `@python_function`
on a `static def` in a class Python makes. It leaves the function itself in the
class dictionary. Reading it through the class returns the function. Reading it
through an instance binds that instance, so a call with no argument passes one
argument. A variadic function can accept it. A zero-argument function raises
`TypeError` on such a call, just as in Python.

The same declaration keeps an explicit receiver in the function signature.
For example, Python's `def read(obj, self)` uses `obj` for the instance and
accepts `self` as a separate keyword. In a class method like
`def read(meta, cls)`, `@builtins.classmethod` binds `meta` to the class.
The caller still supplies `cls`. Both names remain visible on the underlying
function when inspected with `inspect.signature`.

### Private Python names

Python binds a method declared as `__read` in class `Secret` under the name
`_Secret__read`. The function itself keeps `__read` as its `__name__`.
To represent both names in a CPython space, import `python_private` from
`jaclang.comptime` and put the original spelling on the declaration.

<!-- example: cpython -->

```jac
import builtins;
import from jaclang.comptime { python_private }

class Secret(builtins.object) {
    @python_private("__read")
    def _Secret__read -> any {
        return 42;
    }
}
```

The same marker works on a function nested in a method. CPython sees the
original name when it creates the function, before any Python decorators
run. Without the marker, Jac uses the name as written. For example,
`def _Secret__read` keeps that full name, and `def __read` binds `__read`.

For a nested class, use the `"class"` role. For example, Python binds a
class declared as `__Inner` inside `Secret` to `_Secret__Inner`. Write
`@python_private("__Inner", "class")` on `class _Secret__Inner`. Its own
method `__read` binds to `_Inner__read`, using the inner class’s original
name. The rule also covers a class declared inside a method.

For a property declared as `has _Secret__count`, put
`@python_private("__count")` on the class. It applies to all declared
accessors. If only the getter was spelled `__count` and the setter was
spelled `_Secret__count`, use `@python_private("__count", "getter")`.
Use `"setter"` for the reverse case. A mismatched binding, a missing
accessor or an overlapping marker gives E1492. The marker records names
only. It adds no access restriction.

## Annotations

Every function's annotations are Python's, as `inspect.signature` and `typing.get_type_hints`
read them, so a library that reads them (FastAPI's parameters and dependencies, pydantic's
fields) finds what the source said:

- a Jac class is the class, and a Python name is its value;
- `Annotated[T, ...]` is carried with its metadata, and to the checker it is `T`;
- a `type` alias over Python names is its value: `type SessionDep = Annotated[Session,
  Depends(get_db)];`;
- a Python generic class or a global that holds a generic alias can take arguments in
  an annotation. For example, `typing.get_type_hints` sees the argument in `Entry[int]`
  and the result of applying `Entries[int]` when `Entries` holds `list[T]`.
- a sized number (`i64`, `f32`) is `int` or `float`, and `any` inside a type (`list[any]`) is
  `typing.Any`;
- a parameter written with no annotation, `def f(a, b: int)`, has none: `check` reads it as `any`,
  and `__annotations__` holds no entry for it, as Python's own `def f(a, b: int)` holds none. On
  every other host it is E0052;
- **a parameter or a result annotated with the bare type `any` has none either**: `any` is Jac's
  word for what Python leaves unannotated, so `-> any` puts no `return` in `__annotations__`, and
  a def `neojac port` wrote from an unannotated Python def has the annotations its source had. A
  `typing.Any` the source wrote stays `typing.Any`.

<!-- example: not checked: runs in a cpython space -->
```jac
import inspect;

def twice(x, y: int = 2) -> any {
    return x * y;
}

with entry {
    print(twice("ab"), twice(3, 3));
    print((twice as any).__annotations__);
    print(inspect.signature(twice));
}
```

```text
abab 9
{'y': <class 'int'>}
(x, y: int = 2)
```

A Python name used as a type (`EmailStr`, `uuid.UUID`, `Literal["a", "b"]`) is `any` to the
checker, on every host.

In a cpython space, `import from jaclang.comptime { PythonAnnotation }` lets a signature
carry a Python class, type parameter or factory call as metadata. For example, the return annotation
`-> PythonAnnotation[Record]` gives Python the class `Record`. The function can return any
value. The checker still resolves the name `Record`. The wrapper itself has no runtime
representation. This lets `neojac port` preserve a Python abstract method whose body
falls through and a generic decorator that writes an attribute on the function it receives.

A builtin in a runtime annotation follows Python lookup too. In
`` def read(items: PythonAnnotation[`list[`int]]) -> any ``, the escaped names refer to
Python bindings. If a caller sets `module.int = str` before first reading
`module.read.__annotations__`, the annotation for `items` is `list[str]`. An unbound name
that Python does not supply is a compile error. A type parameter bound such as
`` T: PythonAnnotation[`int] `` is evaluated when Python reads `__bound__`. Defaults
and lazy type aliases follow the same lookup rule.

A nested declaration can use an enclosing name in a runtime annotation. In
`def read(value: PythonAnnotation[kind] := kind) -> any`, Python saves the default
when the definition runs. It looks up `kind` for the annotation when code first
reads `read.__annotations__`. For a method this lookup can see a class attribute
defined later in the same class. An ordinary name in the method body still follows
function scope.

A nested function in a CPython space can also declare runtime type parameters.
Write `def read[T](item: PythonAnnotation[T]) -> PythonAnnotation[T]` to refer to
the parameter in its signature. Each execution of the declaration creates a new
parameter object. Its closures share the object and its bound can refer to an
enclosing local. Nested functions with static generic signatures or compile-time
parameters are still unsupported.

The same rule applies to Python classes imported from another module in the project.
If `Report` is a Python class, a parameter annotated with `Report` accepts a test double
that implements the methods the function calls. Python still sees the original class
in the annotation. A parameter or result that names an imported Jac `obj` keeps its
usual Jac type checks.

In a signature such as `def read(value: PythonAnnotation[make_type()]) -> any`, Jac checks
the call and leaves the parameter type as `any`. CPython calls `make_type()` when code
first reads `read.__annotations__`. It caches a successful result. If the call raises,
the next read tries again. A qualified name such as `web.Request` uses the module that
the import actually bound, including an import inside a `try`.

**An annotation may name a variable of the module, and may be a string**, as Python's may. A
`glob` named where a type stands (`Annotated[Kind, "which"]`, where module code binds
`Kind = typing.Literal["a", "b"]`) is `any` to the checker, which checks the name as a read of the
global, and Python is handed its value. A string literal (`n: "int"`) is the string, as Python
keeps a forward reference, and `any` to the checker. Natively and on a JavaScript host neither is
a type: E2018 for the variable, E1163 for the string.

<!-- example: not checked: runs in a cpython space -->
```jac
import typing;

glob Kind: any;

with entry {
    Kind = typing.Literal["a", "b"];
}

def picked(kind: typing.Annotated[Kind, "which"], n: "int" = 1) -> str {
    return kind * n;
}

with entry {
    print((picked as any).__annotations__);
    print(typing.get_type_hints(picked, include_extras=True)["n"], picked("b", 3));
}
```

```text
{'kind': typing.Annotated[typing.Literal['a', 'b'], 'which'], 'n': 'int', 'return': <class 'str'>}
<class 'int'> bbb
```

### Module annotations

In a cpython space a typed module declaration such as `glob count: int;` puts
`count` in the module's `__annotations__`. It leaves the name unbound until the
module assigns a value. A declaration with `any` leaves the annotation out.

When execution determines whether the module annotates a variable, select it with
`glob` in the module's entry code. CPython records the annotation only if that
statement runs. The declared storage type still governs assignments.

<!-- example: not checked: runs in a cpython space -->
```jac
import sys;

glob encoding: any;

with entry {
    glob encoding;
    if sys.stdout is not None {
        encoding: str = sys.stdout.encoding;
    }
}
```

### A default made once

A default written with `=` reads its value each time a call leaves the parameter out.
Use [`:=`](../language/functions.md#retaining-a-default) to evaluate the default when the
definition runs. Python keeps that object in the function's defaults, so tools such as
`inspect.signature` see it. A method of a class made by Python can use names already bound in
the class body. A function defined in a loop gets a separate set of defaults each time.

<!-- example: not checked: runs in a cpython space -->
```jac
import inspect;

glob SHELF_DEFAULT: any;

with entry {
    SHELF_DEFAULT = [1];
}

def shelved(where: any := SHELF_DEFAULT) -> any {
    return where;
}

with entry {
    print(inspect.signature(shelved), shelved() is SHELF_DEFAULT);
}
```

```text
(where=[1]) True
```

If the module later sets `SHELF_DEFAULT = [2]`, `shelved()` still returns the original list.
With `where: any = SHELF_DEFAULT`, it would return the new list.

`import from __future__ { annotations }` is Python's own future statement in a cpython space:
Python postpones the module's annotations, keeping each as its text, so a raw `__annotations__`
read gives strings and `typing.get_type_hints` gives the objects. It governs the whole module, its
classes too, and `neojac fmt --fix` keeps it there. It also binds Python's feature object to
`annotations`, or to the name given by `as`. A second module can import that name.
In a program of any other host it does
nothing, and is W3009.

In such a module every annotation is the text written, a nested def's and an annotated local's
among them, and nothing more: `check` reads each as
`any` and resolves no name in it, as Python does not, so an annotation may name what only an
`if TYPE_CHECKING:` import would bind, or nothing at all. The module's program hands Python the
text as written:

<!-- example: not checked: runs in a cpython space -->
```jac
import from __future__ { annotations }

def f(x: int, ys: list[Undefined]) -> list[str] {
    return [str(x)];
}

with entry {
    print((f as any).__annotations__);
    print(f("a", []));
}
```

```text
{'x': 'int', 'ys': 'list[Undefined]', 'return': 'list[str]'}
['a']
```

## Doc strings

A doc string is the program's in a cpython space: a function's, a class's and a module's is its
`__doc__`, as in Python, and neither a lint rule nor `neojac fmt --fix` removes it there.

<!-- example: not checked: runs in a cpython space -->
```jac
import inspect;
import from typing { Annotated }

obj Point {
    has x: int = 0;
}

type Tag = Annotated[str, "a tag"];

"""Where a point is placed."""
def placed(p: Point | None, n: int, tag: Tag = "") -> list[Point] {
    return [];
}

with entry {
    print(inspect.signature(placed));
    print((placed as any).__doc__);
}
```

```text
(p: __main__.Point | None, n: int, tag: Annotated[str, 'a tag'] = '') -> list[__main__.Point]
Where a point is placed.
```

## Lazy imports

In a cpython space, a module can ask Python to defer an import until a name is used.

<!-- example: cpython -->

```jac
lazy import colorsys as palette;
lazy import from fractions { Fraction as ratio }
```

The choice belongs to the import. Another name from the same module can be imported
eagerly. Python resolves the binding on first use and reports any import error there.
A wildcard import needs the names immediately and cannot be lazy.

## An import in a code body

An `import` in a function loads its module where it runs, as on every host
([Modules](../language/modules.md#an-import-in-a-code-body)). In a cpython space it may also name
a Python module, which Python loads there; its names are `any` to the checker. What Python cannot
load as it runs, a path or an `include`, is E5173.

A project module imported only inside a function is absent from `sys.modules` until
the import runs. This holds for a space with an entry and for a wheel. The import
binds its name in the function, so a local alias can shadow a module global or
replace a parameter without changing the module's attributes.

In a `with entry` block, `import from _bisect { * }` runs in the module namespace. For
example, a package can put it inside a `try` after defining its own functions. If loading
the extension succeeds, Python replaces those bindings with the extension's exports.
If the extension is absent, the package can catch `ImportError` and keep its own functions.
The checker still requires declarations for names used by the program.

Project wildcard imports follow the same rules. For example, `import from .stock { * }`
uses the actual value of `stock.__all__` at that point, including any changes made during
initialization. A wire such as `shop.stock ++> shop { * }` records the dependency while
the statement in the module performs the import. The module can also export these names.

A CPython module that populates its namespace at run time can declare `glob *;`.
A caller can import a name that the checker cannot see in advance. Its type is `any`
and Python raises an exception if the requested name is absent. A module wildcard
import also opens the module's exports. Explicit declarations keep their types.
The declaration creates no values and introduces no local names.

The wildcard must stand alone. Using it inside a function, or in a module with
entry-local variables, is E5090. Use `glob` for bindings that belong to the module.
In a CPython space, a handler in module code can bind a declared global. With
`glob caught: any;`, the name in `except ValueError as caught` is visible to
other functions while the handler runs. Python clears it when the handler exits.

<!-- example: not checked: runs in a cpython space -->
```jac
def address(text: str) -> any {
    import ipaddress;
    import from os.path { basename as base }
    return [str(ipaddress.ip_address(text)), base("/a/b.txt")];
}

with entry {
    print(address("127.0.0.1"));
}
```

```text
['127.0.0.1', 'b.txt']
```

**In module code, an import binds the module's `glob` of the name it gives**, where it runs, as
Python's import at a module's top binds the module's name: under a `try` that falls back where a
module is not installed, or under an `if`. A name the module declares no `glob` of stays the
code's own. Natively the `glob` and the import are two declarations of one name, E2036.

<!-- example: not checked: runs in a cpython space -->
```jac
glob json: any,
     fast: any;

with entry {
    import json;
    try {
        import from not_installed_anywhere { loads as fast }
    } except ImportError {
        fast = None;
    }
}

def dumped -> any {
    return json.dumps([1, fast]);
}

with entry {
    print(dumped());
}
```

```text
[1, null]
```

## Properties

A field with a `getter` (and a `setter`) is Python's own property in a cpython space: `@property`
with the field's annotation as its result's and the field's doc string as its `__doc__`, and
`@x.setter` taking the setter's annotated value. Read off the class, `C.x` is the `property`
object, as Python's is.

In a Python class you can write the receiver explicitly to keep its name, annotation or
positional-only status. For example, `getter(me: "Box", /)` and
`setter(me: "Box", value: int)` bind the instance as `me`. Python exposes those signatures
on `Box.x.fget` and `Box.x.fset`. The property still takes no arguments on a read and one
value on a write. For Python accessors with defaults or variadic parameters, `neojac port`
keeps the decorated functions and their original signatures.

## A module's imported names

A module holds the names its imports and wires bind as its attributes, as Python's import binds
them in the module's namespace: with `import from os.path { basename }` and `import math;` in
`kit/shapes.jac`, `shapes.basename` and `shapes.math` are those objects, to Python reading the
module and to a Jac module that takes it whole, and `dir()` of the module lists them. `dir()`
lists what the module's source gives, its declarations and the names its imports bind, and none of
the names the emission needs to run it.

<!-- example: not checked: runs in a cpython space whose module kit/shapes.jac is wired as shapes, `kit.shapes as shapes ++> main;` -->
```jac
with entry {
    b = shapes.Box(w=2.0);
    b.area = 9.0;
    prop = shapes.Box.area;
    print(b.w, type(prop).__name__, prop.__doc__);
    print(shapes.basename("/a/b.txt"), shapes.math.pi > 3);
    print((shapes.log as any).__annotations__);
}
```

with `kit/shapes.jac` holding

<!-- example: not checked: the module kit/shapes.jac of the space above -->
```jac
import from os.path { basename }
import math;

obj Box {
    has w: float = 1.0;

    """The box's area."""
    has area: float {
        getter {
            return self.w * self.w;
        }
        setter(value: float) {
            self.w = math.sqrt(value);
        }
    }
}

def log(msg: str) -> None {
    print(basename(msg));
}
```

```text
3.0 property The box's area.
b.txt True
{'msg': <class 'str'>, 'return': None}
```

`-> None` is the function's annotation there, which no lint rule removes in a cpython space
([Lint](../toolchain/lint.md)).

A function or a class an import names is the importer's own binding, as Python's
`from m import f` is: the import binds it where it runs, and a bare `f` reads the importer's
global. A patch of the home module (`mock.patch.object(used_mod, "twice", zero)`, a `setattr`)
changes what `used_mod.twice` is and leaves the importer's `twice` the function it took, as in
Python. The binding is made as soon as the home module has made the name, so a class body, a base,
a decorator or a default of the importer reads it while the importer is made. A global an import
names stays one place, its module's: Jac lets a program write a global through the name an import
gives it, and every name of it sees the write.

A [ported Python module](../toolchain/port.md) keeps the Python binding rule for imported
globals. For example, after `from stock import table as prices`, mutating `stock.table`
in place also changes what `prices` sees. Replacing `stock.table` leaves `prices` pointing
to the previous object. Replacing the importer's `prices` changes what its functions read.
Reloading the importer takes the current `stock.table` again.

The same rule applies to a module alias. After `import stock as inventory`, assigning
a replacement to the importer's `inventory` changes which object its functions use for
`inventory.table`. A dotted import such as `import shop.stock` loads the submodule and
binds the package name `shop`.

Every module of the space has its `__spec__` and `__loader__`, the module the program starts with
too, so `importlib.reload(m)` runs a module's code again, and an importer's reload takes the
current value of each name it imports.

<!-- example: not checked: runs in a cpython space whose module kit/used.jac is wired as `kit.used ++> main { count, counted, twice }` and `kit.used as used_mod ++> main;` -->
```jac
import importlib;

def zero(n: int) -> int {
    return 0;
}

def bump {
    count = 7;
}

with entry {
    m: any = used_mod;
    setattr(m, "twice", zero);
    print(twice(3), used_mod.twice(3));
    bump();
    print(count, used_mod.count, counted());
    print(used_mod.__spec__.name, importlib.reload(used_mod) is used_mod, used_mod.twice(3));
}
```

with `kit/used.jac` holding

<!-- example: not checked: the module kit/used.jac of the space above -->
```jac
glob count: int = 0;

def twice(n: int) -> int {
    return n * 2;
}

def counted -> int {
    return count;
}
```

```text
6 0
7 7 7
kit.used True 6
```

A Jac module starts where Python would start it: in the order of the space's imports, and before
the code of a Python file that imports it runs, so a Jac module that imports `helper.py` starts
after the Jac modules `helper.py` imports. Its defs and classes are made where they stand in its
code, so a reload whose code raises keeps what was made before the raise, as Python's does.

For an entry such as `shop.use`, Python loads the package initializer
(`shop/__init__.py` or `shop/__init__.jac`) first. When the initializer imports
`shop.use`, a subsequent `import shop.use` sees the same module. Executing the
entry as `__main__` has its own namespace. If package initialization raises
before the child starts, a later import can retry.

A module loaded by its path under another name (`importlib.util.spec_from_file_location("used",
path)` of a module the space emitted) is a module of its own, as in Python: its code runs there,
the names its imports give are bound in it, and `sys.modules` holds it only where the loader puts
it.

A submodule read through its package (`kit_pkg.drawer`, where `kit_pkg` is a package of the
space and `drawer` a module in it) is Python's read of the package's attribute, so it is the
module object itself: `kit_pkg.drawer is drawer`.

## A class's statics through a subclass

A class is Python's own class object in a cpython space, so a static read or written through a
class's name is Python's attribute of that class: written through a subclass's name or through
`cls` in a `class def`, it is the subclass's own, and the base keeps its value. A `class def`
calls another through `cls`, which dispatches on the class `cls` is.

<!-- example: not checked: runs in a cpython space -->
```jac
obj Tallied {
    static has total: int = 0;
}

obj Retallied(Tallied) {
    class def setup -> int {
        cls.total = cls.base() + 1;
        return cls.total;
    }

    class def base -> int {
        return 10;
    }
}

with entry {
    print(Retallied.setup(), Retallied.total, Tallied.total);
    Retallied.total = 20;
    print(Retallied.total, Tallied.total);
}
```

```text
11 11 0
20 0
```

Natively a static is one value, the declaring class's, shared by every subclass
([Static fields](../language/fields.md#static-fields)): `Retallied.total = 20` is E1640, a write
the program says through `Tallied.total`, and a write or a class-method call through `cls` is
E1030.

## A module's `__file__`

In a cpython space a module's `__file__` is its Jac source's whole path, as natively
([Modules](../language/modules.md#module-variables)): `os.path.basename(__file__)` is `main.jac`,
and a module that finds its files beside itself (`os.path.dirname(__file__)`) finds them there.

## Generators and `raise`

- **A function whose result is `any` and that yields is a generator**, as a Python `def` is: a
  function ported with `-> Generator[Session]` is one.
- **`raise` takes any object**, as Python's does: a Python exception class's instance
  (`raise HTTPException(status_code=404)`) is raised as it is, and an object that is no exception
  raises Python's `TypeError`.

## Template strings

In a cpython space, `import jaclang.templates as forms;` gives you CPython's
`Template` and `Interpolation` types. For example, the Python template
`t"Total {amount!r:>4}"` becomes
`forms.Template("Total ", forms.Interpolation(amount, "amount", "r", ">4"))`.
The interpolation keeps the value and the Python spelling of the expression separately.
A consumer decides how to format the value.

When you build a wheel, neojac includes the Jac runtime modules your code imports.
Their Python names are private to the distribution. Import them by their Jac names
in the source.

## Other forms Python reads as it runs

- **`super()` in a `class def` of a class Python makes** is Python's: it reaches the base's
  classmethod, as `super().fromkeys(...)` does in Python.
- **`def __exit__(self, *args, **kwargs)`** is a context manager's exit, as Python takes it, with
  `*args` given the exception's type, value and traceback.
- **`hasattr`, `getattr` with a default and `delattr` of an attribute a class Python makes does
  not declare** are asked of the object as the program runs: one its base or its `__init__` gives
  it is found, and `delattr` of one is Python's own.
- **A field a Jac class declares always exists in a cpython space too.** `delattr` of one by a
  name given as the program runs raises `AttributeError`, as native code does
  (`'Point' object has no attribute 'x'`), and by its literal name, or `del o.x`, is E0083
  ([Variables](../language/variables.md)). Any other attribute is deleted as Python deletes it.
- **A name only another target's `comptime if` arm declares** (`GetProcessHeap` under an arm
  for Windows) is Python's lookup where it is read: a `NameError` where it runs on a target that
  declares none, as Python's is where the source's `if WINDOWS:` did not run.

## What is rejected

| Code | Condition |
|---|---|
| E2241 | `@builtins.staticmethod` or `@builtins.classmethod` on a method that is not a `static def` or a `class def` |
| E5173 | An import in a code body of what Python cannot load as it runs |
| E5174 | Outside a cpython space: a class or function decorated by a Python callable |
| E5175 | Outside a cpython space: an `if` among a class's members that is not `comptime` |
| E5220 | Outside a cpython space: a `try` among a class's members |
| E5176 | Outside a cpython space: a class in a code body |
| E5177 | On a JavaScript host a method or field of a local class captures a name of the enclosing body |
| E0077 | A member declared in two arms of a class body's `if` or `try`, but a static of one annotation |
