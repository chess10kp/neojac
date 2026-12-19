---
description: Enums, their members' names and values, int-typed and str-typed enums, open enums that hold every value of their integer type, looking a member up by value or name, iterating an enum, methods written in an enum's body, and sums, enums whose members hold fields.
keywords: enum, enums, enum member, enumeration, typed enum, int enum, str enum, open enum, auto value, sum type, sums, tagged union, member field
grammar: enum_decl, enum_member, member_fields, member_field
---
# Enums

An `enum` is a type with a fixed set of named members. Each member has a
`name` and a `value`, is a single object for the whole program, and is
compared by identity. An enum some of whose members hold fields is a
[sum](#sums-members-that-hold-fields): a value, held in place as a struct is,
that is one of its members with that member's fields.

## Syntax

```ebnf
enum_decl ::= decorators "enum" access_tag NAME ("[" type_params "]")? (":" atomic_chain | "(" conformance_list ")")? ("{" (enum_member "," | module_code)* "}" | ";")

enum_member ::= NAME ("(" member_fields ")")? ("=" expression)?

member_fields ::= member_field ("," member_field)* ","?

member_field ::= NAME ":" pipe ("=" expression)?
```

- Every member is followed by a comma, the last one too. A member without
  one is E0002.
- A member's value is an int literal (a negative one too) or a str literal.
- `enum Status: int {` declares an int-typed enum and `enum Severity: str {`
  a str-typed one, each described below.
- An enum takes an [access tag](access.md) (`enum:pub Level {`) and
  [decorators](decorators.md).
- An enum is declared at module level.
- A member followed by parentheses holds the fields they declare, and the enum
  is then a sum; type parameters in brackets after an enum's name make a
  generic sum (see [Sums](#sums-members-that-hold-fields)).

## Members, names and values

```jac
enum Color {
    RED = 1,
    GREEN = 2,
    BLUE = 3,
}

enum Suit {
    HEARTS = "h",
    SPADES = "s",
}

enum Level {
    LOW = 5,
    MID,
    HIGH,
}

enum Step {
    FIRST,
    SECOND,
}

with entry {
    c = Color.GREEN;
    print(c, repr(c), c.name, c.value, f"{c}");
    print(Suit.HEARTS.value, Level.MID.value, Level.HIGH.value, Step.FIRST.value);
    print(c == Color.GREEN, c is Color.GREEN, c != Color.RED, type(c).__name__);
    paint = {Color.RED: "stop", Color.GREEN: "go"};
    print(paint[c], Color.BLUE in paint);
}
```

```output
Color.GREEN <Color.GREEN: 2> GREEN 2 Color.GREEN
h 6 7 1
True True True Color
go False
```

- **`E.NAME`** is the member. `m.name` is its name as a `str`, and `m.value`
  the value it was declared with. Both are available at compile time,
  as in `comptime assert Level.MID.value == 6;`. For an enum with
  a sized integer type, `.value` keeps that type's width and signedness.
- **A member with no value gets one more than the last int value before
  it**, and 1 when there is none: `FIRST` is 1, and `MID` after `LOW = 5`
  is 6.
- **`str(m)`, `print(m)` and `f"{m}"` give `Color.GREEN`**, and `repr(m)`
  gives `<Color.GREEN: 2>`.
- **Members are equal only to themselves.** `==` and `is` agree. A member
  is hashable, so it is a dict key or a set member.
- **The enum is a type**: `c: Color`, `def paint(c: Color) -> str`,
  `Color | None`. A value of another type is not a `Color` (E1001), and a
  member is not its value: `Color.RED == 1` and `Color.RED + 1` are errors
  (E1110). Read `.value` for the value.
- **A member has no order** unless the enum conforms to `Ordered`, in an
  `impl` apart from it: `<`, `sorted`, `min` and `max` then ask that
  conformance's `__lt__`, for an int- or str-typed enum too, and for a sum
  (see [Builtin interfaces](interfaces-builtin.md)). A JS or a cpython
  space, where an int- or str-typed enum's members are its values, does not
  sort one so (E5090).
- **Members cannot be assigned or added** when the program runs.

## Two names of one value

A member whose value is an earlier member's is another name of that member,
as in Python: an alias.

```jac
enum Kind {
    Function = 1,
    Method = 2,
    firstFunction = 1,
}

with entry {
    k = Kind.firstFunction;
    print(k is Kind.Function, k, k.name, Kind(1), Kind["firstFunction"]);
    print([m.name for m in Kind], len(Kind));
}
```

```output
True Kind.Function Function Kind.Function Kind.Function
['Function', 'Method'] 2
```

- **An alias is the member it names**: `Kind.firstFunction is
  Kind.Function`, and it prints, hashes and matches as that member. Its
  `name` is the first name.
- **It is no member of its own**: iteration, `list(Kind)` and `len(Kind)`
  leave it out. `Kind(1)` gives the first member of that value, and
  `Kind["firstFunction"]` the member it names.
- An auto value counts from the value written before it, an alias's too.

## Looking a member up, and iterating

```jac
enum Color {
    RED = 1,
    GREEN = 2,
    BLUE = 3,
}

def paint(c: Color) -> str {
    match c {
        case Color.RED:
            return "stop";
        case Color.GREEN:
            return "go";
        case _:
            return "calm";
    }
}

with entry {
    print(Color(2), Color["BLUE"], Color(3) is Color.BLUE);
    try {
        Color(9);
    } except ValueError as e {
        print("ValueError:", e);
    }
    try {
        Color["PINK"];
    } except KeyError as e {
        print("KeyError:", e);
    }
    print([c.name for c in Color], len(Color), Color.RED in Color);
    print(list(Color));
    print([paint(c) for c in Color]);
}
```

```output
Color.GREEN Color.BLUE True
ValueError: 9 is not a valid Color
KeyError: 'PINK'
['RED', 'GREEN', 'BLUE'] 3 True
[<Color.RED: 1>, <Color.GREEN: 2>, <Color.BLUE: 3>]
['stop', 'go', 'calm']
```

| Expression | Gives |
|---|---|
| `Color(v)` | The member whose value is `v`; `ValueError` when there is none, and `TypeError` of an enum with no member, as CPython's |
| `Color["NAME"]` | The member named `NAME`; `KeyError` when there is none |
| `for c in Color`, `list(Color)` | The members, in declaration order |
| `len(Color)` | How many members |
| `m in Color` | Whether `m` is a member |
| `case Color.RED:` in `match` | Matches that member |

The members of an enum are also available at compile time, as
`members(Color)` from `jaclang.comptime`; see [Reflection](reflection.md).

### A `match` that names every member

A `match` whose subject is an enum and whose cases name every member covers
the enum, as one over a [sum](#sums-members-that-hold-fields) does: it is known
to run one of its cases, so a function that returns from each needs no return
after it. A case names its member when it has no guard: `case Color.RED:`, an
`|` of members, which names each, or an alias, which names its member. One that
leaves a member out, with no `case _:`, does not cover the enum, and a function
that falls off its end is E1004. An [open enum](#open-enums) is never covered
but by `case _:` or a capture, since it holds values no member names.

```jac
enum Color {
    RED = 1,
    GREEN = 2,
    BLUE = 3,
}

def light(c: Color, loud: bool) -> str {
    match c {
        case Color.RED if loud:
            return "STOP";
        case Color.RED:
            return "stop";
        case Color.GREEN | Color.BLUE:
            return "go";
    }
}

with entry {
    print([light(c, True) for c in Color], light(Color.RED, False));
}
```

```output
['STOP', 'go', 'go'] stop
```

## Int-typed enums

`enum Name: int` declares an enum whose members are ints as well as
members. A member is used where an `int` is: in arithmetic, and in
comparisons with ints and with each other. Members order by their values,
among themselves as with ints: `sorted`, `list.sort`, `min` and `max` take
a list of them, and a list of `any` that holds them beside ints.

```jac
enum Status: int {
    OK = 200,
    NOT_FOUND = 404,
}

def is_error(s: Status) -> bool {
    return s >= 400;
}

with entry {
    s = Status.NOT_FOUND;
    print(s.name, s.value, s == 404, s + 1, int(s), is_error(s));
    print(Status.OK < Status.NOT_FOUND, Status(200).name);
    print(s, f"{s}", repr(s));
    ranked = [Status.NOT_FOUND, Status.OK];
    print(sorted(ranked), min(ranked), max(ranked));
}
```

```output
NOT_FOUND 404 True 405 404 True
True OK
404 404 <Status.NOT_FOUND: 404>
[<Status.OK: 200>, <Status.NOT_FOUND: 404>] 200 404
```

An int-typed member prints as its number (`str`, `print` and f-strings),
and `repr` still names it. Held as an `any` it is an `int` to `isinstance`,
and `json.dumps` writes it as its number.

## Str-typed enums

`enum Name: str` declares an enum whose members are strs as well as
members. A member is used where a `str` is: given to a `str` parameter or
variable, joined, compared and ordered with strs and with each other,
measured, indexed, sliced and iterated, and asked for a str's methods.
Every member is given a str literal for its value (E1001 otherwise).

```jac
enum Severity: str {
    LOW = "low",
    HIGH = "high",
}

def shouted(s: str) -> str {
    return s.upper();
}

with entry {
    s = Severity.HIGH;
    print(s, f"{s}!", repr(s), s.name, s.value);
    print(s == "high", s + "er", shouted(s), s.title(), len(s), s[0], "ig" in s);
    print(s is Severity("high"), Severity["LOW"] < s, max(Severity.LOW, s));
    held: any = s;
    print(held == "high", isinstance(held, str), repr(held));
}
```

```output
high high! <Severity.HIGH: 'high'> HIGH high
True higher HIGH High 4 h True
True False low
True True <Severity.HIGH: 'high'>
```

A str-typed member prints as its value (`str`, `print` and f-strings), and
`repr` still names it. It stays its enum's member wherever its type says so,
or an `any` or a union holds it: there `repr` names it, `is` tells it from another
member, and `json.dumps` writes it as its value. Where a `str` is declared
(`words: list[str] = [s]`) what is held is the str.

Members of two str-typed enums with one value are equal, as the strs they
are, and are never the same member.

A base list (`enum B(IntEnum)`) is refused (E5090), so there are no flag enums.

## Sized integer values

A sized integer type through 64 bits fixes the width and signedness of
`.value`. The enum stays closed. Looking up a number that no member has
raises `ValueError`, even when the number fits the declared width.

```jac
enum Code: u64 {
    First = 9223372036854775808,
    Next,
}

with entry {
    print(Code(Code.Next.value).name, Code.First.value, Code.Next.value);
}
```

```output
Next 9223372036854775808 9223372036854775809
```

Like a plain enum, `Code` keeps its own identity. Use `Code.Next.value`
for arithmetic. Both explicit and automatic values must fit the declared
type. Add `@open_enum` when unnamed values are valid too.

## Open enums

`@open_enum` (from `jaclang.comptime`) before an enum whose value type is an
integer type (`int`, a sized one such as `u8`, or none written, which is
`int`) makes it **open**: it holds every value of that type, as a C or C++
enum does. A member is a name for one value; a value no member names is a
value of the enum all the same.

```jac
import from jaclang.comptime { open_enum }

@open_enum
enum Opcode: u8 {
    NOP = 0,
    HALT = 1,
    STOP = 1,
}

def decoded(op: Opcode) -> str {
    match op {
        case Opcode.NOP:
            return "nop";
        case Opcode.HALT:
            return "halt";
        case _:
            return "unknown";
    }
}

with entry {
    op = Opcode(5);
    print(op, repr(op), op.value, op == Opcode(5), Opcode(0) is Opcode.NOP);
    try {
        print(op.name);
    } except ValueError as e {
        print("ValueError:", e);
    }
    try {
        Opcode(300);
    } except ValueError as e {
        print("ValueError:", e);
    }
    print(
        [m.name for m in Opcode],
        len(Opcode),
        Opcode["STOP"],
        [decoded(Opcode(k)) for k in range(3)],
    );
}
```

```output
Opcode(5) Opcode(5) 5 True True
ValueError: 5 is not a valid Opcode
ValueError: 300 is not a valid Opcode
['NOP', 'HALT'] 2 Opcode.HALT ['nop', 'halt', 'unknown']
```

- **Its representation is its value**: two values are equal, and hash, when
  their numbers are, so `Opcode(0) is Opcode.NOP`.
- **`E(v)` is the value `v`**, named or not; one its type cannot hold
  (`Opcode(300)` of a `u8`) is `ValueError`, as `E(v)` of a closed enum is
  for a value it has not. `v` is an `int`, or a value of the enum's own type
  that an `int` cannot hold (a `u64` of an `enum Flags: u64`), taken as it is.
- **A value no member names prints as `Opcode(5)`** (`str` and `repr`), its
  `.value` is its number and its `.name` raises `ValueError`. A named value
  prints as any enum's member does.
- **Iteration, `len`, `in` and `E["NAME"]` are of the named members**, aliases
  as above.
- **It is a plain enum otherwise**: not compared or computed with ints, so it
  has no bit operators (`a | b` is E1110), and `.value` gives the number.
  A `match` over an open enum covers it only with `case _:` or a capture,
  as it holds values no member names (see
  [above](#a-match-that-names-every-member)).
- It is built natively and on wasm32, and in a `cpython` space (an
  `enum.Enum` whose `_missing_` makes the value no member names, once for its
  value) and a JavaScript one, with the same output. A C++ library's enum is
  one ([C modules](../interop/c-modules.md)): its interface passes a value to
  C++ and takes one back as its integer. An enum a program declares does not
  cross to C yet.

## Methods

A function for an enum's members is written inside the enum, in a `with
entry` block after the members. It takes the member as an explicit first
parameter, `self`, typed as the enum (`self: Self`, or the enum's name), and
is called on a member. In its signature and its body `Self` is the enum, and
`Self.HIGH` one of its members. A `static def` there takes no member and is
called through the enum, `Level.parsed("high")`.

```jac
enum Level {
    LOW = 1,
    HIGH = 2,

    with entry {
        def weight(self: Level) -> int {
            return self.value * 10;
        }

        def next(self: Self) -> Self {
            return Self.HIGH if self == Self.LOW else Self.LOW;
        }

        def label(self: Level, prefix: str = "level") -> str {
            return f"{prefix} {self.name.lower()}";
        }

        static def parsed(text: str) -> Self {
            return Level.HIGH if text == "high" else Level.LOW;
        }
    }
}

with entry {
    l = Level.LOW;
    print(l.weight(), l.next(), l.next().next(), l.label(), Level.HIGH.label(prefix="is"));
    print(Level.parsed("high"), Level.parsed("x").weight());
}
```

```output
10 Level.HIGH Level.LOW level low is high
Level.HIGH 10
```

The block also accepts typed `comptime` declarations. Like methods, they
share the enum's namespace. A duplicate name is E0077. Other statements
in the block are refused (E5090).

### Compile-time members

Use a compile-time member to name a default or a value that belongs to the
type. `Self` names the declaring type in both the annotation and the
initializer. This also works on an enum whose members hold fields.

```jac
enum Mode {
    Slow,
    Fast,

    with entry {
        comptime DEFAULT: Self = Self.Fast;
    }
}

with entry {
    print(Mode.DEFAULT.name, Mode.DEFAULT is Mode.Fast, len(Mode));
}
```

```output
Fast True 2
```

Only variants participate in iteration, name lookup and exhaustive matching.
For example, `Mode["DEFAULT"]` raises `KeyError`.

A `__str__` declared in the block is what `str`, `print` and an f-string give
of a member, and a `__repr__` what `repr` gives, and so what a list, a dict or
an `any` holding the member shows, on every host. Each takes the member alone
and returns a `str` (E1200 otherwise). As in Python, a `__repr__` alone leaves
`str` as it was.

```jac
enum Light {
    RED,
    AMBER,

    with entry {
        def __str__(self: Light) -> str {
            return "stop" if self == Light.RED else "wait";
        }

        def __repr__(self: Light) -> str {
            return f"Light({self.value})";
        }
    }
}

with entry {
    l = Light.AMBER;
    print(l, f"[{l}]", repr(l), [Light.RED, l]);
}
```

```output
wait [wait] Light(2) [Light(1), Light(2)]
```

## Sums: members that hold fields

A member may hold fields, declared in parentheses after its name as a struct's
are, each a name, a type and an optional default. An enum any of whose members
holds fields is a **sum**: a value of it is one of its members, with that
member's fields. A member with no fields is a value of it too.

```jac
enum Shape {
    Circle(r: float),
    Rect(w: float, h: float),
    Empty,
}

def area(s: Shape) -> float {
    match s {
        case Shape.Circle(r=r):
            return 3.0 * r * r;
        case Shape.Rect(w, h):
            return w * h;
        case Shape.Empty:
            return 0.0;
    }
}

with entry {
    shapes = [Shape.Circle(r=1.0), Shape.Rect(2.0, 3.0), Shape.Empty];
    print(
        [area(s) for s in shapes],
        shapes[0],
        shapes[0] == Shape.Circle(1.0),
        shapes[2] == Shape.Empty,
    );
}
```

```output
[3.0, 6.0, 0.0] Shape.Circle(r=1.0) True True
```

A sum has a tag identifying its member and the fields of that member.
Native, JavaScript and CPython spaces all use the same value semantics.
Assigning, passing by value, returning or storing a sum copies it as a
[struct](structs.md). Given `b = a;`, changing `b.r` inside a
`Shape.Circle` case leaves `a.r` alone. A nested struct also copies by
value. A field holding an object reference still refers to the same object.

Native code stores a 4-byte tag followed by space for the largest member,
laid out as C lays out a tag followed by a union of structs. JavaScript and
CPython use private tagged records. Their storage has no foreign ABI
guarantee.
- **Making one**: `Shape.Circle(r=1.0)` or by position, `Shape.Circle(1.0)`,
  checked as a struct's construction is, a field with a default left out as
  it may be. A member with no fields is `Shape.Empty`, with no parentheses.
- **Reading one**: a `match` whose cases are class patterns on its members,
  `case Shape.Circle(r=x):`, `case Shape.Rect(w, h):`, with sub-patterns,
  guards, `|` and `as` as class patterns have them, and `case Shape.Empty:`
  for a member with no fields (see [Pattern matching](pattern-matching.md#sums)).
  In such a case the subject, and a name `as` binds, is narrowed to that
  member, and its fields are read through it (`s.r`). A nested sum pattern
  also narrows the matched field. In `case Pair.Both(Label.Mark(_), _):`,
  the guard and body can read `pair.left.name` directly from the original
  `pair`. The field must keep that member throughout the case. Assigning
  to `pair` or `pair.left` prevents this narrowing, as does an alternative
  that can match a different member. Outside such a case a
  member's field is not read (E1030). Over an `any` or a union, a value that
  is no instance of the sum matches none of its cases.
- **A `match` whose subject is a sum covers every member, or ends with a case
  that takes what is left** (`case _:` or a capture); one that does not is
  E1292, which names the members left out. A case covers its member when it
  has no guard and its sub-patterns take every value. Several unguarded
  cases can also cover a member together. For fields that hold sums, the
  checker considers each combination of their members. Matching both
  `Pair.Both(Label.Blank, _)` and `Pair.Both(_, Label.Blank)` still leaves
  `Pair.Both(Label.Mark(_), Label.Mark(_))` uncovered.
- `==` and `!=` compare the member and then its fields, as a struct's equality
  compares its fields, and a sum is hashed likewise, so it is a dict's key or a
  set's member where its fields hash. `str` and `repr` give `Shape.Circle(r=1.0)`
  and `Shape.Empty`.
- **A sum's attributes are its methods and, where a case narrows it, its
  member's fields.** It has no `.name` of its own, so a member may hold a field
  named `name` (`Tag(name: str)`), and a program that wants the member's name
  matches. `s.name` outside such a case is E1030, as any field is.
- A sum has no `.value`, and is not iterated, measured with `len`, called or
  looked up by name (`Shape(1)`, `Shape["Empty"]`, E1184). `members(Shape)` of
  `jaclang.comptime` gives its members at compile time, as any enum's, each
  with its `.name`.
- Write methods in a sum's body as in any enum's. A parameter `self: Self`
  receives a copy. To change the caller's value, write `self: &mut Self`.
- **A member's field is written in place where the subject is narrowed to
  it**, `case Shape.Circle(): s.r = 2.0;`, exactly where it may be read, as a
  struct's field is written: what the field held is let go of, and the value
  `s` names holds the new one (an assignment of `s` whole ends the narrowing,
  for writing as for reading). Elsewhere it is E1030.

### Generic sums

Type parameters in brackets after an enum's name make a generic sum, as they
make a [generic class](generics-classes.md). A use of a member finds the type
arguments from the fields it is given, or from the type the place that takes
it wants, or takes them as written; each set of arguments is an instance of
its own, laid out for its types, as a generic struct's is.

```jac
enum Maybe[T] {
    Some(value: T),
    Nothing,

    with entry {
        def present(self: Maybe[T]) -> bool {
            match self {
                case Maybe.Some():
                    return True;
                case Maybe.Nothing:
                    return False;
            }
        }
    }
}

def first_word(words: list[str]) -> Maybe[str] {
    if len(words) == 0 {
        return Maybe.Nothing;
    }
    return Maybe.Some(words[0]);
}

with entry {
    none: Maybe[int] = Maybe.Nothing;
    print(Maybe.Some(3), none == Maybe[int].Nothing, Maybe.Some(1).present());
    print(first_word(["hi", "there"]), first_word([]));
}
```

```output
Maybe.Some(value=3) True True
Maybe.Some(value='hi') Maybe.Nothing
```

A sum's type parameter takes a bound as a generic class's does: by a class,
the type given derives from it (E1053 otherwise), and by an interface, the sum
is checked where it is declared against its bounds and copied for each type it
is given, which must conform (E1283).

### Shared borrows in members

A member can borrow a record through a field such as `item: &T`. Copying
the sum keeps that reference. The record must live until the last use of
every copy that borrows it.

```jac
struct Gauge {
    has n: int;
}

enum Selection[T] {
    Found(item: &T),
    Missing,
}

def select_gauge(g: &Gauge) -> Selection[Gauge] {
    return Selection.Found(&g);
}

with entry {
    gauge = Gauge(42);
    selected = select_gauge(&gauge);
    other = selected;
    match other {
        case Selection.Found():
            print(other.item.n);
        case _:
            print("missing");
    }
    gauge.n += 1;
    print(gauge.n);
}
```

```output
42
43
```

Moving the increment before the match would change the gauge while
`other` still borrows it (E1303). Assigning through `other.item.n` would
write through a shared borrow (E1320). Returning a selection that borrows
a local gauge would let its reference escape (E1306).

E5090 rules out a compile-time value parameter on a sum, a `Callable` or
`&mut` field of a member, and a sum in a [kernel](../accel/kernels.md).

## What is rejected

| Code | When |
|---|---|
| E0002 | A member without its comma |
| W3005 | Empty parentheses: `enum Color() {` |
| E0077 | Two members with one name |
| E1030 | `Color.PINK`, a member the enum does not have; assigning a member or its `value` |
| E1001 | A value that is not a member where the enum is wanted: `c: Color = 1`, and `s: Severity = "low"` for a str-typed one; a member of a str-typed enum whose value is not a str literal, or that has none |
| E1110 | A member of a plain enum compared or computed with an int, or ordered with `<` where the enum does not conform to `Ordered` |
| E5090 | A value that is not an int or str literal (`X = 1 + 1`, `X = 1.5`); a value type outside `int`, `str` and sized integers through 64 bits; a base list; a statement other than a `def` in the body; of a sum, what [Sums](#sums-members-that-hold-fields) lists as not built |
| E1492 | `@open_enum` of what is no enum whose value type is an integer type: a str-typed enum, a sum, a class |
| E1126 | An enum member whose value its type cannot hold (`X = 300` of a `u8`) |
| W3005 | Empty parentheses after a member: `Empty(),` is `Empty,` |
| E2107 | A sum gives a member a value (`A(x: int) = 1`) or has a value type (`enum S: int`) |
| E1501 | A member's field holds the sum itself in place, directly or through a struct |
| E1292 | A `match` over a sum leaves members out, with no case that takes what is left |
| E1183 | A member that holds fields named without its parentheses: `Shape.Circle` as a value, `case Shape.Circle:` |
| E1030 | A member's field read or written outside a case that matches it; `.value` or `.name` of a sum |
| E1184 | A sum called (`Shape(1)`) or looked up by a member's name (`Shape["Empty"]`); a generic sum's member matched over a subject that does not say which instance it is (an `any`) |

```jac
# expect: E0002
enum Color { RED, GREEN }
```

```jac
# expect: E5090 x3, E0077
enum Size {
    SMALL = 1 + 1,
    HALF = 0.5,
    LARGE = 4,
    LARGE = 5,
}

enum Name: float {
    A = 1,
}
```

```jac
# expect: E1001 x2
enum Mood: str {
    GLAD,
    SAD = 2,
}
```

```jac
# expect: E1030, E1001, E1110 x2
enum Color {
    RED,
    GREEN,
}

with entry {
    print(Color.PINK);
    c: Color = 1;
    print(Color.RED + 1, Color.RED < Color.GREEN);
}
```

A sum's declaration errors are reported as the program's declarations are
read:

```jac
# expect: E2107 x2, E1501
enum Valued {
    A(x: int) = 1,
    B,
}

enum Typed: int {
    A(x: int),
    B,
}

enum Holds {
    Here(inner: Holds),
    Nil,
}
```

Then the errors of its uses:

```jac
# expect: E1292, E1183 x2, E1030 x2, E1184
enum Shape {
    Circle(r: float),
    Rect(w: float, h: float),
    Empty,
}

def area(s: Shape) -> float {
    match s {
        case Shape.Circle(r=r):
            return r;
        case Shape.Rect(w, h) if w > 0.0:
            return w * h;
    }
    return 0.0;
}

def wrong(s: Shape) -> float {
    made = Shape.Circle;
    match s {
        case Shape.Circle:
            return 1.0;
        case _:
            return s.r;
    }
}

with entry {
    print(Shape.Circle(1.0).value, Shape(1));
}
```

## Differences from Python and from the reference design

- **In Python an enum is a class deriving from `Enum`, `IntEnum`, `StrEnum`
  or `Flag`; here it is the `enum` declaration**, `: int` is what `IntEnum`
  is and `: str` what `StrEnum` is. There are no flags.
- **In Python a `StrEnum` member needs no value (`auto()` gives its name in
  lower case); here every member of a str-typed enum is given its str.**
- **In Python a `StrEnum` member held in a `list[str]` is still the member;
  here a `str` slot holds the str it is**, as an `int` slot holds an
  int-typed member's int.
- **In Python a member's value is any expression; here it is an int or str
  literal.**
- **In Python `Color.RED == 1` is `False`; here it is a compile-time
  error** for a plain enum, and `True` only for an int-typed one.
- **Auto values start at 1**, as Python's `auto()` does.
- **In the reference design the last member needs no comma; here every member has one.**
- **Methods live in a `with entry` block and write `self` out**, unlike an
  archetype's methods.
- **Python and the reference design have no sums**: a Python program writes a
  class for each member and a union of them, with `match` unchecked for
  members left out. A sum is Rust's enum and C's tagged union.

## See also

- [Archetypes](archetypes.md): types with fields.
- [Pattern matching](pattern-matching.md): `match` on members, and on a
  sum's members with their fields.
- [Structs](structs.md): values held in place, which a sum is too.
- [Reflection](reflection.md): `members(E)` and `kind(E)` at compile time.
