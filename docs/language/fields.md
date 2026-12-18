---
description: Declaring an archetype's fields with has (types, defaults, static fields, postinit fields), the init and postinit constructors, and properties with getters and setters.
keywords: has, static has, init, postinit, getter, setter, deleter, property, properties, field, fields, default value, static field, hasattr of a property, Self property
grammar: has_stmt, has_var, accessor
---
# Fields

`has` declares the data an archetype's instances hold: per-instance fields,
fields of the class itself (`static has`) and properties computed by a
getter and a setter. The fields also define the constructor, unless the
archetype writes its own with `def init`.

## Syntax

```ebnf
has_stmt ::= "static"? "has" access_tag has_var ("," has_var)* ";"?

has_var ::= (PRIVATE_NAME | NAME) ":" pipe (":" expression)? ("=" expression | "postinit")? ("{" accessor* "}")?

accessor ::= ("deleter" | "getter" | "setter") func_signature? (block | ";")
```

- Every field has a type. `has x = 1;` is a syntax error (E0001).
- One `has` declares several fields, separated by commas.
- The statement ends with `;`, except after a property's closing `}`, where
  a `;` is an error (W3013).
- `has` takes an [access tag](access.md): `has:priv token: str;`.
- A field's name follows the rules for names: a reserved word is written
  with a backtick where it is declared (`` has `type: str; ``) and read as
  an ordinary attribute (`x.type`).

## Fields and their defaults

```jac
glob issued: int = 0;

def next_id -> int {
    issued += 1;
    return issued;
}

obj Ticket {
    has title: str,
        id: int = next_id(),
        tags: list[str] = [],
        owner: str | None = None;
}

with entry {
    a = Ticket("first");
    b = Ticket(title="second", tags=["x"]);
    a.tags.append("mine");
    print(a);
    print(b);
    print(Ticket("third", 50), issued);
}
```

```output
Ticket(title='first', id=1, tags=['mine'], owner=None)
Ticket(title='second', id=2, tags=['x'], owner=None)
Ticket(title='third', id=50, tags=[], owner=None) 2
```

- **A default is an expression evaluated at each construction that leaves
  the field out**, not once when the archetype is declared. `tags` above is
  a new list for each ticket, and `next_id()` runs only for the tickets
  that are not given an id.
- **A default is converted to the field's type as an assigned value is**: an
  `int` default for a `float` field, `None` for a `T | None` field. A default
  of another type is E1001.
- **A default sees module-level names, not other fields.** `has b: int = a
  + 1;` where `a` is another field is an unknown name (W2001); compute such
  a field in `postinit`.
- **A field without a default must be given** when the object is
  constructed (E1050).

The generated constructor takes the fields in declaration order, a base's
first. See [Archetypes](archetypes.md) for how arguments bind.

## Static fields

`static has` declares a field of the class: one value, shared by every
instance and by every subclass.

```jac
obj Counter {
    has n: int = 0;

    static has made: int = 0,
               names: list[str] = [];

    def postinit {
        Counter.made += 1;
    }
}

obj Special(Counter) {}

with entry {
    a = Counter();
    b = Special(n=5);
    Counter.names.append("a");
    print(Counter.made, Special.made, a.made, b.names);
    Counter.made = 10;
    print(Special.made, a);
}
```

```output
2 2 2 ['a']
10 Counter(n=0)
```

- A static field needs a value (E2103).
- It is read as `Class.name`, through a subclass (`Special.made`), or through
  an instance (`a.made`). It is assigned through the class that declares it,
  `Counter.made = v`: assigning through an instance is E1030, and through a
  subclass E1640, since the subclass has no value of its own. A subclass that
  needs one declares its own static of that name.
- It is not a constructor argument and is not shown by `repr`.
- **The one difference between hosts:** in a cpython space a class is Python's
  class object, and a static written through a subclass's name, or through
  `cls`, is that subclass's own attribute, as in Python, and the base keeps its
  value
  ([A class's statics through a subclass](../interop/python-classes.md#a-classs-statics-through-a-subclass)).
- Static fields are initialized when the program starts, with the module's
  `glob`s, in the order they are written, and before its `with entry` code. A
  static's value may read a `glob` or a static declared above it; one declared
  below has no value yet (E2200). See [Variables](variables.md#initialization-order).
- A [JavaScript class](../interop/npm.md#private-names) can declare a `static has`
  with accessors. Use `cls` in place of `self` for the receiving constructor. Other
  hosts and Jac objects reject static properties (E5090).

**A callable static field is a method.** A static field reached through an
instance and called is called with the instance first, and read through an
instance it is bound to it, as a Python class attribute holding a function is.
One of a function type always binds; one of type `any` binds when its value is
a function, and gives any other value (a class, a number) as it is. Through the
class, `Badge.name(b)` calls the value as it is.

```jac
def bracketed(f: any) -> any {
    def inner(me: any, *rest: any) -> any {
        return "<" + f(me, *rest) + ">";
    }
    return inner;
}

def name_of(me: Badge) -> str {
    return me.who;
}

def greet(me: Badge, whom: str) -> str {
    return me.who + " greets " + whom;
}

obj Badge {
    has who: str;

    static has name: any = bracketed(name_of);
    static has hello: Callable[[Badge, str], str] = greet;
}

with entry {
    b = Badge("ann");
    print(b.name(), Badge.name(b), b.hello("bo"));
    h = b.hello;
    print(h("fay"));
}
```

```output
<ann> <ann> ann greets bo
ann greets fay
```

A function-typed static read through an instance is `any` to the checker: a
`Callable` carries no parameter names, so a keyword argument through it is
E1052. Read through a class value, `type(x).name` is the run-time class's.

## `init`

An archetype that defines `def init` is constructed with that method's
parameters, and the method sets the fields.

```jac
obj Account {
    has owner: str,
        balance: float = 0.0,
        log: list[str] = [];

    def init(owner: str, opening: float = 0.0) {
        self.owner = owner.title();
        self.balance = opening;
        self.log.append(f"opened with {opening}");
    }
}

with entry {
    a = Account("ann lee", 5.0);
    print(a);
    print(Account(owner="bo").balance);
}
```

```output
Account(owner='Ann Lee', balance=5.0, log=['opened with 5.0'])
0.0
```

- **`init` is the constructor's whole signature.** `Account("ann", 5.0)`
  binds `init`'s parameters, with their defaults, `*args` and keyword-only
  markers as for any function. The fields are no longer arguments.
- **A field with a default has that default before `init` runs.** `init`
  must set every field that has none.
- **`init` returns nothing.** The new object is the result of the call.
- **A written `init` does not run `postinit`.** Call `self.postinit()` from
  it when both are wanted.
- **A subclass without an `init` of its own is constructed by its nearest
  base's written `init`**, with that method's parameters. Each field the
  subclass adds then needs a default (E1231). A subclass that writes `init`
  calls its base's with `super.init(...)`; see [Inheritance](inheritance.md).

The word `init` spells the constructor, whose own name is `__init__`: it is
the name a host sees (CPython's `__init__`; on a JavaScript host the method
the runtime constructs with, or the class's `constructor` where JavaScript
makes the object), and `x.init(...)` and `super.init(...)` call it as a
method. Written as `def __init__` it is Python's spelling, an error (W3004).
A method that is named `init` and is no constructor is written behind a
backtick, `` def `init ``, and called as `` x.`init(...) ``; a class may have
both. Outside a class the word is still the constructor's: a function named
`init` is `` def `init `` too, and `def init` there is E0013.

```jac
obj Tank {
    has level: int = 0;

    def init(level: int) {
        self.level = level;
    }

    def `init -> int {
        self.level = 0;
        return self.level;
    }
}

