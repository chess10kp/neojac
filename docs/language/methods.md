---
description: Methods of an archetype (def, self, bound methods, static def, class def, override, abst, super), and how def differs from can.
keywords: method, methods, self, Self, static def, class def, cls, override, abst, abstract method, super, static, bound method
grammar: ability
---
# Methods

A `def` inside an archetype is a method: a function called on an instance,
which it reaches as `self`. This page covers methods and the modifiers they
take; the special method names that give a class its operators are on
[Special methods](methods-special.md).

## Syntax

```ebnf
ability ::= decorators "glob"? "comptime"? "override"? "class"? "static"? "async"? ("def" | "can") access_tag (PRIVATE_NAME | NAME | "init" | "postinit")? (":" "any")? ("[" type_params "]")? (event_sig | func_signature) where_clause? (block | ("by" expression | "abst")? ";")
```

The same production is a function at module level (see
[Functions](functions.md)) and, with `can`, an ability (see
[Abilities](abilities.md)). In an archetype's body:

| Form | Is |
|---|---|
| `def name(params) -> T { ... }` | A method |
| `def init(params) { ... }`, `def postinit { ... }` | The constructor's hooks; see [Fields](fields.md) |
| `static def name(params) -> T { ... }` | A method of the class, with no `self` |
| `class def name(params) -> T { ... }` | A method of the class, given the class as `cls` |
| `override def ...` | A method that replaces a base's |
| `def name(params) -> T abst;` | A method with no body, for subclasses to give |
| `def name(params) -> T;` | A declaration whose body an `impl` gives; see [Impl blocks](impl.md) |
| `can name with T entry { ... }` | An ability; see [Abilities](abilities.md) |

Modifiers come in one order: `comptime override static|class async def`.
Another order is an error (E0158 for `async` before `static` or `override`).
A method with no parameters is written without parentheses: `def area ->
float`; `def area() -> float` is W3005.

## `self`

`self` is the object the method was called on. It is not written in the
parameter list.

```jac
obj Counter {
    has n: int = 0;

    def bump(step: int = 1) -> Self {
        self.n += step;
        return self;
    }

    def plus(other: Counter) -> Counter {
        return Counter(n=self.n + other.n);
    }
}

with entry {
    c = Counter().bump().bump(5);
    print(c, c.plus(c));
    bound = c.bump;
    print(bound(4).n, Counter.bump(c, 10).n, Counter.plus(c, c).n);
}
```

```output
Counter(n=6) Counter(n=12)
10 20 40
```

- **Fields and other methods are reached through `self`**: `self.n`,
  `self.bump()`. A bare `n` in a method is not the field (W2001).
- **`Self` is the type everywhere inside a type's declaration**: in a
  method's parameters and result, in a field's type (`has prior: Self | None`),
  in a method's body, and in an [enum's](enums.md#methods) methods, whose
  `self` is written `self: Self`. Outside a type's declaration it names
  nothing (E2018).
- **As a method's result, `Self` is the class the method belongs to**, and in
  a subclass that inherits the method, the subclass. Use it for methods that
  return `self`, or an object of the class they are called through (below).
  `Self | None` is `Self` or `None`, and counts as `Self` where a subclass
  inherits the method.
- **In a method's body, `Self` is the type of its `self`**: the class, in a
  static method too; a generic class's instance (`Box[T]` in `Box`'s
  methods); an enum in a method its body declares; the type an
  [`impl` conforms](interfaces.md#conforming-apart-from-the-type), a builtin
  type among them. `Self.Item` there is the type member the class gives.
- **Called, `Self` makes a value of that type**, as the type's name does:
  `Self(n=2)` the class, in a generic class's method the instance (so
  `Self()` in `Box[T]` is a `Box[T]` with nothing to infer), `Self(self * 2)`
  in an impl of `int`; and `Self.LOW` and `Self.Circle(r=1.0)` are an enum's
  members. In a method a subclass inherits it still makes the class whose
  declaration it stands in, so a subclass that inherits a method whose `Self`
  result is made by `Self(...)` is E1290: it gives a method of its own
  (`Square` below). A `Self` result made any other way is tested as below.
- **A static method's `Self` is the class it is called through**:
  `Square.latest()` of a `static def latest -> Self | None` that `Shape`
  declares is a `Square | None`. Such a method returns an instance of the
  class it is called through, as a C++ base's `static T *last()` gives a
  deriving class's object ([C modules](../interop/c-modules.md#c-making-the-jac-object)).
