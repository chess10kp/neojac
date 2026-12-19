---
description: Interfaces (an obj of abstract methods and compile-time members), how a class conforms to one, and an interface used as a type parameter's bound and as a dyn reference.
keywords: interface, interfaces, conformance, conform, dyn, associated member
grammar: dyn_type
---
# Interfaces

An interface says what a type must provide: methods with no body and
compile-time members with no value. A class conforms to an interface by
listing it among its bases and giving everything it requires, or a type
conforms by an `impl` written apart from it, and the compiler checks that it
does. An interface is used in two ways: as the
bound of a type parameter (`[T: Shape]`), where each call is compiled for
the class it is given, and as `dyn Shape`, a reference to a value of any
conforming class, dispatched as the program runs.

Four interfaces of builtin values, `Ordered`, `Number`, `Int` and `Float`,
are described in [Builtin interfaces](interfaces-builtin.md), and the
compile-time conditions a generic declaration may state in
[Where clauses](interfaces-where.md).

## Syntax

An interface is an ordinary `obj` declaration (see
[Archetypes](archetypes.md)). The production this page adds is the type of a
reference to any conforming class:

```ebnf
dyn_type ::= "dyn" await_expr ("&" await_expr)*
```

`dyn` comes before a type's name, and is a word only there: elsewhere it is
an ordinary name (`dyn = 3;` is an assignment).

## What makes an interface

An `obj` is an interface when it has at least one required member:

- an abstract method, `def area -> float abst;` (see [Methods](methods.md)),
- an abstract static function, `static def zero -> Self abst;`
  ([below](#static-functions)), or
- a compile-time member with no value, `comptime BYTES: int;`,

and no fields, no bases but other interfaces, no `init` or `postinit`, no
static method with a body and no ability. Its other methods, those with a body, are its
[defaults](#defaults). Anything else is an ordinary class: an `obj` with
abstract methods and a field, for example, which the compiler does not check
its subclasses against.

A `class` is Python's class: it is an interface only when every member is
required. A `class` with abstract methods and some methods given is an
abstract base class, as in Python: a subclass may leave an abstract method
out, and is then abstract itself.

An interface has no instances: `Shape()` is E1280.

## Conforming

A class conforms by listing the interface among its bases. It must then
give every method the interface requires, with the same parameter names and
types and a return type that is the same or a subclass of it. `Self` in an
interface stands for the conforming class itself, so `-> Self` is satisfied
by `-> Self` or by the class's own name. A method a base class gives counts,
and is checked the same way.

In a static requirement, `Self` can also appear inside a parameter or
return type. If `Shape` implements `Factory[int]`, a requirement returning
`tuple[Self, T]` promises `tuple[Shape, int]`. Naming the interface explicitly
as `tuple[Factory[T], T]` keeps the first item an interface type.

A method left out is E1281, and one given with other parameters or another
return type is E1282, both reported at the class. A class may conform to
several interfaces, and an interface may extend others: a class conforming to
it must give what all of them require.

```jac
obj Shape {
    def area -> float abst;
    def scale(k: float) -> Self abst;
}

obj Named {
    def label -> str abst;
}

obj Rect(Shape, Named) {
    has w: float,
        h: float;

    def area -> float {
        return self.w * self.h;
    }

    def scale(k: float) -> Self {
        return Rect(w=self.w * k, h=self.h * k);
    }

    def label -> str {
        return f"rect {self.w}x{self.h}";
    }
}

obj Tri(Shape) {
    has b: float,
        h: float;

    def area -> float {
        return self.b * self.h / 2.0;
    }

    def scale(k: float) -> Tri {
        return Tri(b=self.b * k, h=self.h * k);
    }
}

def total[T: Shape](xs: list[T]) -> float {
    t = 0.0;
    for x in xs {
        t += x.area();
    }
    return t;
}

def grown[T: Shape](x: T) -> T {
    return x.scale(2.0);
}

def described[T: Shape & Named](x: T) -> str {
    return f"{x.label()}: {x.area()}";
}

with entry {
    print(total([Rect(w=1.5, h=2.0), Rect(w=0.5, h=4.0)]), total([Tri(b=3.0, h=1.0)]));
    print(grown(Tri(b=1.0, h=1.0)), described(Rect(w=2.0, h=0.25)));
}
```

```output
5.0 1.5
Tri(b=2.0, h=2.0) rect 2.0x0.25: 0.5
```

### Defaults

An interface's method with a body is a default: a conformer that gives no
method of that name takes it. A default is checked once, where the
interface is declared, with `self` and `Self` having what the interface and
the interfaces it extends give, and an error in it is reported there. It is
compiled for each conformer that takes it, so its calls are the conformer's
own. A conformer may give its own method in a default's place, in its body
or in an [impl](#conforming-apart-from-the-type), and reach the default by
`super`; a subclass of a conformer takes what its base took. A default is
reached as any method is: `x.told()`, through a bound, through `dyn`, and as
`Measured.told(x)`.

```jac
obj Measured {
    def size -> int abst;

    def twice -> int {
        return self.size() * 2;
    }

    def told -> str {
        return f"{self.twice()} of {self.size()}";
    }
}

obj Lot(Measured) {
    has n: int = 3;

    def size -> int {
        return self.n;
    }
}

obj Pinned(Measured) {
    def size -> int {
        return 5;
    }

    def told -> str {
        return "pinned " + super.told();
    }
}

struct Steps {
    has k: int = 2;
}

impl Steps(Measured) {
    def size -> int {
        return self.k;
    }
}

def doubled[T: Measured](x: T) -> int {
    return x.twice();
}

with entry {
    print(Lot().told(), Pinned().told(), Steps(k=4).told(), doubled(Steps()));
    each: list[dyn Measured] = [Lot(), Pinned(), Steps()];
    print([m.twice() for m in each], Measured.told(Steps(k=1)));
}
```

```output
6 of 3 pinned 10 of 5 8 of 4 4
[6, 10, 4] 2 of 1
```

A conformer that leaves out a method with no default is E1281, as before.

### Static functions

An interface may require a static function, `static def zero -> Self abst;`:
one that takes no `self`, which each conformer gives, static too, in its
body or in its [impl](#conforming-apart-from-the-type). It is called through
a type, as a [compile-time member](#compile-time-members) is read through
one: `T.zero()` where `T` is bounded by the interface, `Self.zero()` in the
interface's default, `Weight.zero()` through the conformer's name, and
`int.zero()` for a builtin type that conforms. A `dyn` holds a value and no
type to call it through, so `d.zero()` of a `dyn Zeroed` is E1188, as is
`Zeroed.zero()` through the interface itself; and a `dyn` of an interface
that requires static functions alone has nothing to call (E1189).

```jac
obj Zeroed {
    static def zero -> Self abst;
    def plus(o: Self) -> Self abst;

    def plus_zero -> Self {
        return self.plus(Self.zero());
    }
}

struct Weight(Zeroed) {
    has g: float = 0.0;

    static def zero -> Self {
        return Weight(g=0.5);
    }

    def plus(o: Self) -> Self {
        return Weight(g=self.g + o.g);
    }
}

impl str(Zeroed) {
    static def zero -> Self {
        return "0";
    }

    def plus(o: Self) -> Self {
        return self + o;
    }
}

def total[T: Zeroed](xs: list[T]) -> T {
    out = T.zero();
    for x in xs {
        out = out.plus(x);
    }
    return out;
}

with entry {
    print(total([Weight(g=1.0), Weight(g=2.0)]).g, total(["a", "b"]));
    print(Weight(g=1.0).plus_zero().g, "x".plus_zero(), Weight.zero().g, str.zero());
}
```

```output
3.5 0ab
1.5 x0 0.5 0
```

## Conforming apart from the type

`impl Type(Interface) { ... }` says that `Type` conforms to `Interface`, and
gives in its body the methods and compile-time members the interface requires
and the type does not have already. `Type` is a class, a struct, an enum or a
sum of the program, a generic one too (see [Generic types](#generic-types)), or
a builtin value type (see [Builtin types](#builtin-types)); the impl names one
interface, and several interfaces are several impls. It conforms the type exactly as listing the interface among its
bases would, and its conformance is checked the same way, the errors reported
at the impl (E1281, E1282).

```jac
obj Shown {
    def show -> str abst;
}

struct Meters {
    has v: float = 0.0;
}

impl Meters(Shown) {
    def show -> str {
        return f"{self.v} m";
    }
}

enum Coin {
    Heads,
    Tails(n: int),
}

impl Coin(Shown) {
    def show -> str {
        match self {
            case Coin.Heads:
                return "heads";
            case Coin.Tails(n):
                return f"tails {n}";
        }
    }
}

obj Source {
    comptime Item: type;
    def next -> Self.Item | None abst;
}

obj Countdown {
    has n: int = 3;
}

impl Countdown(Source) {
    comptime Item: type = int;

    def next -> int | None {
        self.n -= 1;
        return self.n if self.n >= 0 else None;
    }
}

def line[T: Shown](x: T) -> str {
    return x.show();
}

def drain[S: Source](s: S) -> list[S.Item] {
    out: list[S.Item] = [];
    got = s.next();
    while got is not None {
        out.append(got);
        got = s.next();
    }
    return out;
}

with entry {
    m = Meters(v=2.5);
    seen: list[dyn Shown] = [m, Coin.Tails(3)];
    print(line(m), line(Coin.Heads), m.show(), Shown.show(Coin.Tails(1)));
    print([x.show() for x in seen], drain(Countdown()));
}
```

```output
2.5 m heads 2.5 m tails 1
['2.5 m', 'tails 3'] [2, 1, 0]
```

- **Where it stands.** An impl that conforms a type stands in the module that
  declares the type or the interface. For a concrete class and an interface
  with one concrete class argument, the module that declares the argument
  may also provide the impl. For example, the module that declares `Span`
  can supply `impl Source(Into[Span])`. A type alias for a closed class
  identifies that same class and confers no ownership. Annexes belong to
  their module (see [Impl blocks](impl.md)). An unrelated module gets E2108.
  Each combination of a type, an interface and its arguments has at most
  one conformance (E2109).
- **Its methods belong to the conformance.** Through a bound (`[T: Shown]`)
  and through `dyn Shown` the conformance's methods run, and so they do when
  called by the interface's name, `Shown.show(x)`, which is never ambiguous.
  A method the impl does not give is the type's own, which must then have the
  interface's signature.
- **Through a bound means through a value whose declared type is the
  parameter.** In `def line[T: Shown](x: T)`, `x.show()` and `xs[0].show()` of
  an `xs: list[T]` go through the bound in every copy, and a value of the same
  type the body makes for itself (`g = Meters(); g.show()`) calls what
  `x.show()` of that type calls anywhere else. Which calls go through the
  bound is decided where the declaration is checked.
- **Called on a value, `x.show()`,** a method the type itself declares runs.
  Where the type has none, the method of the one conformance that gives it
  runs, among those the calling module sees: one standing in the type's
  module, or one standing in the interface's module where the calling module
  imports that one. Where several do, the call names the interface (E1186).
- **What it may hold.** Its body holds methods and compile-time members
  (E2112), each of them one the interface requires (E1187).
- A subclass of a class that conforms conforms too, as it would through a
  base.

A struct or a sum that conforms becomes a `dyn` as a copy in a box, as a
struct that lists the interface does. A plain enum's conformance gives a
bound, `x.show()` and `Shown.show(x)`; a `dyn` of one is not built yet
(E5090). A conformance of every type that meets a bound is not built either
(E5090).

### Generic types

A conformance of a generic type restates the type's parameters only to bound
them. `impl Pair(Shown) { ... }` conforms every instance of `Pair`, with the
type's parameters in scope in its body by their names, as they are in a
method's impl. `impl Duo[T: Shown](Shown) { ... }` conforms the instances whose
arguments meet the bounds, and its body may use what they provide.

```jac
obj Shown {
    def show -> str abst;
}

struct Meters {
    has v: float = 0.0;
}

impl Meters(Shown) {
    def show -> str {
        return f"{self.v} m";
    }
}

struct Pair[T] {
    has a: T,
        b: T;
}

impl Pair(Shown) {
    def show -> str {
        return f"({self.a}, {self.b})";
    }
}

struct Duo[T] {
    has a: T,
        b: T;
}

impl Duo[T: Shown](Shown) {
    def show -> str {
        return f"{self.a.show()} and {self.b.show()}";
    }
}

enum Maybe[T] {
    Some(v: T),
    Nothing,
}

impl Maybe(Shown) {
    def show -> str {
        match self {
            case Maybe.Some(v):
                return f"some {v}";
            case Maybe.Nothing:
                return "nothing";
        }
    }
}

def line[T: Shown](x: T) -> str {
    return x.show();
}

with entry {
    d = Duo(a=Meters(v=1.0), b=Meters(v=2.5));
    seen: list[dyn Shown] = [Pair(a=1, b=2), d, Maybe[str].Nothing];
    print(Pair(a="x", b="y").show(), line(d), Shown.show(Maybe.Some(3)));
    print([x.show() for x in seen]);
}
```

```output
(x, y) 1.0 m and 2.5 m some 3
['(1, 2)', '1.0 m and 2.5 m', 'nothing']
```

- **Every instance conforms by a copy of the conformance's methods for its
  arguments**, as it has a copy of its type's own methods, and is a `dyn` of
  the interface, a value of a bound, and called by the interface's name as any
  conforming type is. A generic class that one compiled class serves (see
  [Generic classes](generics-classes.md)) conforms as that class.
- **A bounded conformance is checked where it is declared**, against its
  bounds and those of the type's own parameters, as a bounded generic class is
  (E1284 at the impl); an instance whose arguments do not meet them does not
  conform, so `Duo(a=1, b=2)` has no `show` (E1030) and is no value of a bound
  `T: Shown` (E1283). A type that has a bounded conformance is copied for every
  argument it is given.
- **An interface bound can use the type's own parameters.** In
  `impl Crate[T: FirstItem[T]](FirstItem[T])`, the compiler checks the
  implementation with `first()` returning `T`. For `Crate[Count]` to
  conform, `Count` must provide `FirstItem[Count]`. A `first()` returning
  `int` through `FirstItem[int]` cannot satisfy that bound.
- **The impl restates every parameter, in order, by its own name**, and with
  nothing but a bound: `impl Duo[U: Shown](Shown)` is W3010. A list that bounds
  none (`impl Pair[T](Shown)`) says what `impl Pair(Shown)` says, W3057, and
  `neojac fmt --fix` leaves it out.

```jac
# expect: E1030, E1283
obj Shown {
    def show -> str abst;
}

struct Duo[T] {
    has a: T,
        b: T;
}

impl Duo[T: Shown](Shown) {
    def show -> str {
        return f"{self.a.show()} and {self.b.show()}";
    }
}

def line[T: Shown](x: T) -> str {
    return x.show();
}

with entry {
    n = Duo(a=1, b=2);
    print(n.show(), line(n));
}
```

### Builtin types

`int`, `float`, `str`, `bool`, `bytes` and the sized numbers (`i32`, `u8`,
`u128`, `f32`, ...) conform by an impl that stands in the interface's module,
the value the methods' `self` and `Self` the type.

```jac
obj Shown {
    def show -> str abst;
}

impl int(Shown) {
    def show -> str {
        return f"#{self}";
    }
}

impl str(Shown) {
    def show -> str {
        return self.upper();
    }
}

def line[T: Shown](x: T) -> str {
    return x.show();
}

with entry {
    n = 7;
    print(line(n), line("ab"), n.show(), Shown.show(5), [line(k) for k in [1, 2]]);
}
```

```output
#7 AB #7 #5 ['#1', '#2']
```

A builtin value conforms as a bound, as `x.show()` (where the type has no
method of that name and the calling module sees the conformance) and as
`Shown.show(x)`. A method the type has of its own, `str`'s `upper` for an
interface that requires `def upper -> str`, is the conformance's where the impl
gives none. A builtin value cannot be a `dyn` (E5090). A `dyn` dispatches on
the class of the object it holds.

The same rules for [compile-time members](#compile-time-members) apply to
builtin types. A conformance can supply a constant and a type. A generic
function can use both through its bound.

```jac
obj Packet {
    comptime WIDTH: int;
    comptime Row: type;
}

impl i32(Packet) {
    comptime WIDTH: int = 3;
    comptime Row: type = array[i32, 3];
}

def width[T: Packet](x: T) -> int {
    return T.WIDTH;
}

with entry {
    row: i32.Row = array[i32, 3](1, 2, 3);
    print(width(row[0]), i32.WIDTH, row[2]);
}
```

```output
3 3 3
```

## Generic interfaces, conformed to at an argument

An interface may have type parameters, and a type conforms to it at an
argument: `obj Meter(Convert[float])`, or apart from the type,
`impl Label(Convert[str]) { ... }`. The conformer takes the interface's
signatures with the argument in the parameter's place (`def convert ->
float`), and a default that names the parameter is compiled for the conformer
with the argument in its place. A bound names the argument it wants:
`[C: Convert[float]]`, or one another parameter gives, `[T, C: Convert[T]]`.

```jac
obj Convert[T] {
    def convert -> T abst;

    def both -> list[T] {
        return [self.convert(), self.convert()];
    }
}

obj Meter(Convert[float]) {
    has m: float = 1.5;

    def convert -> float {
        return self.m * 100.0;
    }
}

struct Label {
    has s: str = "x";
}

impl Label(Convert[str]) {
    def convert -> str {
        return self.s + "!";
    }
}

impl int(Convert[str]) {
    def convert -> str {
        return f"#{self}";
    }
}

def plus_one[C: Convert[float]](c: C) -> float {
    return c.convert() + 1.0;
}

def paired[T, C: Convert[T]](c: C, also: T) -> list[T] {
    return [c.convert(), also];
}

with entry {
    print(plus_one(Meter()), Meter().both(), Label(s="a").both());
    print(paired(Label(s="b"), "c"), paired(7, "x"), paired(Meter(), 2.5));
}
```

```output
151.0 [150.0, 150.0] ['a!', 'a!']
['b!', 'c'] ['#7', 'x'] [150.0, 2.5]
```

A concrete type can implement a static interface for a family of inputs.
In `impl Mark[T: Ordered](BuiltFrom[T])`, the argument to `make` determines
`T`. The result always has type `Mark`. A bound such as `BuiltFrom[int]`
selects this implementation because `int` satisfies `Ordered`.

```jac
obj BuiltFrom[A] {
    static def make(data: A) -> Self abst;
}

obj Mark {
    has text: str;
}

impl Mark[T: Ordered](BuiltFrom[T]) {
    static def make(data: T) -> Mark {
        return Mark(str(data));
    }
}

def number[C: BuiltFrom[int]] -> C {
    return C.make(42);
}

with entry {
    print(Mark.make("ready").text, number[Mark]().text);
}
```

```output
ready 42
```

Each input parameter must occur in an interface argument. The implementation
must provide its static methods directly. It cannot also define associated
members, inherit a default method or coexist with another implementation of
the same interface on that type.

- **A type conforms to a generic interface at several arguments, an impl for
  each** (`impl Span(Plus[Span])` beside `impl Span(Plus[float])`). An explicit
  call such as `Plus[u8].plus(s, 2)` selects the implementation for `u8`
  before checking the literal `2`. The same rule applies to `s.plus(2)` when
  the declared type of `s` is `T` with a bound `T: Plus[u8]`. The receiver
  must implement that instance. In a call without a specified instance,
  the arguments select the conformance whose parameters they
  match exactly, else the one they fit. Where they do not decide (the
  interface's parameter stands in the result alone, `def toward -> T`), the
  type the result is given to decides: an annotated binding, a `return` of a
  function whose result type is written, an argument of a typed parameter.
  Where nothing decides, the call is E1293, and the program writes it under a
  bound, which names the instance (`def toward_of[C: Toward[float]](c: C)`).
  The same conformance at the same argument twice is E2109. Not built yet: a
  further argument's impl of a type that conforms in its bases (E5090), an
  operator chosen so, `dyn` of each instance, a method read as a value, and a
  JS or a cpython space, where a class has one attribute of a name (E5090).
- **A subscript is a call of `__getitem__`, and a store through one of
  `__setitem__`**, so a type that conforms to an interface giving them at
  several arguments (`impl Ticket(Lookup[int])` beside
  `impl Ticket(Lookup[str])`) is subscripted by each: `t[2]` and `t['x']` take
  the conformance the key's type decides, as a call does, the key then given
  the type of that conformance's parameter, as a call's argument is (`s[1]` of
  a `Lookup[u64]` passes `u64(1)`), and `t[3] = "c"` the `__setitem__` the same
  way. A class's own `__getitem__` is found first.
  Where no key's type is in hand (a slice `t[a:b]`, `reversed(t)`,
  `t[k] += v`, `dict(t)`), the class's one conformance over an integer key is
  taken, where it has exactly one. A list's, a dict's and a str's subscripts
  are their own.
- **A generic interface whose parameter only a result names is chosen by the
  others**: `obj Index[K, V] { def __getitem__(index: K) -> &V abst; }` is
  conformed to once per key, `impl Thir(Index[ExprId, Expr])` beside
  `impl Thir(Index[BlockId, Block])`, and `thir[e]` takes the one whose `K` the
  key's type is. Two conformances with one `K` and two `V`s are chosen by what
  the result is given to, as above (E1293 where nothing decides).
- **A conformer at another argument than a bound's does not meet it** (E1283),
  and a method whose signature is not the interface's at the argument is
  E1282.
- A class, a struct, an `obj`, an enum, a sum and a builtin type conform so.
- **A `dyn` of a generic interface at an argument holds any conformer at that
  argument**, as a `dyn` of any interface does: a class, an `obj` or a struct
  that conforms in its bases or apart from its type, and a sum. A struct or a
  sum is held as a copy in a box. A call through it runs the conformer's
  method, typed at the argument as the conformer has it, so `both` of a
  `dyn Convert[float]` gives a `list[float]`. A conformer at another argument
  is no such `dyn` (E1001).
- A generic interface's static functions, type members and compile-time
  members are reached as any interface's: through a bound (`S.made()`,
  `S.SIZE` where `S: Supply[int]`) and through the conformer's name.

```jac
obj Convert[T] {
    def convert -> T abst;

    def both -> list[T] {
        return [self.convert(), self.convert()];
    }
}

obj Meter(Convert[float]) {
    has m: float = 1.5;

    def convert -> float {
        return self.m * 100.0;
    }
}

struct Gram(Convert[float]) {
    has g: float = 0.0;

    def convert -> float {
        return self.g / 1000.0;
    }
}

struct Label {
    has s: str = "x";
}

impl Label(Convert[str]) {
    def convert -> str {
        return self.s + "!";
    }
}

with entry {
    held: list[dyn Convert[float]] = [Meter(), Gram(g=2.0)];
    said: dyn Convert[str] = Label(s="a");
    print([h.both() for h in held], said.both());
}
```

```output
[[150.0, 150.0], [0.002, 0.002]] ['a!', 'a!']
```

At several arguments, each call takes the conformance its arguments or its
written result decide, and a bound names one:

```jac
obj Plus[R] {
    def plus(o: R) -> Self abst;
}

obj Toward[T] {
    def toward -> T abst;
}

struct Span {
    has v: float = 0.0;
}

impl Span(Plus[Span]) {
    def plus(o: Span) -> Span {
        return Span(v=self.v + o.v);
    }
}

impl Span(Plus[float]) {
    def plus(o: float) -> Span {
        return Span(v=self.v + o);
    }
}

impl Span(Toward[float]) {
    def toward -> float {
        return self.v;
    }
}

impl Span(Toward[str]) {
    def toward -> str {
        return f"{self.v} m";
    }
}

def toward_of[C: Toward[float]](c: C) -> float {
    return c.toward();
}

with entry {
    s = Span(v=1.5);
    f: float = s.toward();
    t: str = s.toward();
    print(s.plus(Span(v=2.0)).v, s.plus(0.5).v, f, t, toward_of(s));
}
```

```output
3.5 2.0 1.5 1.5 m 1.5
```

### A parameter's default, and `Self`

An interface's type parameter may have a default, and **`Self` as a default is
the conformer**: Rust's `PartialEq<Rhs = Self>` is `obj Alike[Rhs = Self]`. A
bare `Alike` among a type's bases, in an `impl`'s head or in a bound is
`Alike` with each parameter at its default, so a conformer `struct Spot(Alike)`
is `Spot(Alike[Spot])`, `impl int(Alike)` is `int(Alike[int])`, and a bound
`[T: Alike]` is `[T: Alike[T]]`. A default may name the parameters before it,
as a class's may; one that names no `Self` is the same type for every
conformer. Written arguments are taken first (`Gauge(Alike[float])`), and
`Self` written in a type's bases is that type there too.

```jac
obj Alike[Rhs = Self] {
    def alike(other: Rhs) -> bool abst;

    def differs(other: Rhs) -> bool {
        return not self.alike(other);
    }
}

struct Spot(Alike) {
    has x: int = 0;

    def alike(other: Spot) -> bool {
        return self.x == other.x;
    }
}

struct Gauge(Alike[float]) {
    has v: float = 0.0;

    def alike(other: float) -> bool {
        return self.v == other;
    }
}

impl int(Alike) {
    def alike(other: int) -> bool {
        return self % 10 == other % 10;
    }
}

def all_alike[T: Alike](first: T, rest: list[T]) -> bool {
    for r in rest {
        if first.differs(r) {
            return False;
        }
    }
    return True;
}

with entry {
    print(Spot(x=1).differs(Spot(x=2)), Gauge(v=2.5).alike(2.5), Alike.alike(13, 23));
    print(all_alike(Spot(x=4), [Spot(x=4)]), all_alike(7, [17, 28]));
}
```

```output
True True True
True False
```

## Interfaces as bounds

`[T: Shape]` bounds a type parameter of a function or a generic class (see
[Generics](generics.md)) by an interface; `[T: Shape & Named]` bounds it by
several, joined with `&`.

- **At a call**, the type given for `T` or found from the arguments must
  conform to every bound, else the call is refused (E1283).
- **The body is checked once, where it is declared**, with `T` standing for
  any type that conforms: it may use what the bounds require and nothing
  more. A use they do not provide is E1284, with the error that names the
  use (E1030 for a missing method, E1110 for an operator), never an error in
  one copy for one type.
- **Each call is compiled for its type**, the type's own methods called
  directly, without dispatch. `total([Rect(...)])` above calls `Rect.area`.

### Compile-time members

A compile-time member is a value that the interface names and each conforming
class gives (`comptime BYTES: int = 4;`): any value compile-time evaluation
makes (see [Compile-time values](compile-time-values.md)), an integer of any
type, a float, a `bool`, a `str`, an enum's member, a struct of plain data or a
collection of them, or a `type` ([below](#types-as-members)). It is read as
`Word.BYTES` from the class, or as `T.BYTES` from a type parameter bounded by
the interface, and it is a compile-time value: it may decide a `comptime if`,
be a type's argument, or be used where code runs as its literal. A member of a
sized integer type is read as a value of that type, and the value a class
gives it must fit the type (E1126): `comptime TOP: u8 = 300;` is refused.

```jac
obj Sized {
    comptime BYTES: int;
    comptime TAG: str;
}

obj Word(Sized) {
    comptime BYTES: int = 4;
    comptime TAG: str = "w";
}

obj Byte(Sized) {
    comptime BYTES: int = 1;
    comptime TAG: str = "b";
}

obj Buf[comptime N: int] {
    has data: list[int] = [];

    def size -> int {
        return N;
    }
}

def width[T: Sized] -> str {
    comptime if T.BYTES >= 4 {
        return f"{T.TAG}: wide";
    } else {
        return f"{T.TAG}: narrow";
    }
}

def buffer_size[T: Sized] -> int {
    b = Buf[T.BYTES]();
    return b.size();
}

def buffer_for[T: Sized] -> Buf[T.BYTES] {
    return Buf[T.BYTES]();
}

def pair_size[T: Sized](pair: Buf[T.BYTES * 2]) -> int {
    return pair.size();
}

with entry {
    print(width[Word](), width[Byte](), Word.BYTES + Byte.BYTES);
    print(buffer_size[Word](), buffer_size[Byte]());
    print(buffer_for[Word]().size(), pair_size[Byte](Buf[2]()));
}
```

```output
w: wide b: narrow 5
4 1
4 2
```

```jac
obj Scaled {
    comptime SCALE: i32;
    comptime TOP: u8;
}

obj Hecto(Scaled) {
    comptime SCALE: i32 = 100;
    comptime TOP: u8 = 255;
}

def scaled[T: Scaled](x: i32) -> i32 {
    return x * T.SCALE;
}

with entry {
    print(scaled[Hecto](i32(7)), Hecto.TOP +% u8(1));
}
```

```output
700 0
```

A member of a struct, an enum or a collection is declared with its type and
read as that value, through the class or through a bound; a struct's member
may be of the struct's own type, its value made where the struct is laid out.
In a struct's compile-time member, `Self` names the declaring struct in
both the annotation and the initializer.
A member whose value needs itself is E0108, as a compile-time global's is, and
a member is no variable: `Version.ZERO = Version();` is E1030.

```jac
struct Version {
    has major: int = 0,
        minor: int = 0;

    comptime ZERO: Self = Self();
    comptime NEXT: Version = Version(minor=Version.ZERO.minor + 1);
}

enum Phase {
    DRAFT,
    FINAL,
}

obj Released {
    comptime FIRST: Version;
    comptime PHASE: Phase;
}

obj Tool(Released) {
    comptime FIRST: Version = Version(major=1);
    comptime PHASE: Phase = Phase.FINAL;
    comptime STEPS: list[int] = [1, 2, 4];
}

struct Draft {
    has n: int = 0;
}

impl Draft(Released) {
    comptime FIRST: Version = Version(minor=3);
    comptime PHASE: Phase = Phase.DRAFT;
}

def release_of[T: Released] -> str {
    comptime if T.PHASE == Phase.FINAL {
        return f"final {T.FIRST.major}";
    } else {
        return f"draft {T.FIRST}";
    }
}

with entry {
    print(Version.ZERO, Version.NEXT, Tool.STEPS[2]);
    print(release_of[Tool](), release_of[Draft]());
}
```

```output
Version(major=0, minor=0) Version(major=0, minor=1) 4
final 1 draft Version(major=0, minor=3)
```

A class that leaves a compile-time member out is E1281, and one that gives it
another type than the interface's, `comptime SCALE: i64 = 100;` for an
`i32`, E1282. In a body that
branches on a member with `comptime if`, each branch is checked where the
function is declared, and the branch a copy picks is checked again in that
copy, where the member's value is known. A type whose argument is a member
(`Buf[T.BYTES]`), in a body or in the function's own signature, is checked
only in each copy: `pair_size[Byte](Buf[3]())` is E1053 there, where the
parameter is a `Buf[2]`.

#### Types as members

A compile-time member of type `type` names a type each conforming class
gives: `comptime Item: type;` in the interface, `comptime Item: type = int;`
in the class. It is read as a type wherever one is written: as `Counter.Item`
from the class, as `S.Item` from a type parameter bounded by the interface,
and as `Self.Item` in the interface's own signatures, which a conforming
class's methods match with the member read as the class's type. In a
conforming class's method body, `Self.Item` is the type the class gives.
For a method that returns nothing, `comptime Item: type = None;` gives
`Self.Item` the return type `None`.

```jac
obj Source {
    comptime Item: type;
    def next -> Self.Item | None abst;
}

obj Counter(Source) {
    comptime Item: type = int;
    has n: int = 0;

    def next -> int | None {
        self.n += 1;
        return self.n if self.n < 4 else None;
    }
}

obj Words(Source) {
    comptime Item: type = str;
    has words: list[str] = [];

    def next -> str | None {
        word: Self.Item | None = self.words.pop(0) if len(self.words) > 0 else None;
        return word;
    }
}

def first[S: Source](s: S) -> S.Item | None {
    return s.next();
}

def drain[S: Source](s: S) -> list[S.Item] {
    out: list[S.Item] = [];
    got = s.next();
    while got is not None {
        out.append(got);
        got = s.next();
    }
    return out;
}

with entry {
    n: Counter.Item = 5;
    print(first(Counter()), first(Words(words=["a", "b"])), n + 1);
    print(drain(Counter()), drain(Words(words=["p", "q"])));
}
```

```output
1 a 6
[1, 2, 3] ['p', 'q']
```

A conditional implementation can also name the item type of its input.
For example, in `impl Wrapper[S: Source](Source)`, the declaration
`comptime Item: type = S.Item;` forwards the input's item type. A bound
can also appear in an implementation such as
`impl Wrapper[S: Source](Projected[tuple[int, S.Item]])`. Each concrete
wrapper gets the methods of that implementation only when its input
satisfies the bound. The method signatures and the interface's defaults
use the same concrete item type.

A class that leaves the member out is E1281, one that gives it what is no type
E1053, and a method whose signature differs once the member is the class's
type E1282. Where a declaration is checked, each type parameter's member is a
type of its own: in `def f[A: Source, B: Source](a: A, b: B)`, an `A.Item` is
no `B.Item`. A `dyn` of an interface with a type member is not built yet
(E5090).

A type member can require an interface. For example, `comptime Node: Shown;`
requires `Node` to implement `Shown`. The declaration `comptime Edge: Shown &
Named;` requires both interfaces. A bound can include type arguments.
If `Value[T]` declares `def read -> T abst;`, then `comptime Item: Value[int];`
lets a default method call `read()` on a `Self.Item` and use the result as an
`int`. A type that implements only `Value[str]` fails this bound with E1283.

The annotation determines the kind of member. A number type, `bool`, `str`,
a struct, an enum or a collection declares a compile-time value. The annotation
`type` declares an unbounded type member. An interface, an `obj` or a `class`
declares a bounded type member. An implementation supplies the type with a
declaration such as `comptime Node: type = Meters;`. An interface default
or a generic function can use only the methods the bounds guarantee.
Calling a method on a member without a bound gives E1030.

```jac
obj Shown {
    def show -> str abst;
}

obj Graph {
    comptime Node: Shown;
    def first -> Self.Node abst;

    def told -> str {
        n = self.first();
        return "first " + n.show();
    }
}

obj Meters(Shown) {
    has v: float = 1.0;

    def show -> str {
        return f"{self.v} m";
    }
}

obj Map(Graph) {
    comptime Node: type = Meters;

    def first -> Meters {
        return Meters(v=3.0);
    }
}

def shown_first[G: Graph](g: G) -> str {
    n: G.Node = g.first();
    return n.show();
}

with entry {
    print(Map().told(), shown_first(Map()));
}
```

```output
first 3.0 m 3.0 m
```

A generic class can use its type parameter as a type member. For example,
in `struct Single[T: Shown](Graph)`, declaring `comptime Node: type = T;`
makes `first` return `T`. The checker requires the declaration to establish
every bound on `Graph.Node`. A separate `impl Single[T: Shown](Graph)` can
supply that bound when the class itself accepts any `T`. Then only instances
whose `T` implements `Shown` implement `Graph`.

A parameter may borrow a type parameter's value, `def lent[J: Joinable](a: &J)`,
or a type member, `def weight(n: &Self.Node) -> int abst;`, by one rule: where
the type is a class, the parameter borrows the object, and where it is a
number, a `bool`, a `str`, a pointer or another value that is no object, the
parameter is that value itself, since a borrow of a value that is copied where
it goes is nothing but the value, as a local's is
([Borrows](ownership-borrows.md#borrows)). So `lent(4)` takes the number and
`lent(Heap(items=[1]))` lends the object. A conformer writes its own type in the member's place
(`def weight(n: int)`, or `def weight(n: &Bead)`), and the interface's default
and a function bounded by it (`def one[W: Weighed](w: W, n: &W.Node)`) take
the value as the conformer does. A `&mut` of a type parameter or a type member
that is a number is E1159, as any `&mut` of a number is: writing it would not
reach the caller.


#### A bound that names type members

A bound may name the type an interface's type member is:
`[N, G: Labeller[Node=N]]`, written as a keyword argument after the bound
interface's arguments, if it has any (`Convert[float, Unit=Gram]`). The type
named is another type parameter of the function or a type written
(`Labeller[Node=int]`), and a parameter bounded by several interfaces may name
a member in each, `G: Labeller[Node=N] & Walk[Node=N]`.

- **At each call**, the type given for `G` conforms to the interface and its
  member is the type named. A type parameter named there that the arguments do
  not give is found from it: `render(Ring())` makes `N` the `int` that
  `Ring.Node` is. One the arguments give must be that type, and a type whose
  member is another is E1283.
- **In the body, `G.Node` is `N`**, one type for every rule: a value of
  either is given where the other is wanted, assigned, passed and returned, and
  the interface's methods take and give `N` through `G`.

```jac
obj Labeller {
    comptime Node: type;
    def node_id(n: Self.Node) -> str abst;
}

obj Walk {
    comptime Node: type;
    def nodes -> list[Self.Node] abst;
}

obj Ring(Labeller, Walk) {
    comptime Node: type = int;
    has n: int = 3;

    def node_id(n: int) -> str {
        return f"n{n}";
    }

    def nodes -> list[int] {
        return list(range(self.n));
    }
}

obj Words(Labeller, Walk) {
    comptime Node: type = str;

    def node_id(n: str) -> str {
        return n.upper();
    }

    def nodes -> list[str] {
        return ["a", "b"];
    }
}

def render[N, G: Labeller[Node=N] & Walk[Node=N]](g: G) -> list[str] {
    out: list[str] = [];
    for n in g.nodes() {
        held: N = n;
        out.append(g.node_id(held));
    }
    return out;
}

def labelled[G: Labeller[Node=int]](g: G, k: int) -> str {
    return g.node_id(k);
}

with entry {
    print(render(Ring()), render(Words()), labelled(Ring(), 7));
}
```

```output
['n0', 'n1', 'n2'] ['A', 'B'] n7
```

A name the interface declares no type member of is E1030, one named twice in
a bound E0065, and two bounds of one parameter that name one member as two
types E1053. Named members are a bound's: elsewhere, `x: Labeller[Node=int]`
is E1052. Not built yet (E5090): a `dyn` that names them
(`dyn Labeller[Node=int]`), and such a bound on a class's or an impl's type
parameter.

#### One member of two interfaces

A type that conforms to two interfaces that each declare a compile-time member
of one name has one member of that name, as a class that lists both among its
bases gives one method for a method both require. Each conformance may say it,
and all that say it say the same type, or the same value; where one interface
bounds it (`comptime Node: Clone;`) and the other does not, it is bounded by
every bound, checked at each conformance. Inside either interface's defaults
`Self.Node` is that one member, through the type's name it is `Graph.Node`, and
in a function bounded by both, `G.Node` is one type, with what every bound
gives.

```jac
obj Shown {
    def show -> str abst;
}

obj Labeller {
    comptime Node: type;
    def name(n: &Self.Node) -> str abst;

    def boxed(n: &Self.Node) -> str {
        return "[" + self.name(n) + "]";
    }
}

obj Walk {
    comptime Node: Shown;
    def nodes -> list[Self.Node] abst;
}

struct Spot(Shown) {
    has k: int = 0;

    def show -> str {
        return f"spot{self.k}";
    }
}

struct Graph {
    has n: int = 2;
}

impl Graph(Labeller) {
    comptime Node: type = Spot;

    def name(n: &Spot) -> str {
        return f"N{n.k}";
    }
}

impl Graph(Walk) {
    comptime Node: type = Spot;

    def nodes -> list[Spot] {
        return [Spot(k=i) for i in range(self.n)];
    }
}

def render[G: Labeller & Walk](g: G) -> list[str] {
    out: list[str] = [];
    for n in g.nodes() {
        out.append(g.boxed(n) + n.show());
    }
    return out;
}

with entry {
    first: Graph.Node = Graph().nodes()[0];
    print(render(Graph()), first.show());
}
```

```output
['[N0]spot0', '[N1]spot1'] spot0
```

A conformance that says another type or another value than one said before
it, the type's own among them, is E1053 where it says it. A type that lists
one of the interfaces among its bases gives the member there in its own body:
one said only in its impl of the other leaves the one it lists without it
(E1281).

## `dyn` references

An interface is not a type of its own: a value is always of a class, so
`s: Shape` is an error (E1482). `dyn Shape` is the type of a reference to a
value of any class that conforms to `Shape`.

- A value of a conforming class converts to `dyn Shape` without being
  asked, as a subclass converts to its base.
- A conforming [struct](structs.md) converts too, as a copy in a box: later
  changes to the struct do not reach the box.
- A method called through a `dyn` runs the method of the value's class,
  chosen as the program runs.
- `list[dyn Shape]` holds values of several conforming classes.
- An `isinstance` test or a `match` class pattern narrows a `dyn` to a class,
  whose own fields and methods it then reaches.
- `s as Circle` asserts the class of a `dyn`'s value, and raises `TypeError`
  when the value is of another class (see [Casts](types.md#casts-as)). A
  struct read this way is a copy of the one in the box.

```jac
obj Shape {
    def area -> float abst;
}

obj Rect(Shape) {
    has w: float,
        h: float;

    def area -> float {
        return self.w * self.h;
    }
}

obj Circle(Shape) {
    has r: float;

    def area -> float {
        return 3.0 * self.r * self.r;
    }
}

struct Seg(Shape) {
    has lo: float = 0.0,
        hi: float = 1.0;

    def area -> float {
        return self.hi - self.lo;
    }
}

def kind(s: dyn Shape) -> str {
    match s {
        case Rect():
            return f"rect {s.w} wide";
        case Circle():
            return f"circle of radius {s.r}";
    }
    return "other";
}

with entry {
    sg = Seg(hi=3.0);
    shapes: list[dyn Shape] = [Rect(w=1.0, h=3.0), Circle(r=1.0), sg];
    sg.hi = 10.0;
    print(sum([s.area() for s in shapes]), [kind(s) for s in shapes]);
    print(isinstance(shapes[2], Seg), isinstance(shapes[0], Shape));
    held = shapes[2] as Seg;
    held.hi = 5.0;
    print(held, shapes[2], (shapes[1] as Circle).r);
    try {
        print((shapes[0] as Circle).r);
    } except TypeError as e {
        print("TypeError:", e);
    }
}
```

```output
9.0 ['rect 1.0 wide', 'circle of radius 1.0', 'other']
True True
Seg(lo=0.0, hi=5.0) Seg(lo=0.0, hi=3.0) 1.0
TypeError: expected Circle, found Rect
```

The `Seg` in the list is the copy made when the list was built, before
`sg.hi` changed, so its area is 3.0.

A bound and a `dyn` are the two ways to take any conforming value. A function
with a bounded type parameter is compiled for each class it is called with
and its calls are direct; a `dyn` parameter is one function whose calls are
dispatched as it runs, and is the only way to hold values of several classes
in one list. The two meet: `dyn Shape` itself satisfies the bound `T:
Shape`, so a `list[dyn Shape]` may be passed to `def total[T: Shape](xs:
list[T])`, whose copy for `dyn Shape` dispatches each call.

`dyn` takes an interface: `dyn Plain` of a class is E1483. It does not take
an interface that builtin values conform to (`dyn Number`, `dyn Ordered`:
E1484), since a reference to a number would box it and dispatch its
operators as the program runs; bound a type parameter by it instead. A `dyn`
of several interfaces (`dyn Shape & Named`) is not built yet (E5090).

## On other hosts

An interface is a class and conformance is inheritance on every host. In a
`cpython` or `node` [space](../apps/archwire.md), an interface is emitted as an
ordinary class with its abstract methods, a conforming class as its
subclass, and the checks are the compiler's: nothing of them runs in the
program. A conformance written apart from its type, an `impl`, of a class, a
struct or an enum, gives the type the conformance's methods, the
interface's defaults among them, as the module that holds the `impl` loads,
so a call on the value, through a bound, by the interface's name and
through a `dyn` runs them there as natively. A builtin type's conformance
is built in a `cpython` space, where each call the compiler binds to it
calls its function, and refused in a JavaScript space, where a builtin value
is JavaScript's own (E5090).

A [sum](enums.md#sums-members-that-hold-fields) with an interface bound
gets a concrete implementation for each type it takes. This lets a method
call `T.zero()` under the bound. A default method calling a static function
the interface requires as `Self.zero()` is refused (E5090).

## What is rejected

| Code | When |
|---|---|
| E1280 | An interface is constructed, or a type parameter standing for one is |
| E1281 | A conforming class leaves out a method or compile-time member |
| E1282 | A conforming class gives a method with other parameters or another return type, or a compile-time member of another type |
| E1126 | A compile-time member's value does not fit its sized integer type |
| E1283 | A call or a construction gives a type parameter a type that does not conform to its bound, or whose type member is another than the bound names, or a class gives a bounded type member one |
| E1030 | A bound names a type member its interface does not declare |
| E0065 | A bound names one type member twice |
| E1052 | Type members are named outside a type parameter's bound |
| E1284 | A body uses what its bounds do not provide (with the error naming the use) |
| E1482 | An interface used as a type of its own |
| E1483 | `dyn` of a class that is not an interface |
| E1484 | `dyn` of an interface builtin values conform to |
| E1185 | An impl names a class that is not an interface |
| E1186 | `x.m()` that several conformances of `x`'s type give, and the type does not |
| E1187 | An impl gives a method or compile-time member its interface does not declare |
| E1188 | A static function an interface requires, called through a `dyn` or through the interface itself |
| E1189 | `dyn` of an interface that requires static functions alone |
| E1293 | A call of a method that several conformances of one interface at different arguments give, which nothing decides |
| E2108 | The module does not declare the type, the interface or an eligible sole argument |
| E2109 | A second conformance of a type to an interface at one argument |
| E2110 | An impl that names several interfaces |
| E2112 | An impl conforming a type holds what is neither a method nor a compile-time member |
| W3010 | An impl conforming a generic type restates its type parameters other than in order by their own names, or with more than a bound |
| W3057 | An impl conforming a generic type restates its type parameters and bounds none of them |
| E5090 | `dyn` of several interfaces, or of one with a compile-time member of type `type`, or one that names type members; a bound naming type members on a class's or an impl's type parameter; `dyn` of a plain enum or of a builtin value; a conformance of every type that meets a bound, of a type with compile-time value parameters, or of a builtin type in a JavaScript space |

```jac
# expect: E1281, E1282, E1280, E1283
obj Shape {
    def area -> float abst;
    def scale(k: float) -> Self abst;
}

obj Missing(Shape) {
    def area -> float {
        return 1.0;
    }
}

obj Renamed(Shape) {
    def area -> float {
        return 1.0;
    }

    def scale(factor: float) -> Self {
        return self;
    }
}

obj Plain {
    has n: int = 0;
}

def total[T: Shape](xs: list[T]) -> float {
    t = 0.0;
    for x in xs {
        t += x.area();
    }
    return t;
}

with entry {
    s = Shape();
    print(total([Plain()]));
}
```

```jac
# expect: E1284, E1030
obj Shape {
    def area -> float abst;
}

def named[T: Shape](x: T) -> str {
    return x.name();
}
```

```jac
# expect: E1482, E1483, E1484, E5090
obj Shape {
    def area -> float abst;
}

obj Named {
    def label -> str abst;
}

obj Plain {
    has n: int = 0;
}

def a(s: Shape) -> float {
    return 1.0;
}

def b(s: dyn Plain) -> float {
    return 1.0;
}

def c(s: dyn Number) -> float {
    return 1.0;
}

def d(s: dyn Shape & Named) -> float {
    return 1.0;
}
```

## Differences from Python and from the reference design

- **In Python an abstract base class is checked when it is instantiated, and
  a `Protocol` by a separate type checker; here conformance is checked by
  the compiler, at the class**, and a missing method is an error before the
  program runs.
- **In Python a class need not list a `Protocol` it satisfies; here a type
  conforms only by listing the interface** among its bases, or by an `impl`
  that says so.
- **Python has no `dyn`; a variable of any class type may hold any
  subclass.** Here an interface is not a type, and a reference to any
  conforming class is written `dyn Shape`.
- **In the reference design `abst` methods are not checked, and a class missing one can be
  constructed; here an interface's are checked** (E1281). An `obj` with
  fields and abstract methods is an ordinary class in both.
- **The reference design has no `dyn`.**

## See also

- [Builtin interfaces](interfaces-builtin.md): `Ordered`, `Number`, `Int`
  and `Float`.
- [Where clauses](interfaces-where.md): compile-time conditions on generic
  declarations.
- [Generics](generics.md): type parameters, inference and bounds by a class.
- [Methods](methods.md): `abst` and `Self`.
- [Compile-time evaluation](compile-time.md): `comptime if` and compile-time
  members.
- [Inheritance](inheritance.md): bases, `isinstance` and dispatch.