with entry {
    t = Tank(5);
    print(t.level, t.`init(), t.level);
    t.init(7);
    print(t.level);
}
```

```output
5 0 0
7
```

The same distinction applies to `postinit`. When porting Python, keep the
original spelling in strings passed to `getattr`. The backtick belongs to
Jac source and never becomes part of a method's name.

| Original name | Jac call | Call on the base |
|---|---|---|
| `__init__` | `t.init(7)` | `super.init(7)` |
| `init` | `` t.`init() `` | `` super.`init() `` |
| `__post_init__` | `t.postinit()` | `super.postinit()` |
| `postinit` | `` t.`postinit() `` | `` super.`postinit() `` |

For the `Tank` above, `getattr(t, "init")()` resets the level.
`getattr(t, "__init__")(7)` sets it to seven. A subclass can override
the reset method with `` override def `init `` and inherit the constructor.

## `postinit`

`def postinit`, declared without parameters, runs at the end of the
generated constructor, after every field is set. Use it to compute what
depends on other fields.

A field declared with the word `postinit` in place of a default is left out
of the constructor's parameters. `postinit` sets it.

```jac
obj Rect {
    has w: float,
        h: float,
        area: float postinit;

    def postinit {
        self.area = self.w * self.h;
    }
}

with entry {
    r = Rect(2.0, 3.0);
    print(r, r.area);
}
```

```output
Rect(w=2.0, h=3.0, area=6.0) 6.0
```

A subclass inherits its base's `postinit`. One that defines its own runs
only its own, and calls the base's with `super.postinit()`. As with `init`,
the word spells the post-initializer, whose own name is `__post_init__`;
`def __post_init__` is an error (W3004), and `` def `postinit `` is a method
of that name, no post-initializer.

## Properties

A `has` followed by a block of accessors is a property: it stores nothing,
and reading or assigning it calls the accessor.

```jac
obj Temp {
    has _c: float = 0.0;

    has celsius: float {
        getter {
            return self._c;
        }
        setter(v: float) {
            if v < -273.15 {
                raise ValueError("below absolute zero");
            }
            self._c = v;
        }
    }

    has fahrenheit: float {
        getter {
            return self._c * 9 / 5 + 32;
        }
    }
}

with entry {
    t = Temp();
    t.celsius = 100.0;
    print(t.celsius, t.fahrenheit, t);
    try {
        t.celsius = -300.0;
    } except ValueError as e {
        print("refused:", e);
    }
}
```

```output
100.0 212.0 Temp(_c=100.0)
refused: below absolute zero
```

- **`getter`** takes no arguments and returns a value of the property's
  type. `x.name` calls it, each time it is read.
- **`setter(v: T)`** names its parameter. Written without a signature
  (`setter { ... }`), the parameter is named `value`. `x.name = e` calls it,
  and `e` must be of the property's type (E1001).
- In a [Python class](../interop/python-classes.md#properties), the first parameter
  of an accessor can name the receiver explicitly, as in `getter(me: "Box")` and
  `setter(me: "Box", value: int)`. Elsewhere the receiver is implicit.
- A property can use the enclosing type's parameters. For example,
  `has current: T` in `Crate[T]` reads and accepts an `int` on a `Crate[int]`.
- **`deleter`** is in the grammar and not built yet (E5090).
- A property with a getter and no setter is read-only: assigning it is
  E1005. One with a setter and no getter cannot be read (E1209).
- A property is not a constructor argument (E1052) and is not shown by
  `repr`. It keeps its state in ordinary fields, such as `_c` above.
- A property has no default (E0080) and at least one accessor (E0081).
- An accessor written with `;` in place of its block is declared here and
  implemented by `impl Temp.celsius.getter { ... }`; see [Impl blocks](impl.md).

`getattr(x, "celsius")` calls the getter, and so does `hasattr(x, "celsius")`, which is `True`
where the getter gives a value and `False` where it raises `AttributeError`, as Python's is.

A property's type may be `Self`, as a method's result may
([Methods](methods.md)): the class of the object it is read through, a subclass where the
subclass inherits the property.

```jac
obj Node {
    has up: Node | None = None,
        _label: str = "";

    has parent: Self {
        getter {
            if self.up is None {
                raise AttributeError("a root has no parent");
            }
            return self.up;
        }
    }
}

with entry {
    top = Node(_label="top");
    kid = Node(up=top, _label="kid");
    print(kid.parent._label, hasattr(kid, "parent"), hasattr(top, "parent"));
}
```

```output
top True False
```

## Fields and inheritance

A subclass has its bases' fields followed by its own. It may declare a
base's field again with the same type to give it another default; the field
stays one field, which the base's methods read too.

```jac
obj Plan {
    has sep: str = "?",
        width: int = 7;

    def show -> str {
        return f"{self.sep}/{self.width}";
    }
}

obj CommaPlan(Plan) {
    has sep: str = ",";
}

with entry {
    print(CommaPlan().show(), CommaPlan(sep=";").show(), CommaPlan());
}
```

```output
,/7 ;/7 CommaPlan(sep=',', width=7)
```

Declaring it again with another type is E1230. Two bases that each declare
a field of the same name are not built yet (E5090).

A property a base declares may be declared again in a subclass, with its own
accessors. The subclass's property is the one its objects have: reading or
assigning it through a variable typed as the base, and in the base's own
methods, calls the subclass's accessors, as Python's properties do. A subclass
that declares it again without a setter has none, and assigning it raises
`AttributeError`, even through the base.

```jac
class Handler {
    has level: int {
        getter {
            return 0;
        }
        setter(v: int) {
            print("Handler sets", v);
        }
    }

    def describe -> str {
        return f"level {self.level}";
    }
}

class Loud(Handler) {
    has _level: int = 30;

    has level: int {
        getter {
            return self._level;
        }
        setter(v: int) {
            self._level = v * 10;
        }
    }
}

class Fixed(Handler) {
    has level: int {
        getter {
            return 50;
        }
    }
}

with entry {
    h: Handler = Loud();
    print(h.describe(), h.level);
    h.level = 4;
    print(h.level);
    f: Handler = Fixed();
    print(f.level);
    try {
        f.level = 1;
    } except AttributeError as e {
        print("AttributeError:", e);
    }
}
```

```output
level 30 30
40
50
AttributeError: property 'level' of 'Fixed' object has no setter
```

A base's field is read where it is stored, by the base's methods and through
the base, so a subclass cannot declare it again as a property (E1230): make it
a property in the base, and give the subclass its own accessors.

## What is rejected

| Code | When |
|---|---|
| E0001 | A field without a type: `has x = 1;` |
| E1001 | A default, or a value assigned to a field or property, of the wrong type |
| E2103 | A `static has` without a value |
| E0077 | A field named as another member of the archetype is |
| E1230 | A subclass declares a base's field again with another type, or as a property |
| E1231 | A subclass adds a field with no default and takes its `init` from a base |
| E1005 | Assigning a property that has no setter |
| E1209 | Reading a property that has no getter |
| E0080 | A property with a default value |
| E0081 | A property with no accessor |
| W3004 | `def __init__` or `def __post_init__` |
| W3043 | `@property` on a method |
| W3013 | A `;` after a property's `}` |
| E5090 | A `deleter`, a static property outside a JavaScript class, one field name in two bases |

```jac
# expect: E2103, E0077
obj Config {
    static has limit: int;

    has name: str = "";

    has name: int = 0;
}
```

```jac
# expect: E1005, E1209, E1052
obj Temp {
    has _c: float = 0.0;

    has kelvin: float {
        getter {
            return self._c + 273.15;
        }
    }

    has reset: float {
        setter(v: float) {
            self._c = v;
        }
    }
}

with entry {
    t = Temp();
    t.kelvin = 5.0;
    print(t.reset);
    u = Temp(kelvin=1.0);
}
```

```jac
# expect: E1230
obj Base {
    has x: int = 1;
}

obj Sub(Base) {
    has x: str = "s";
}
```

```jac
# expect: E1230
class Handler {
    has stream: any = None;
}

class Fixed(Handler) {
    has stream: any {
        getter {
            return "fixed";
        }
    }
}
```

```jac
# expect: E1231
obj Pair {
    has total: int = 0;

    def init(x: int, y: int) {
        self.total = x + y;
    }
}

obj Tagged(Pair) {
    has tag: str;
}
```

```jac
# expect: W3043
obj Circle {
    has r: float = 1.0;

    @property
    def area -> float {
        return 3.14159 * self.r * self.r;
    }
}
```

A project may also select the lint rule `combine-has` (W3002), which reports
a `has` directly after another with the same modifiers; `neojac fmt --fix`
joins them. See `neojac docs combine-has`.

## Differences from Python and from the reference design

- **In Python a default in a class body is evaluated once and shared; here
  it is evaluated for each object.** `has items: list[int] = [];` is safe.
- **In Python `__init__` is the constructor; here it is written `init`**,
  declared without `self` in its parameters (see [Methods](methods.md)). Its
  own name is still `__init__`, so `x.init(...)` is Python's
  `x.__init__(...)`, but `def __init__` is refused (W3004). Likewise
  `postinit` for `__post_init__`.
- **In Python a property is a decorated method; here it is a `has` with
  accessors**, and `@property` is refused (W3043).
- **In Python an attribute assigned on an instance shadows a class
  attribute; here a static field is assigned only through the class.**
- **`has` declares the fields of a `class` too.** A `class` is Python's plain class, constructed
  as an `obj` is but printed and compared by what it defines (see
  [Archetypes](archetypes.md#classes)).

## See also

- [Archetypes](archetypes.md): construction, `repr` and equality.
- [Methods](methods.md): `def`, `self`, `static def`.
- [Access tags](access.md): `has:priv`, `has:pub`.
- [Reflection](reflection.md): reading a type's fields at compile time.