- **A `Self` result is tested where the class a call names is a subclass of
  the method's own**: a method that makes its own class's object rather than
  `self`'s, called through a subclass, raises `TypeError` ("the value given
  as Self is not a Square") when it gives an object of another class, on
  every host, so a `Square` is never a `Shape`. `None` stays `None` where
  the type admits it.

```jac
obj Shape {
    has sides: int = 0;

    def copy -> Self {
        made: Self = Shape(sides=self.sides);
        return made;
    }

    static def first(sides: int) -> Self | None {
        if sides == 0 {
            return None;
        }
        return Shape(sides=sides);
    }

    def joined(other: Self) -> Self {
        return Self(sides=self.sides + other.sides);
    }
}

obj Square(Shape) {
    def joined(other: Shape) -> Self {
        return Self(sides=self.sides + other.sides);
    }
}

with entry {
    print(
        Shape(sides=3).copy().sides,
        Square.first(0),
        Shape(sides=3).joined(Shape(sides=4)).sides,
        Square(sides=4).joined(Square(sides=4)).sides,
    );
    try {
        Square(sides=4).copy();
    } except TypeError as e {
        print("TypeError:", e);
    }
}
```

```output
3 None 7 8
TypeError: the value given as Self is not a Square
```

- **`x.m` without a call is a bound method**: a function value that
  remembers the object `x` gave when it was read. `x` is evaluated once, at
  the read, and assigning `x` again later does not change the bound method.
  A builtin type's methods bind the same way (`up = "abc".upper;`).
- **`Class.m` is the method as a function** whose first argument is the
  instance: `Counter.bump(c, 10)`. A call through the class runs that
  class's own method, even when the instance's class overrides it. A class
  held in an `any` works the same way (`k: any = Counter; k.bump(c, 1)`).
- **A field that holds a function is called as `x.f(args)`**, and the
  object is not passed to it: the field's type is a `Callable` (or `any`),
  not a method.
- **`self` may be written as the first parameter** to say how the method
  takes its receiver, for example `def joined(self: &Builder) -> str` for a
  method that only borrows it. See [Ownership](ownership.md). Callers still
  write `b.joined()`. A class deriving it overrides the method with the same
  receiver, said or not ([Inheritance](inheritance.md)).

```jac
obj Counter {
    has n: int = 0;

    def bump(step: int) -> int {
        self.n += step;
        return self.n;
    }
}

obj Hook {
    has on: Callable[[int], int];
}

def doubled(x: int) -> int {
    return 2 * x;
}

with entry {
    fresh = [Counter(n=10)];
    fb = fresh.pop().bump;
    print(fb(1), fb(1), len(fresh));
    c = Counter(n=50);
    kb = c.bump;
    c = Counter();
    print(kb(1), c.n);
    up = "abc".upper;
    k: any = Counter;
    print(up(), k.bump(c, 5), Hook(on=doubled).on(21));
}
```

```output
11 12 0
51 0
ABC 5 42
```

`fresh.pop()` ran once, when `fb` was made; `kb` still bumps the first
`Counter` after `c` names another.

## `static def` and `class def`

A `static def` belongs to the class and has no `self`. A `class def` also
belongs to the class, and its body has `cls`, the class.

```jac
obj Temp {
    has c: float = 0.0;

    static def from_f(f: float) -> Temp {
        return Temp(c=(f - 32) * 5 / 9);
    }

    class def zero -> Temp {
        return cls();
    }
}

with entry {
    t = Temp.from_f(212.0);
    print(t, Temp.zero(), t.from_f(32.0));
}
```

```output
Temp(c=100.0) Temp(c=0.0) Temp(c=0.0)
```

Both are called on the class (`Temp.from_f(...)`) or on an instance. Using
`self` in either is E2111.

`cls` is the class the method is called on: through a subclass it is the
subclass, and through an instance it is the instance's own class, whatever
type the variable holding it has.

```jac
obj Counter {
    has n: int = 0;

    static has step: int = 10;

    class def made(n: int) -> Counter {
        return cls(n=n);
    }

    class def after(n: int) -> Counter {
        return cls.made(n + cls.step);
    }
}

obj Score(Counter) {}

with entry {
    held: Counter = Score(n=5);
    print(Counter.made(1), Score.made(2), held.made(8));
    print(Counter.after(1), Score.after(2));
}
```

