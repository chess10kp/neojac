---
description: The struct archetype, a value held in place and copied where it goes: how it is declared and made, what copying means, how fields and methods reach it in place, equality, how it conforms to interfaces, and a union, a struct whose fields share their memory.
keywords: struct, value type, held in place, temporary copy, union declaration, C union
---
# Structs

`struct` declares a value. A struct is held in place where it is stored,
copied where it is assigned, passed, returned or stored, and laid out as C
lays it out. The other archetypes (`obj`, `node`, `edge`, `walker`, see
[Archetypes](archetypes.md)) declare references: assigning one of those
gives a second name for the same object, and assigning a struct gives a
second struct.

```jac
struct P {
    has x: float = 0.0,
        y: f32 = 0.0;

    def norm2 -> float {
        return self.x * self.x + float(self.y * self.y);
    }

    def shift(d: float) {
        self.x += d;
    }
}

obj Body {
    has at: P = P(),
        name: str = "";
}

def moved(p: P) -> P {
    p.x += 1.0;
    return p;
}

with entry {
    a = P(x=1.0);
    b = a;
    b.x = 5.0;
    a.shift(0.5);
    o = Body();
    o.at.y = 2.0;
    print(a, b);
    print(moved(a).x, a.x);
    print(o.at, a.norm2());
}
```

```output
P(x=1.5, y=0.0) P(x=5.0, y=0.0)
2.5 1.5
P(x=0.0, y=2.0) 2.25
```

`b = a` copied the struct, so `b.x = 5.0` left `a` as it was. `moved(a)`
changed its own copy. `o.at.y = 2.0` wrote into the object `o`, where its
`P` is held.

## Syntax

A struct is an archetype whose keyword is `struct`:

```ebnf
archetype ::= decorators "async"? ("union" | "struct" | "class" | "walker" | "edge" | "obj" | "node") access_tag NAME ("as" NAME)? ("[" type_params "]")? ("(" inherit_list ")")? (":" pipe "-->" pipe)? where_clause? ("{" archetype_member* "}" | ";")
```

Its body has fields (`has`, see [Fields](fields.md)) and methods, as an
`obj`'s does. `struct` is a keyword only where a declaration starts
(`struct P {`, `struct:pub P {`). Anywhere else it is a name, so Python's
`struct` module imports and is used as before, and a variable may be called
`struct`.

## Making one

A struct is made by calling its name with its fields, by name or in order;
the rest take their defaults. It declares no `init` and no `postinit`
(E1502): a struct is made from its fields and nothing else.

```jac
struct P {
    has x: float = 0.0,
        y: f32 = 0.0;
}

with entry {
    print(P(1.0, 2.0), P(y=3.0), P());
}
```

```output
P(x=1.0, y=2.0) P(x=0.0, y=3.0) P(x=0.0, y=0.0)
```

In a native program, `make = P;` lets you call `make(y=3.0)` with the
same field checks and defaults. A generic factory can infer its type
arguments at the call. If you use `make: any = P;`, Jac checks the
arguments at run time. Such a call requires a concrete layout. For
example, `type(pair)` supplies the specialization of an existing pair.
An unbound generic, a struct carrying a loan, an overlaid record,
a record with bit-fields or a type with protected native storage raises
`TypeError` when called through `any`.

## Layout

