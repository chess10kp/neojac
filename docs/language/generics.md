---
description: Type parameters on functions and methods: what a call infers, type parameter packs, what a type parameter provides under its bound, generic methods, and what is rejected.
keywords: generics, generic, generic function, generic method, type parameter, type argument, type arguments, bound, type parameter pack, variadic
grammar: type_params, type_param
---
# Generics

A function or method with type parameters in brackets after its name is
generic: `def first[T](xs: list[T]) -> T`. A type parameter stands for a type
that each use gives, written or found from the arguments. Generic code is
checked once, where it is declared, against what its parameters' bounds
provide. The same brackets hold compile-time value parameters
(`[comptime N: int]`), described on
[Compile-time parameters](comptime-parameters.md) (`neojac docs value
parameter`), and give classes type parameters, described on
[Generic classes](generics-classes.md) (`neojac docs generic class`).

## Syntax

```ebnf
type_params ::= type_param ("," type_param)* ","?

type_param ::= (("*" | "**") NAME | "comptime"? NAME (":" pipe)?) ("=" pipe)?
```

The brackets go after the name of a function, a method, an archetype or a
type alias:

| Declaration | Example |
|---|---|
| Function | `def pair[K, V](k: K, v: V) -> tuple[K, V] {` |
| Method | `def pick[T](xs: list[T]) -> T {` in an archetype |
| Archetype | `obj Box[T] {`, `struct Duo[T] {`; see [Generic classes](generics-classes.md) |
| Value parameter | `def scaled[comptime N: int](x: int) -> int {`; see [Compile-time parameters](comptime-parameters.md) |

A type parameter is one of:

| Form | Is |
|---|---|
| `T` | A type parameter, any type |
| `T: Named` | A type parameter bounded by the class `Named` |
| `T: Shape`, `T: Shape & Named` | A type parameter bounded by one or several [interfaces](interfaces.md) (several joined by `&`) |
| `G: Labeller[Node=N]` | A type parameter bounded by an interface whose type member is the type named, here another type parameter; see [Interfaces](interfaces.md#a-bound-that-names-type-members) |
| `*Ts` | A [type parameter pack](#type-parameter-packs): the types of a function's `*` parameter, one for each argument a call gives it |

A type parameter is compile-time already, so the word `comptime` marks only
value parameters: before a type parameter it is E1479 (see
[Compile-time parameters](comptime-parameters.md)). A type parameter may
have a default (`[T, U = list[T]]`), which may name the parameters before it:
a class's is the argument a use leaves out
([Generic classes](generics-classes.md#defaults)), a function's the type a
call neither writes nor finds ([below](#generic-functions)). A
[`where` clause](interfaces-where.md) after the signature states a condition
the parameters must meet at each use.

## Generic functions

```jac
def first[T](xs: list[T]) -> T {
    return xs[0];
}

def pair[K, V](k: K, v: V) -> tuple[K, V] {
    return (k, v);
}

def empty[T] -> list[T] {
    return [];
}

with entry {
    n = first([3, 4]) + 1;
    s = first(["a", "b"]).upper();
    print(n, s, first[float]([2]), pair("k", 2.5));
    names = empty[str]();
    names.append("x");
    print(names);
}
```

```output
4 A 2.0 ('k', 2.5)
['x']
```

- **A call finds its type arguments from its arguments' types.**
  `first([3, 4])` is a call with `T` as `int`, so its result is an `int`
  and `+ 1` is checked as an int's.
  A parameter of type `Box[T] | None` infers `T` as `int` from an argument
  of type `Box[int] | None`, even when that argument comes directly from
  another generic call. The inference uses the type of the expression, so
  it works when the value happens to be `None`.
- **A result that is a union naming `T` is that union of the call's `T`**:
  `def mid[T](xs: list[T]) -> T | float` gives an `int | float` of ints. A
  type named twice is named once, so of floats its result is a `float`.
- **A `T` that is itself a union is spread into a union that names it.**
  With `T` as `int | None`, a parameter typed `T | Unset` is an
  `int | None | Unset`, and takes `None`. So a class whose parameter has a
  sentinel default takes an optional type: `ContextVar[Scope | None]("scope",
  default=None)`.
- **A call may write them**: `first[float]([2])`. Written arguments are the
  leading ones, in order (`f[int, 4]`); the rest are found from the
  arguments or take their defaults.
- **Only the arguments are used.** A type parameter that no argument fixes
  must be written (`empty[str]()`); it is not found from the type the result
  is assigned to (E1194).
- **Or it takes its default.** A type parameter with a default that a call
  neither writes nor finds from its arguments is its default, made with the
  types the call gives the parameters before it: `batches(2)` below is a
  `list[list[int]]`. One that names itself or a parameter after it is E1254;
  one with no default after one with a default is E1255.

```jac
def batches[T, B = list[T]](x: T) -> list[B] {
    return [];
}

with entry {
    held = batches(2);
    held.append([2, 3]);
    words = batches[str, set[str]]("a");
    words.append({"b"});
    print(held, words);
}
```

```output
[[2, 3]] [{'b'}]
```
- **The first argument that gives a parameter a type fixes it**, and the
  later ones must convert to that type. For `def both[T](a: T, b: T)`,
  `both(2.5, 1)` is a call with `T` as `float` (`[2.5, 1.0]`), while
  `both(1, 2.5)` and `both(1, "x")` are E1053: `T` is not widened to a
  union.
- **Through an `Iterable[T]` parameter, `T` is what iterating the argument
  gives**: a list's items, a dict's keys, a range's or a generator's values,
  a str's characters, and a tuple's items where they share a type (`any`
  where they do not). An `Iterable`'s elements are only read, so a `T` that
  so far only `Iterable` arguments have given becomes `any` when another
  argument gives it another type, instead of E1053.
- **A type parameter may type a `*` parameter** (`*parts: list[T]`), with
  keyword-only parameters after it, and a call may spread into it.

```jac
def gathered[T, C: Iterable[T]](src: C) -> list[T] {
    return [x for x in src];
}

def running[T](src: Iterable[T], first: T) -> list[T] {
    return [first] + [v for v in src];
}

def joined[T](*parts: list[T], sep: str = ",") -> str {
    return sep.join([str(x) for p in parts for x in p]);
}

with entry {
    print(gathered({"k": 1}), gathered(range(3)), gathered("ab"), gathered((1, "x")));
    print(running([1, 2], 0.5), running(["a"], 1));
    rows = [[1, 2], [3]];
    print(joined(*rows), joined([0], *rows, sep=""));
}
```

```output
['k'] [0, 1, 2] ['a', 'b'] [1, 'x']
[0.5, 1, 2] [1, 'a']
1,2,3 0123
```

`running([1, 2], 0.5)` is a call with `T` as `any`: its `int`s stay `int`s.

### Immutable type arguments

A generic function can take an [immutable](ownership.md) type argument.
For example, `keep[imm Buffer]` accepts a frozen buffer and returns it
with the same guarantee. A writable alias to the input prevents freezing
it (E1311). Mutating the result is E1309.

```jac
obj Buffer {
    has n: int;
}

def keep[T](value: T) -> T {
    return value;
}

with entry {
    row: imm Buffer = Buffer(42);
    assert keep[imm Buffer](row) is row;
}
```

A class bound checks the underlying type. Defaults can also carry the
qualifier. In `[T, Item = imm T, Saved = Item]`, choosing `Buffer` for
`T` makes both remaining arguments `imm Buffer` by default. An alias
such as `type Stored[T] = Box[T];` passes the qualifier on to the class.

## Type parameter packs

In native Jac, a type parameter written `*Ts` is a pack: it stands for the types of every
argument a call gives the function's `*` parameter, each its own, so the `*`
parameter is written `*args: *Ts`. Each call is compiled for its
arguments' types, as a call of any generic function is for its type
arguments, and `args` is the tuple of them: `len(args)` is a number the
call fixes, a loop over it sees each value as it is, and a call spreads it
(`*args`) to give another function those same arguments, with their types.

```jac
import from c {
    def snprintf(buf: bytearray, n: int, fmt: ptr[i8], *args: VaList) -> i32;
}

def described[*Ts](head: str, *args: *Ts, sep: str = ",") -> str {
    return head + str(len(args)) + sep + sep.join([str(x) for x in args]);
}

def forwarded[*Ts](*args: *Ts) -> str {
    return described("f", *args, sep="+");
}

def formatted[*Ts](fmt: ptr[i8], *args: *Ts) -> str {
    buf = bytearray(64);
    n = snprintf(buf, len(buf), fmt, *args);
    return buf[:n].decode();
}

with entry {
    print(described("n", 1, "a", 2.5));
    print(forwarded(True, None));
    print(described("t", *(1, "b")));
    print(formatted(ptr[i8]("%d of %s"), i32(7), ptr[i8]("seven")));
}
```

```output
n3,1,a,2.5
f2+True+None
t2,1,b
7 of seven
```

`formatted` passes its arguments to C's `snprintf` with the types its
caller gave them, an `i32` as C's `int` and a `ptr[i8]` as a `char *`,
which is what C's `...` takes: a C function that takes `...` is ported as
such a function ([Porting C](../interop/port-c.md)).

- **A pack is a function's or a method's**, one at most, and it types its
  `*` parameter and nothing else: a class or a type alias with one, a
  second pack, a pack no `*` parameter is typed by, and `Ts` written
  anywhere but `*args: *Ts` are E1615. A `*` parameter typed `*U` where `U`
  is no pack of the function is E1616.
- **Its types are given by the call's arguments, one by one.** A call that
  writes type arguments (`count[int](1)`) is E1617. A spread of a tuple
  gives one argument for each of its items; a spread of a list, whose length
  the call does not know where it is compiled, is E1618.
- Parameters after the `*` parameter are keyword-only, as for any `*`
  parameter (`sep` above).

### Type parameters in a cpython space

Python creates the type parameters of an ordinary generic function or class
when it creates the declaration. Its `__type_params__` tuple holds those
same objects across calls. For example, `def token[T]() -> any { return T; }`
returns the first item of `token.__type_params__` even though the call has
no argument from which to infer `T`.

- `def collect[**P](*args as tuple: P.args, **kw: P.kwargs)` declares a
  Python parameter specification. Both annotations refer to the same `P`.
- `class Shape[*Axes]` declares a Python type variable tuple. A use such
  as `Shape[int, str]` supplies two types.
- `def pack[*Ts](*values as tuple: *Ts)` keeps the unpacked annotation
  and receives the values as a tuple. See [parameters](functions.md#parameters).

## What a type parameter provides

The body is checked once, where it is declared, with each type parameter
standing for any type its bound admits. It may do with a `T` only what that
bound provides. (A body that uses `T` as a value, `T(x)` or `fields(T)`, is
also checked for each type: see
[How generic code is compiled](generics-compiling.md).)

| Parameter | Provides |
|---|---|
| `T`, unbounded | What every value has: being held, passed, returned, converted to `any`, compared with `==` and `is`, printed, hashed |
| `T: Named`, a class | That, and the class's fields and methods, called as the value's own class overrides them; a `T` converts to `Named` |
| `T: Shape`, an interface | That, and what the interface requires; see [Interfaces](interfaces.md) |
| `G: Labeller[Node=N]` | That, with `G.Node` the type `N` is: a call that gives no `N` finds it from `G` |
| `F: Callable[[], any]` | Calling it with that signature |

- **A use the bound does not provide is an error in the body** (E1110,
  E1030, ...), never an error for one type at one call. In a body bounded by
  interfaces, E1284 at the declaration names the bounds as well.
- **A type that does not fit a bound is an error at the call**: E1053 for a
  class bound, E1283 for an interface.
- **A `T` converts to no other type by itself.** `x as int` asserts the
  type, checked when the code runs (`TypeError` otherwise), and an
  `isinstance(x, int)` test narrows `x` to `int` inside its branch.
  `isinstance` asks the value's type as the program runs: `True` is a
  `bool` before it is an `int`, and a `T` that is `any` answers with the
  type of the value it holds.
- **A function taken as a value** is best given a parameter bounded by the
  signature it fits (`F: Callable[[], any]`): `F` is the function's own
  type, so what calling it gives keeps its type (a `str` for a `def f ->
  str`, where through a `Callable[[], any]` it is an `any`). The function
  stays itself either way: `f is g` holds for what was given.

```jac
obj Named {
    has label: str = "?";

    def tag -> str {
        return "<" + self.label + ">";
    }
}

obj Item(Named) {
    has qty: int = 1;

    override def tag -> str {
        return "[" + self.label + "]";
    }
}

def same[T](a: T, b: T) -> str {
    held: any = a;
    return f"{a} {a == b} {a is b} {len({a, b})} {held}";
}

def tags[T: Named](xs: list[T]) -> list[str] {
    return [x.tag() for x in xs];
}

def widest[T: Named](xs: list[T]) -> Named {
    best: Named = xs[0];
    for x in xs {
        if len(x.label) > len(best.label) {
            best = x;
        }
    }
    return best;
}

def as_int[T](x: T) -> int {
    if isinstance(x, int) {
        return x + 1;
    }
    return x as int;
}

def run_twice[F: Callable[[], any]](f: F) -> F {
    f();
    f();
    return f;
}

def hello {
    print("hello");
}

with entry {
    print(same(1, 1), "|", same("a", "b"));
    items = [Item(label="ab"), Item(label="abc", qty=3)];
    print(tags(items), tags([Named()]), widest(items));
    print(as_int(4));
    try {
        as_int("four");
    } except TypeError as e {
        print("TypeError:", e);
    }
    print(run_twice(hello) is hello);
}
```

```output
1 True True 1 1 | a False False 2 a
['[ab]', '[abc]'] ['<?>'] Item(label='abc', qty=3)
5
TypeError: expected int, found str
hello
hello
True
```

A closure or a nested `def` inside a generic function may use the
function's type parameters, as `both` does in `twice` below, and keeps the
`T`s it holds. A local of type `T` may be declared without a value
(`last: T;`) and assigned later, and a generic generator
(`def repeated[T](v: T, n: int) -> Iterator[T]`) yields `T`s.

## Generic methods

A method may have bracket parameters of its own, in any class: type
parameters, or [value parameters](comptime-parameters.md)
(`def sized[comptime K: int](x: int) -> int`). Each call finds them from its
arguments or writes them.

```jac
obj Rack {
    has size: int = 0;

    def pick[T](xs: list[T]) -> T {
        return xs[self.size];
    }

    def pair[K, V](k: K, v: V) -> tuple[K, V] {
        return (k, v);
    }
}

obj TopRack(Rack) {
    override def pick[T](xs: list[T]) -> T {
        return xs[-1];
    }
}

def twice[T](x: T) -> list[T] {
    def both(v: T) -> list[T] {
        return [v, v];
    }
    return both(x);
}

def adder[T: Number](k: T) -> Callable[[T], T] {
    return lambda (v: T) -> T { return v + k; };
}

with entry {
    racks: list[Rack] = [Rack(size=1), TopRack()];
    print([r.pick([7, 8, 9]) for r in racks], Rack().pick(["a"]));
    print(twice("w"), adder(2)(5), adder(0.5)(1.0));
    print(Rack().pair("k", 2), Rack().pair[str, float]("k", 2));
}
```

```output
[8, 9] a
['w', 'w'] 7 1.5
('k', 2) ('k', 2.0)
```

- **A call may write a method's type arguments**, after its name, as a
  function's call does: `r.pair[str, float]("k", 2)` is the instance
  `pair[str, float]`, its arguments checked and converted to it. It holds for
  a method of a generic class, a static method (`Shelf.made[str]("z")`) and an
  override called virtually, on every host. Too many type arguments is E1164,
  type arguments for a method that has none E1040, and a call through `super`
  that writes them E5090. Where the receiver's member is no method with type
  parameters, `x.m[0](a)` indexes the member and calls the item.

- **A method with unbounded or class-bounded type parameters overrides and
  is overridden as any method is**, and is dispatched on the object's class.
  An override has the same number of type parameters (E2195).
- **A method whose type parameters are copied for each type (see
  [How generic code is compiled](generics-compiling.md)), or that
  has value parameters, is compiled for each call** and called as the
  receiver's type finds it, so it neither overrides a method nor is
  overridden: a subclass declaring one of the same name is E5090.

A generic function or method is not a value: `f = first` and `f =
Rack().pick` are E5090. Call it, or wrap the call in a lambda of the types
you want.

## What is rejected

| Code | When |
|---|---|
| E1194 | A type parameter no argument fixes, and the call does not write |
| E1053 | One type parameter given two types by one call; a type argument outside a class bound |
| E1283 | A type argument that does not conform to an interface bound |
| E1110, E1030, ... | A body uses what its parameters' bounds do not provide |
| E1284 | The same, in a body bounded by interfaces, reported at the declaration |
| E2195 | An override with another number of type parameters |
| E1164, E1040 | A call that writes more type arguments than the method has; one that writes them for a method with none |
| E1615, E1616 | A type parameter pack where a pack cannot be, and a `*` parameter typed by no pack of its function |
| E1617, E1618 | A call of a function with a pack that writes type arguments, or spreads a list into the pack |
| E1254, E1255 | A type parameter's default that names itself or a parameter after it; a parameter with no default after one with a default |
| E5090 | A generic function or method as a value; an override among methods compiled for each call |

```jac
# expect: E1110 x2, E1030, E1284, E1194, E1053 x2, E1283, E5090
obj Plain {
    has n: int = 0;
}

obj Base {
    has b: int = 0;
}

def none_of[T](n: int) -> list[T] {
    return [];
}

def least[T: Ordered](a: T, b: T) -> T {
    return a if a < b else b;
}

def sum2[T: Ordered](a: T, b: T) -> T {
    return a + b;
}

def both[T](a: T, b: T) -> list[T] {
    return [a, b];
}

def plus_one[T](x: T) -> T {
    return x + 1;
}

def named[T](x: T) -> str {
    return x.name;
}

def who[T: Base](a: T) -> int {
    return a.b;
}

with entry {
    print(none_of(3));
    print(both(1, "x"));
    print(least(Plain(), Plain()));
    who(3);
    f = least;
}
```

```jac
# expect: E1254, E1255
def later[T = list[U], U = int](x: U) -> T | None {
    return None;
}

def gap[T = int, U](x: U) -> T | None {
    return None;
}
```

```jac
# expect: E2195, E5090
obj Base {
    def wrap[T](x: T) -> list[T] {
        return [x];
    }

    def low[T: Ordered](x: T) -> T {
        return x;
    }
}

obj Sub(Base) {
    override def wrap(x: int) -> list[int] {
        return [x, x];
    }

    def low[T: Ordered](x: T) -> T {
        return x;
    }
}
```

## Differences from Python and from the reference design

- A native Jac function checks its body against the declared bounds and
  checks each call against the parameters. A call can supply type arguments
  explicitly, as in `first[int](xs)`. It must supply any parameter that
  has no default and cannot be inferred.
- An ordinary Python function exposes its type parameters at runtime.
  A Python call such as `first(xs)` leaves the declaration intact.
- **In the reference design a call cannot write its type arguments** (`first[int](xs)` fails
  as it runs); here it may.

## See also

- [Generic classes](generics-classes.md): `obj Box[T]` and generic bases.
- [Compile-time parameters](comptime-parameters.md): value parameters
  (`[comptime N: int]`).
- [Interfaces](interfaces.md): bounds by interfaces and `dyn`;
  [Builtin interfaces](interfaces-builtin.md): `Ordered` and `Number`;
  [Where clauses](interfaces-where.md).
- [Compile-time evaluation](compile-time.md): `comptime if`, `comptime for`
  and compile-time values.
- [How generic code is compiled](generics-compiling.md): shared code and
  copies, and using a type parameter as a value (`T(x)`, `fields(T)`).
- [Reflection](reflection.md): a type parameter's fields and kind at
  compile time.
- [Inheritance](inheritance.md): bases, overriding and dispatch.