```output
Counter(n=1) Score(n=2) Score(n=8)
Counter(n=11) Score(n=12)
```

`cls` names the class wherever the class's own name would: `cls.made(...)` calls its method,
and `cls.step` reads a static field through it. A static field is assigned through the class
that declares it ([Fields](fields.md#static-fields)), so assigning one through `cls` is E1640 in
a class that inherits the method.

A static method whose parameters are all positional, with no default, is
a function as a value: `Temp.from_f` is the function itself, as a module
function's name is. It equals itself, and C may hold it as a callback
([Callbacks](../interop/c-libraries.md#callbacks)). Any other static
method's value is a function that calls it with its defaults. There is one
such value per method, made once, so it too equals itself on every host.

```jac
obj Temp {
    has c: float = 0.0;

    static def from_f(f: float) -> Temp {
        return Temp(c=(f - 32) * 5 / 9);
    }

    static def scaled(c: float, times: float = 2.0) -> float {
        return c * times;
    }
}

with entry {
    conv = Temp.from_f;
    sc = Temp.scaled;
    print(conv(212.0), conv == Temp.from_f, sc(1.5), sc == Temp.scaled);
}
```

```output
Temp(c=100.0) True 3.0 True
```

Python's `@staticmethod` is an error that names
the Jac spelling (W3001), and `@classmethod` is refused as any decorator
that is not a compile-time function is (E1490); in a `cpython` space,
`@builtins.staticmethod` among a method's decorators says where Python wraps
it ([Classes and decorators in a cpython space](../interop/python-classes.md#decorators)).

`static` and `class` apply only to methods: a `static def` at module level
is a syntax error (E0005).

## `override`

A subclass replaces a base's method by defining one with the same name.
`override` before `def` marks it as doing so. A call on a variable typed as
the base runs the method of the object's own class.

```jac
obj Animal {
    has name: str;

    def speak -> str {
        return "...";
    }

    def intro -> str {
        return f"{self.name} says {self.speak()}";
    }
}

obj Dog(Animal) {
    override def speak -> str {
        return "woof";
    }
}

with entry {
    pets: list[Animal] = [Animal(name="it"), Dog(name="rex")];
    for p in pets {
        print(p.intro());
    }
}
```

```output
it says ...
rex says woof
```

An override keeps the parameters and return type of the method it replaces,
and may add parameters after them that have defaults. It may give a
parameter another default: a call that leaves the parameter out takes the
default of the method that runs, as Python does. The word `override` is for the reader: the compiler accepts an overriding
method without it. See [Inheritance](inheritance.md#overriding-and-dispatch) for dispatch, defaults
through a base, and methods found through several bases.

## `abst`

`abst;` in place of a body declares a method that the class does not
implement.

- **In an [interface](interfaces.md)** (an `obj` that has only abstract
  methods), every conforming class must define the method with the same
  signature. The compiler checks it (E1281, E1282), and an interface has no
  instances (E1280).
- **In any other archetype**, `abst` marks a method whose body subclasses
  are meant to supply. The compiler does not check that they do, so give
  the method a body in every class you construct, or declare the
  requirement as an interface.

```jac
obj Shape {
    has name: str = "shape";

    def area -> float abst;

    def describe -> str {
        return f"{self.name} of area {self.area()}";
    }
}

obj Square(Shape) {
    has side: float = 1.0;

    override def area -> float {
        return self.side * self.side;
    }
}

with entry {
    print(Square(name="sq", side=3.0).describe());
}
```

```output
sq of area 9.0
```

## `super`

`super.m(args)` in a method calls `m` as the next class after this one
defines it: the base's version of a method this class overrides.

```jac
obj Base {
    has name: str;

    def init(name: str) {
        self.name = name;
    }

    def who -> str {
        return "base " + self.name;
    }
}

obj Leaf(Base) {
    has level: int = 0;

    def init(name: str, level: int) {
        super.init(name=name);
        self.level = level;
    }

    override def who -> str {
        return f"leaf {self.level} > " + super.who();
    }
}

with entry {
    print(Leaf("x", 2).who());
}
```

```output
leaf 2 > base x
```

With several bases, `super.m()` follows the method resolution order described in
[Inheritance](inheritance.md). A call to a missing base method is E1030.
Outside a method and in a `static def`, `super` is E2127.

In a JavaScript space's `class`, a method or an instance field initializer can
also read or write a property through `super.x` or `super[key]`, or call
`super[key](args)`. JavaScript
looks up the property on the base prototype and gives the getter, setter or
method the current receiver. In a `class def`, lookup starts on the base
constructor and the receiver is `cls`. A property read alone leaves a function
unbound. A lambda keeps that receiver and the declaring class for `super`.
It looks up the property when the lambda runs, even if the method
has already returned or suspended.

In native Jac, a field read `super.x` and Python's `super().m()` are refused
with E5090.

## Special methods

A method with one of Python's special names (`__add__`, `__eq__`,
`__getitem__`, `__iter__`, ...) is what an operator or a builtin calls for
the class's instances. They are described, with what each is asked for, on
[Special methods](methods-special.md) (`neojac docs dunder`).

## `def` or `can`

`def` declares a method: code that runs when it is called. `can` declares
an ability: code that runs when a walker arrives at or leaves a node, named
by an event clause (`can greet with Room entry`). An ability is never
called by name. A `can` without `with` is an error (E0034):

```jac
# expect: E0034
obj Greeter {
    can hello -> str {
        return "hello";
    }
}
```

Abilities, `here`, `visitor` and the order they run in are described in
[Abilities](abilities.md) (`neojac docs abilities`).

## What is rejected

| Code | When |
|---|---|
| W3005 | Empty parentheses: `def area() -> float` |
| W3004 | `def __init__`, `def __post_init__` |
| W3001 | `@staticmethod` |
| W3043 | `@property` |
| E1490 | `@classmethod`, or any decorator that is not a compile-time function |
| E0158 | Modifiers out of order: `async static def` |
| E2111 | `self` in a `static def` or `class def` |
| E2127 | `super` outside a method, or in a static method |
| E1030 | A method the class or its bases do not have; `super.m` that no base has |
| E1110, E1010 | An operator the class has no special method for |
| E1053, E1021, E1040, E1023 | `len`, iteration, indexing or a call of an object whose class has no method for it |
| E0034 | `can` without an event clause |
| E2087 | A method declared with `;` that no `impl` gives a body |
| E5090 | `comptime def` in an archetype; `super()` or `super.field` in native Jac; a method with type parameters taken as a value |

```jac
# expect: W3004, W3001
obj Account {
    has owner: str = "";

    def __init__(owner: str) {
        self.owner = owner;
    }

    @staticmethod
    def make -> Account {
        return Account();
    }
}
```

```jac
# expect: W3005, E0158
obj Job {
    def name() -> str {
        return "job";
    }

    async static def make -> Job {
        return Job();
    }
}
```

```jac
# expect: E2111, E2127, E1110
obj Money {
    has cents: int = 0;

    static def zero -> int {
        return self.cents;
    }
}

def total -> int {
    return super.total();
}

with entry {
    print(Money() + Money());
}
```

## Differences from Python and from the reference design

- **In Python `self` is the first parameter of every method; here it is
  implicit.** `def area -> float`, not `def area(self) -> float`.
- **In Python `def f():` takes empty parentheses; here they are an error**
  (W3005), on methods, functions and lambdas alike.
- **In Python the constructor is `__init__`; here it is `init`.** The other
  special methods keep Python's names.
- **Base calls use `super.m()`.** Python spells this `super().m()`.
- **In Python a name starting with two underscores is mangled inside a
  class; here it is not.**
- **In Python `@staticmethod`, `@classmethod` and `@property` are
  decorators; here they are `static def`, `class def` and a `has` with a
  getter.** A decorator is a compile-time function; see
  [Decorators](decorators.md).
- **In the reference design `def f()` and `def __init__` are accepted; here each has one
  spelling.**

## See also

- [Special methods](methods-special.md): operators, subscripts, iteration
  and the other special names.
- [Fields](fields.md): `init`, `postinit` and properties.
- [Inheritance](inheritance.md): which method a call runs.
- [Interfaces](interfaces.md): abstract methods that are checked.
- [Generics](generics.md): methods with type parameters.
- [Impl blocks](impl.md): a method's body written apart from its declaration.