Each field is at the first offset its alignment allows, as in a C struct
with the same fields in the same order: a `bool` is a byte, an `f32` four
bytes, an `i16` two, a `float` eight. A struct field of a struct type is
held inside it. So `P` above is 16 bytes: `x` at 0, `y` at 8, and padding
to its 8-byte alignment. `@align(n)` raises a struct's alignment, and `@packed` or
`@packed(n)` lays its fields out with no padding, or each at most `n`-aligned, as C's packed
records are (see [Decorators](decorators.md#packed)).

A struct never holds itself (E1501): a field of its own type would have no
size.

### Bit-fields

A width after a field's type makes it a **bit-field**. For example, `has ready: u32: 1`
corresponds to C's `unsigned ready : 1;`. The field needs an integer type or `bool` wide
enough for its bits (E2263) and an integer literal for its width (E0181). Reads extend
the sign of signed fields. Writes truncate to the field width and preserve neighboring
bits. Structs, unions and C records can have bit-fields (E2262). A field can use
the full width of its type, including all 128 bits of an `i128` or `u128`. For
packed layouts see [C bit-fields](../interop/c-libraries.md#bit-fields-and-arrays).

A bit-field named `_` reserves space. For example, `has _: u32: 4;` takes four bits.
A struct may contain several such fields. They take no constructor arguments (E2265)
and cannot be read as `s._` (E1030). Only an unnamed field can have width zero (E2264).
Without a width, `_` is an ordinary field.

Jac uses the target's C layout. A bit-field that would cross the end of its storage
unit starts in the next one. For example, the byte following `has ready: u32: 1`
at the start of a struct has offset 1 on Linux and macOS, and offset 4 on Windows.

- Windows and UEFI reserve a whole storage unit per run of bit-fields of the same
  storage size. Changing size or adding an ordinary field ends the run. A zero-width
  field aligns the next field to its declared type only when it ends an active run.
- On the other targets, `has _: u32: 0;` moves the next field to a four-byte
  boundary. On Linux AArch64, unnamed fields also contribute to struct alignment.

```jac
import from jaclang.comptime { sizeof }

struct Flags {
    has ready: u32: 1 = 0,
        kind: u32: 3 = 0,
        _: u32: 4,
        level: i32: 5 = 0,
        _: u32: 0,
        after: u8 = 0;
}

with entry {
    f = Flags(ready=1, kind=5, level=-3, after=7);
    f.kind = 9;
    print(f.ready, f.kind, f.level, f.after, sizeof(Flags));
}
```

```output
1 1 -3 7 8
```

`kind` is three bits wide, so 9 is stored as 1, as C truncates it; `level` is signed and reads
-3; the padding and the unit `_: u32: 0` closes put `after` at byte 4, and the struct is 8 bytes.

A bit-field has no address (E1154). Bit-fields are native: in a `cpython` or JavaScript space
they are E5090.

### C function pointers

A field of a `Callable` type holds C's function pointer, the function's address, as a C record's
field does ([C libraries](../interop/c-libraries.md#callbacks)), and the struct stays plain data:
copied byte for byte, held in C memory, given to C by `addressof`. Writing the field takes a named
function, a lambda that captures nothing (`o.run = lambda (n: int) -> int { return n * 7; };`),
`None` (C's `NULL`) or `Callable[[P], R](p)` of an address (E1195 otherwise); reading it
gives a function value that calls the address. `Callable[[P], R] | None` says the pointer may be
null; its signature is one C has (E1152). Two structs compare equal where their pointers hold the
same address.

An `array[Callable[[P], R] | None, N]` holds `N` of them: in a struct, a C record, a `glob` or a
local, made zeroed (every item `None`) or from its items, each a named function or `None`. An item
is read and written as such a field is, and `addressof(a[i])` is a `ptr[Callable[[P], R] | None]`
to it, as `addressof(s.f)` is to a field.

```jac
import from jaclang.comptime { sizeof }

def twice(x: i32) -> i32 {
    return 2 * x;
}

def thrice(x: i32) -> i32 {
    return 3 * x;
}

struct Ops {
    has run: Callable[[i32], i32] | None = None,
        n: i32 = 0;
}

glob steps: array[Callable[[i32], i32] | None, 3] = array[Callable[[i32], i32] | None, 3](
    twice, None, thrice
);

with entry {
    o = Ops(run=twice, n=4);
    print(o.run(o.n), sizeof(Ops));
    o.run = thrice;
    last = steps[2];
    if last is not None and steps[1] is None {
        print(o.run(o.n), last(7));
    }
}
```

```output
8 16
12 21
```

Function pointers are native: in a `cpython` or JavaScript space they are E5090.

## Copies

A struct is copied when it is

- assigned to a variable (`b = a`) or a field (`o.at = a`),
- passed as an argument: the parameter is the callee's own copy,
- returned: the caller gets a value of its own,
- stored in a container or taken out of one (see
  [Where structs are held](structs-storage.md) and
  [Packed lists](packed-lists.md)).

A copy of a struct that holds references (`has name: str`, a list, an
object) refers to what the original does, as a copy of an object's field
would: the struct is copied, and what it points to is shared.

```jac
struct Named {
    has name: str = "",
        tags: list[str] = [];
}

with entry {
    n = Named(name="a");
    m = n;
    m.name = "b";
    m.tags.append("t");
    print(n, m);
}
```

```output
Named(name='a', tags=['t']) Named(name='b', tags=['t'])
```

## Places

A field of a struct is reached in place. `o.at.y = 2.0` writes into the
object `o`; `p.at.y += 1.0` into the variable `p`; `ps[1].x = 5.0` into a
list's element.

- **A method takes `self` as the place it is called on.** A method that
  assigns to a field of `self` changes that variable, field or element:
  `a.shift(0.5)` changes `a`.
- **`&mut p` lends the variable itself** to a parameter declared `&mut P`,
  which then changes the caller's struct. See [Borrows and owned places](ownership-borrows.md).
- **A local declared `&` or `&mut` of a struct is the place it lends**, as
  a parameter is: `at: &mut P = &mut o.at` reaches `o.at` itself, so
  `at.x += 1.0` changes it, and `at = P(...)` writes it whole. Assigning it
  `&x`, `&mut x` or a call that gives a borrow binds it to that place
  instead. It may lend a struct local, in a function or in module code:
  after `r: &mut P = &mut a`, `r.x -= 3.0` changes `a`, judged as a borrow
  of an `own` value is ([Borrows](ownership-borrows.md#borrows)). A local
  with no borrow annotation holds a copy. A closure can use a borrowed
  local while the borrow is live. Wait until the closure's last use before
  binding the local to another place
  ([Closures over a borrowed struct](ownership-borrows.md#closures-over-a-borrowed-struct)).
- **A function declared `-> &mut P` or `-> &P` gives the place**, not a
  copy: `def lend_at -> &mut P { return &mut self.at; }`. Its call is a
  place, so `b.lend_at().scale(10.0)` changes `b.at`; assigned to a local
  with no borrow annotation, it is copied.
- **A temporary copy is no place.** What a call gives, an item of a tuple
  and a struct read out of an `any` are copies nothing else holds. Writing
  a field of one, calling a method that changes it on one, or lending it
  with `&mut` would change only the copy, and is an error (E1504). Assign
  it to a variable and change that.

```jac
struct P {
    has x: float = 0.0;
}

def reset(p: &mut P) {
    p = P(x=-1.0);
}

def bump(p: &mut P) {
    p.x += 1.0;
}

obj Body {
    has at: P = P();

    def lend_at -> &mut P {
        return &mut self.at;
    }
}

with entry {
    a = P(x=1.0);
    bump(&mut a);
    print(a);
    reset(&mut a);
    r: &mut P = &mut a;
    r.x -= 3.0;
    print(a);
    b = Body();
    at: &mut P = b.lend_at();
    at.x += 1.0;
    at = P(x=at.x * 2.0);
    copy = b.lend_at();
    copy.x = 50.0;
    b.lend_at().x += 0.5;
    print(b.at, copy);
}
```

```output
P(x=2.0)
P(x=-4.0)
P(x=2.5) P(x=50.0)
```

## Equality, hashing and None

- `==` compares fields. A NaN equals nothing, so a struct with a NaN field
  does not equal itself.
- `is` compares references, and a struct is none: `a is b` is an error
  (E1503). Compare with `==`.
- A struct compared by its fields (one with no `__eq__` of its own) is
  hashed by them, as the tuple of its fields is, so it is a dict's key or a
  set's member. A field that is not hashable (a list) raises `TypeError`
  where the struct is hashed, as a tuple's item does. A struct with a NaN
  field equals nothing, so it is never found again.
- A struct is never `None`. `P | None` is an optional struct: an `any`
  holding a struct or `None`. A field read through it (`p.x`) has the
  field's type, as a read through a union of structs that all declare it
  does.

```jac
struct P {
    has x: float = 0.0,
        y: int = 0;
}

with entry {
    a = P(x=1.0);
    print(a == P(x=1.0), a != P(x=2.0));
    nan = P(x=float("nan"));
    print(nan == nan, nan in {nan: 1});
    seen = {a: "first"};
    print(seen[P(x=1.0)], hash(a) == hash(P(x=1.0)));
    q: P | None = None;
    print(q);
    q = a;
    print(q);
}
```

```output
True True
False False
first True
None
P(x=1.0, y=0)
```

## Interfaces

A struct lists the interfaces it conforms to in its parentheses
(`struct Circle(Shape)`) and inherits nothing: a base that is a struct, or
an archetype with fields or code, is an error (E1500). See
[Interfaces](interfaces.md).

A struct is not a reference to an object, so it is not given where an
object type is wanted (E1505). It reaches an interface it conforms to in two
ways:

- **Through a compile-time type parameter bounded by the interface**
  (`def total[T: Shape](s: T)`), its methods called directly.
- **As a `dyn` of the interface** (`s: dyn Shape = c`): a copy of it in a
  box, as an `any` holds one, with the interface's methods dispatched on
  that copy. Nothing changes the copy, so a struct whose method the
  interface requires changes it is no `dyn` of that interface (E1562).

```jac
obj Shape {
    def area -> float abst;
}

struct Circle(Shape) {
    has r: float = 1.0;

    def area -> float {
        return 3.0 * self.r * self.r;
    }
}

def total[T: Shape](s: T) -> float {
    return s.area();
}

with entry {
    c = Circle(r=2.0);
    s: dyn Shape = c;
    print(total(c), s.area());
}
```

```output
12.0 12.0
```

## Ownership marks

A struct is a value. Its binding cannot have an `own`, `lin` or `imm`
mark (E1507). A struct field cannot be an exclusive owner (E1506) because
copying the struct would duplicate that ownership.

A field can hold a frozen reference, for example `has rows: imm list[str];`.
Each copy of the struct keeps the same list alive, including a list made
inside the constructor call. Replacing the field in one copy with a fresh
or already frozen list leaves the other copies pointing to the original.
Writing through the shared reference is E1309. See [Ownership](ownership.md) for the rules on freezing a value.

`&` and `&mut` lend a struct's place as
they lend any. A field may be a borrow (`has src: &str;`): the struct then
carries what it borrows, has no default for that field, and goes only where a
borrow may ([A struct that holds a borrow](ownership-borrows.md#a-struct-that-holds-a-borrow)).

## Unions

`union` declares a struct whose fields all start at its first byte, as a C union's do: its size
is its largest field's, rounded up to its largest alignment. Writing one field and reading another
reads the same bytes as the other field's type.

```jac
union Word {
    has whole: u32,
        half: u16,
        ratio: f32;
}

with entry {
    a = Word(whole=u32(0x3f800000));
    print(a.ratio, a.half, Word().whole);
    a.half = u16(1);
    print(a.whole);
}
```

```output
1.0 0 0
1065353217
```

The output is a little-endian machine's, which every target neojac builds for is.

- **It is made zeroed, then from at most one field, given by name** (E2260 otherwise).
  `Word()` is all zero bytes.
- **Its fields take no default** (E2261): there is no one field whose default would stand.
- **Every other rule is a struct's**: it is copied where it goes, compared and hashed by its
  bytes' fields, and held in place in an `obj`, a list or C memory.
- **A C header's `union`** is bound as a union by an import of C, and a union is passed to C by
  address ([C modules](../interop/c-modules.md#what-jac-binds-from-the-headers)).
- **`union` is a word only where a declaration starts**, as `struct` is.
- A union is native: in a `cpython` or JavaScript space it is E5090.

## What is rejected

A declaration's errors are reported first, as the program's declarations are
read:

```jac
# expect: E1500, E1501, E1502, E1506
obj Base {
    has y: int = 0;
}

struct FromObj(Base) {
    has z: int = 0;
}

struct Nest {
    has inner: Nest;
}

struct WithInit {
    has x: int = 0;

    def init(x: int) {
        self.x = x;
    }
}

struct Owning {
    has name: own str = "";
}
```

Then the errors of its uses:

```jac
# expect: E1503, E1504 x3, E1505, E1507
obj Base {
    has y: int = 0;
}

struct P {
    has x: float = 0.0;

    def shift(d: float) {
        self.x += d;
    }
}

def made -> P {
    return P();
}

def lend(p: &mut P) {
    p.x = 0.0;
}

def kept(p: own P) -> float {
    return p.x;
}

with entry {
    a = P();
    b = P();
    print(a is b);
    made().x = 3.0;
    made().shift(2.0);
    lend(&mut made());
    k: Base = a;
}
```

| Code | Meaning |
|---|---|
| E1500 | A struct lists a base that is not an interface. |
| E1501 | A struct has a field of its own type. |
| E1502 | A struct declares `init` or `postinit`. |
| E1503 | `is` or `is not` is applied to a struct. |
| E1504 | A field write, a changing method or `&mut` is applied to a temporary copy. |
| E1505 | A struct is given where a reference to an object is wanted. |
| E1506 | A struct's field is marked `own`. |
| E1507 | A binding of a struct is marked `own`, `lin` or `imm`. |
| E1562 | A struct is made a `dyn` of an interface that requires a method changing it. |
| E2260 | A union is made from more than one field, or from one given by position. |
| E2261 | A union's field has a default. |

```jac
# expect: E2260 x2
union Word {
    has whole: u32,
        half: u16;
}

with entry {
    print(Word(whole=u32(1), half=u16(2)).whole, Word(u32(1)).whole);
}
```

## Differences from Python and the reference design

- In Python every class instance is a reference: `b = a` then `b.x = 5`
  changes `a`. Here that is what `obj` does, and a `struct` is copied.
- The reference design has no `struct`: the word is an unexpected token there.
- In Python `import struct` names the standard module. It still does here:
  `struct` is a keyword only at the start of a declaration.

More on what holds a struct (an `any`, a tuple, a dict, C memory, a closure,
another host) is in [Where structs are held](structs-storage.md), and lists
of structs are in [Packed lists](packed-lists.md).
