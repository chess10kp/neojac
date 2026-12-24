---
description: Ownership states on parameters, fields and bindings (own, lin, imm, & and &mut), moves, borrows and what the borrow checker refuses, take and swap, and owned fields and containers.
keywords: ownership, own, lin, imm, mut, move, moved, owner, linear
grammar: ownership_prefix, ref
---
# Ownership

An ownership state says who is responsible for a value on the heap. A
binding marked `own` is the value's one owner, and assigning it elsewhere
moves the value; `&` and `&mut` lend a value without giving it up; `lin` is
an owner that must be passed on; `imm` is a value that never changes. The
checker proves the rules when the program compiles, and the compiler drops
an owned value at its owner's last use.

A binding with no state is managed: the program holds a counted reference,
as Python does (see [Memory](memory.md)). States are optional under the
`managed` and `rc` memory profiles, where a program uses them where they
help, and required under `nogc` (see
[The nogc contract](ownership-contract.md)).

```jac
obj Buffer {
    has n: int = 0;
}

def consume(b: own Buffer) -> int {
    return b.n;
}

def peek(b: &Buffer) -> int {
    return b.n;
}

def bump(b: &mut Buffer) {
    b.n += 1;
}

with entry {
    a: own Buffer = Buffer(n=1);
    b = a;
    a = Buffer(n=2);
    print("move and revive:", a.n, b.n);
    v1 = &a;
    v2 = &a;
    print("shared borrows:", peek(v1) + peek(v2));
    bump(&mut a);
    bump(&mut a);
    print("after two bumps:", a.n);
    print("consumed:", consume(a));
}
```

```output
move and revive: 2 1
shared borrows: 4
after two bumps: 4
consumed: 4
```

## Syntax

A state is written before a type, on a parameter, a field, a local or a
global:

```ebnf
ownership_prefix ::= ("own" | "lin" | "imm" | "&" "mut"?)?
```

An owner's type may be left to its value. Where a binding's type may be left
out (a local or a global given a value), `own` or `lin` may be written alone,
and the binding's type is then its value's:

```jac
obj Tag {
    has n: int = 0;
}

with entry {
    t: own = Tag(n=1);
    print(t.n);
}
```

`t: own = Tag(n=1);` is the owner `t: own Tag = Tag(n=1);` is, and
everything an `own Tag` is follows: the moves, the drop where its last use or
its scope ends, E1507 for a struct's value, E1637 for a managed place's. A
borrow and a frozen value need no such form, since `&x`, `&mut x` and `imm x`
are expressions whose type says the state: `&`, `&mut` and `imm` are always
written with a type (`r: & = a;` is a syntax error, E0005). A parameter, a
field and a result write their types. An owner given neither a type nor a
value (`x: own;`) is E2118, as a global given neither is. The rules are
`assignment` and `global_var` of [Variables](variables.md).

In an expression, `&x` and `&mut x` lend a value, `imm x` freezes one, and
`own (x)` makes an owner of a value leaving a region (see
[Regions](memory-regions.md)):

```ebnf
ref ::=
    dyn_type
    | ("own" | "imm") await_expr
    | "&" ("mut" await_expr | await_expr)
    | await_expr
```

A prefix `&` is a borrow however it is spaced: `&x`, `& x` and `&(x)` are
one borrow. A binary `&` is the bitwise and.

## The states

| State | Written | Meaning |
|---|---|---|
| owned | `own T` | The binding is the value's one owner. Assigning it to another binding, or passing it to an `own` parameter, moves the value: the first binding holds nothing until it is assigned again. The value is dropped at the owner's last use. |
| linear | `lin T` | An owner that must be consumed on every path: returned as `own`, or given to an `own` or `lin` parameter (E1305 otherwise). |
| immutable | `imm T` | A value nothing changes, deeply: a field written through it is E1309. `imm a` freezes an owner into one; a value something else may still write, such as a parameter its caller may alias, cannot be frozen (E1311). |
| shared borrow | `&T`, `&x` | Reads the value while its owner keeps it. Any number may be live at once. |
| mutable borrow | `&mut T`, `&mut x` | Reads and writes the value while its owner keeps it. Exclusive: no other borrow of it is live at the same time. |
| managed | no prefix | A counted reference, as in Python. |

A struct is a value its place holds, not a reference, so `own`, `lin` and
`imm` mark no binding of one (E1507); see [Structs](structs.md).

## Moves

- **Assigning an owner moves it**: after `b = a`, reading `a` is E1301
  until `a` is assigned again, which revives it.
- **Passing an owner to an `own` parameter consumes it.** A function that
  only reads takes a borrow (`&T`) instead.
- **A builtin that only reads borrows**: `hay.find("x")`, a slice,
  `hay.startswith(...)` and `len` leave an `own str` usable.
- **A function value may consume its argument**: `Callable[[own Buffer],
  int]`.
- **A method may consume its receiver**: `def into_total(self: own
  Counter)`. Its other methods are called through a borrow.
- **A walker owner is consumed by `spawn`**, which gives it back:
  `res = w spawn s`.
- **An owner given to a managed place is handed to the managed runtime**: passed to a parameter
  with no state, appended to a managed container, stored in a managed field or local, or the
  receiver of a method that keeps `self`
  ([Borrows](ownership-borrows.md#a-method-that-keeps-its-receiver)). From there
  it is counted, as any managed value is, and it is dropped, its `__del__` run, when its last
  reference goes.
- **A value whose drop runs code is not taken back out of a managed place** into an `own` local
  or an `own` or `lin` parameter (E1637): the owner would end it while the place still refers to
  it ([below](#values-whose-drop-runs-code-dropped-where-their-scope-ends)).

```jac
obj Guard {
    has name: str = "";

    def __del__ {
        print("  release", self.name);
    }
}

def look(g: Guard) -> str {
    return g.name;
}

def main {
    held: list[Guard] = [];
    g: own Guard = Guard(name="a");
    held.append(g);
    print("handed");
    held.clear();
    print("cleared");
    h: own Guard = Guard(name="b");
    print(look(h));
    print("looked");
}

with entry {
    main();
}
```

```output
handed
  release a
cleared
b
  release b
looked
```

```jac
obj Counter {
    has n: int = 0;

    def inc {
        self.n += 1;
    }

    def into_total(self: own Counter) -> int {
        return self.n * 100;
    }
}

def apply(f: Callable[[own str], int], s: own str) -> int {
    return f(s);
}

def size(s: own str) -> int {
    return len(s);
}

with entry {
    hay: own str = "ownership";
    print(hay.find("ship"), hay[0:3], hay.startswith("own"), hay);
    print(apply(size, hay));
    c: own Counter = Counter();
    c.inc();
    c.inc();
    print(c.into_total());
}
```

```output
5 own True ownership
9
200
```

## Borrows and owned places

`&x` and `&mut x` lend a value; a field or a container may own what it
holds, emptied with `take()` and exchanged with `swap()`. Both are on
[Borrows and owned places](ownership-borrows.md) (`neojac docs borrow`).

## lin and imm

```jac
obj Ticket {
    has id: int = 0;
}

obj Buffer {
    has n: int = 0;
}

def redeem(t: own Ticket) -> int {
    return t.id;
}

def issue(id: int) -> own Ticket {
    t: lin Ticket = Ticket(id=id);
    return t;
}

def settle(t: lin Ticket) -> int {
    return redeem(t) + 1;
}

with entry {
    t: lin Ticket = issue(7);
    print(settle(t));
    frozen: imm Buffer = Buffer(n=8);
    a: own Buffer = Buffer(n=9);
    d = imm a;
    print(frozen.n, d.n);
}
```

```output
8
8 9
```

Freezing checks where a value came from on every path. For example, if
`b: own Buffer = shared` takes a managed reference, another name might
still refer to that buffer. Both `imm b` and `d: imm Buffer = b` are E1311.
Assigning a fresh `Buffer()` to `b` on every path before freezing it is safe.
The same check applies to mutable fields of a newly built object.

A function can build a fresh local `list[str]` with `append` in a loop
and return it as `imm list[str]`. Reserving space and appending immutable
scalars leave the list unique. The list must have no aliases and freezing
must be its last use through the mutable binding. A direct call can supply
a fresh list too when each return builds a list literal of immutable
scalars. If even one return can give back an existing mutable list,
the caller cannot freeze the result.

When a function freezes an `own` or `lin` parameter, each caller must supply a
unique value, even through another function that forwards the parameter.
This requirement works for direct calls to free functions. A function
value cannot carry it (E5090), and a parameter with a default cannot
require it. If the compiler cannot establish a unique origin, for example
through a custom initializer or an opaque factory, it reports E1311.

A function that returns `imm Buffer` must give back a frozen value or one
it can freeze at the return. The caller can read the result and pass it
to another immutable parameter. Writing through the result or an alias
of it is E1309. A callback keeps this guarantee in its type, as in
`Callable[[], imm Buffer]`. A callback returning a mutable `Buffer`
cannot fill that slot, and the reverse is also an error.

A callback that takes an immutable buffer has type
`Callable[[imm Buffer], int]`. The same rules apply when calling a named
function, a lambda or a callback stored in a generic object. The caller
can pass an already frozen buffer, a fresh buffer or an owner that moves
into the call. An argument with a writable alias is E1311. A callback
with a writable parameter and one with an immutable parameter cannot
replace each other. Keep the callable type when passing it on. Erasing
a protected parameter or result to `any` loses the guarantee and is
rejected, including through a list of callbacks.

Use [`Iterator[imm Buffer]`](generators.md) to share frozen buffers. The
iterator can advance while every buffer it yields stays immutable. The
caller keeps this guarantee through `next`, a loop variable and a closure
that captures the variable. A fallback in `next(rows, fallback)` must also
be immutable or safe to freeze.

A comprehension keeps the same guarantee. Given `rows` of type
`Iterator[imm Buffer]`, `[row.n for row in rows]` produces a list of
numbers that you can edit. Collecting the rows themselves gives you
references to the original frozen buffers. Mutating one through the list
or a dictionary is E1309.

An `Iterator[Buffer]` promises writable buffers. Both `yield` and `yield from`
reject a frozen buffer in that position. You can still yield copied values
such as the integers of an immutable list.

A `do` expression can supply an immutable result when every path that
produces a value gives an already frozen value or one that can be frozen.
This includes the last expression and every named `break` carrying a
value. A single path returning a writable alias prevents the freeze.

A field declared `has value: imm Buffer;` follows the same rule. A writable
holder can replace the field with a fresh or already frozen buffer. Reading
the field keeps the buffer frozen, including after narrowing an optional
field to its present value.

Constructors and property setters check that an immutable argument can
be frozen. You can keep using an already frozen reference after storing
it. A getter returning `imm Buffer` preserves that guarantee, as does
a local bound by `with manager as value` when the manager's `__enter__`
returns `imm Buffer`.

In a generic object with `has value: T;`, the type `Box[imm Buffer]`
makes the stored buffer immutable. You can replace `box.value` with a
fresh buffer, but writing `box.value.n = 3;` is E1309.
`imm Box[Buffer]` freezes the box itself, so replacing its field is
also forbidden. The type argument follows `T` into method parameters,
results and locals. A function expecting `Box[Buffer]` cannot take
`Box[imm Buffer]` because it could write through the field.

On native and WebAssembly targets, an `any` receiver gives no static
guarantee that a field or property will be used immutably. Dynamic
access to an immutable member that holds a protected reference raises
`TypeError`. Narrow the receiver to its actual type before accessing
the member. This check also applies to `getattr` and `setattr`.

When you build a new object directly into an `imm` binding, an ordinary
field can hold a frozen value, even inside a list of pairs. This works
when construction only stores the fields and the class has no destructor.
Putting the same value in a writable object's ordinary field is E1309.

A reference to a field or item of a frozen object stays read-only. Saving
that reference in a local, taking it through a loop or passing it along
does not grant permission to write. Pass it to a shared reader with an
`&` parameter. Passing it to an operation that can change it, or returning
it as a writable reference, is E1309. Replacing a local with a fresh
object leaves the frozen object untouched and lets you edit the new one.

Fieldless enum members pass by value. You can store one in an `imm`
binding and pass it on as an ordinary value. An enum variant with a
payload can hold shared objects, so the usual ownership checks apply.

A method with `self: imm Self` can return `self` as `imm Self` or a field
as `imm T`. Both retain the original object's identity. A method with
an ordinary receiver cannot freeze it or its writable fields this way.

You can return an item from a frozen table as `imm` through local
bindings when every path to the return supplies a frozen reference or
an immutable value. A lookup returning `imm (Buffer | None)` can assign
a frozen buffer on a hit and `None` on a miss. For example, after `row = rows[0]; value = row[1];`, returning
`value` preserves the original item's identity. For a custom indexer,
Jac checks that every return in the resolved implementation reads
from the receiver.

Checking an optional struct against `None` preserves its fields' ownership.
If every possible receiver declares the field as `imm`, you can return
the field as `imm`. If only some do, you can read the value. Writing
through it could change a frozen object, and returning it as `imm` could
expose a writable alias. Narrow the receiver to a specific type first.

For a direct call to a function returning `&T`, Jac can also trace the
result back to a shared parameter. Every return must select the same
parameter or an item or field stored in it. For example, a helper that
checks `held: &(T | None)`, raises on `None` and returns `held` preserves
a frozen input. An ordinary writable input stays writable at its source,
so returning that call as `imm` raises E1311.

The same rule applies to a read-only method returning `&T` on a frozen
receiver. For example, `rows.item_ref(i)` can supply an `imm Row` when
the method returns `&self.items[i]`. Every possible override must also
borrow from the receiver. If one can return a separate writable argument,
Jac rejects the conversion to `imm` with E1311.

A method called dynamically on an `any` receiver could change it.
If the receiver came from a frozen value, Jac rejects the call with
E1309. This includes items read from a generic field stored as
`list[any]`. Use a typed read-only method on the containing object to
access such items.

An `imm` value may be read from a `flow for` body and sent to a `flow` task
(see `neojac docs "flow for"`).

### Immutable graphs

To share a connected component across tasks, build it under one owner and
freeze that owner. Both tasks below read the same nodes and edges. Each
task makes a walker with its own running total.

```jac
node Station {
    has people: int;
}

walker Count {
    has total: int = 0;

    can add with Station entry {
        self.total += here.people;
        visit [here -->];
    }
}

def population(start: imm Station) -> int {
    count = Count();
    start spawn count;
    return count.total;
}

with entry {
    start: own Station = Station(3);
    start ++> Station(7);
    snapshot = imm start;
    first = flow population(snapshot);
    second = flow population(snapshot);
    print(wait first, wait second);
}
```

```output
10 10
```

Freezing requires an exclusive owner. Keeping a writable alias to a neighbor
prevents the freeze (E1311). Walking a frozen graph cannot change its
connections, write to its nodes or edges, or save a writable reference to
one of them in the walker (E1309). Accumulate values such as `here.people`
instead of saving `here`.

## Drops

An owned value is dropped right after its owner's last use, not at the end
of its scope (but for a scoped class's, below), and an owner never read again is dropped as soon as it is
made. A name bound in module code, a `with entry` block, is dropped as a
function's local is; a `glob` lives as long as the program. A borrow of an owned value keeps it alive while the borrow lives, and so does a pointer a C++ class's member gives into it where C++ declares it so ([A pointer into an object](../interop/c-modules.md#a-pointer-into-an-object)). An owner is
dropped too when an exception leaves its scope, before a handler outside
it runs. Its `__del__` runs when it is dropped (see [Memory](memory.md)).

```jac
obj Guard {
    has name: str = "";

    def __del__ {
        print("  release", self.name);
    }
}

def parse_port(s: &str) -> int {
    if len(s) == 0 {
        raise ValueError("empty port");
    }
    return int(s);
}

def load(s: &str) -> int {
    _guard: own Guard = Guard(name="[" + s + "]");
    return parse_port(s) + 1;
}

def load_or_default(s: &str) -> int {
    try {
        return load(s);
    } except ValueError {
        return 8080;
    }
}

with entry {
    good: own str = "80";
    print(load_or_default(&good));
    bad: own str = "";
    print(load_or_default(&bad));
}
```

```output
  release [80]
81
  release []
8080
```

### Consuming an owner after taking its value

A native object's static method can use `finish_without_drop` when the
method itself has completed the work of the object's `__del__`. The call
consumes its argument. Only that object's hook is skipped. Managed fields
are still released, and closing a region cannot call the skipped hook later.
An exit before the call still runs normal cleanup.

```jac
import from jaclang.ownership { finish_without_drop }

obj Pending {
    has n: int;

    def __del__ {
        print("cancelled", self.n);
    }

    static def accept(item: own Pending) -> int {
        n = item.n;
        finish_without_drop(item);
        return n;
    }
}

with entry {
    item: own Pending = Pending(42);
    print(Pending.accept(item));
}
```

```output
42
```

The method takes an explicit `own` parameter of its exact class. The class
defines its own hook and has no subclasses, concrete base, custom construction
hooks, or owned, borrowed or interior fields. Use a direct constructor or
a factory that directly returns one. You can bind its result to an `own`
local and read a value field first. Passing an alias, lending the owner
first, or forwarding it through another parameter fails the exclusivity
check (E1319). The method cannot be used as a function value.

### Values whose drop runs code: dropped where their scope ends

A class is **scoped** when dropping one does something a program can see: a Jac class with a
`__del__` of its own or one it inherits, a Rust type whose drop rustc reports as significant (a
guard, a lock, a collection that frees its items), a C++ class whose destructor is not trivial
(`std::string`, a class that frees what it holds;
[C modules](../interop/c-modules.md#c-values-whose-destructor-runs-code)), a Jac class deriving
one, and a class that owns a scoped value through a field such as `has x: own T`.

A collection that owns scoped elements also follows this rule. For example, if `Tag` has
a destructor, a local `list[own Tag]` keeps its remaining tags until the block ends.
A field such as `has tags: own list[own Tag]` makes its enclosing class scoped too.
The rule follows ownership of list and set elements and dictionary values, including
through generic fields. In `own list[Tag]` the elements are managed and their lifetimes
depend on their references.

An owner of a scoped value drops it when its scope ends. A parameter belongs to the
function's scope, even when its last read is inside a nested block. A function that
reads a field of an `own Tag` parameter and then prints a message runs `Tag.__del__`
after the message and before the caller resumes.

- at the end of the smallest block that holds all its uses, and on each `break` and `continue`
  that leaves that block, owners of one block in the reverse order they were bound;
- on a `return` and as an exception passes, as every owner is;
- not at all once it is moved: `b = a`, an `own` parameter and a Rust parameter taken by value
  empty it, as Rust's drop flags do.

A generic function that takes an `own T` argument or declares an `own T` local uses the
concrete type's cleanup rules. For example, passing a temporary `Tag` to a function that takes
`own T` runs `Tag.__del__` on exit if the function still owns it. Deleting the owner explicitly
runs that cleanup at the deletion.

An `own T` field follows the same rule, even inside nested generic holders. When a function
returns a number read from such a holder, its scoped field drops before the caller uses the
number. Moving the holder transfers that responsibility to its new owner.

An owned union keeps the scope guarantee if any alternative requires it. For example,
a holder with `has item: own T | None = None` keeps a `Tag` until the holder's scope
ends. Testing whether the field is present leaves the tag in place. Taking the tag
out transfers cleanup to its new owner.

If `T` is an inline struct, an `own T` parameter, local, field or result holds a copy of the
value. Passing a struct to that parameter leaves the original available. The same generic
declaration can take ownership of a reference when `T` is a class. In a declaration that
names the struct directly, write its name alone. For example, use `point: Point` for a
struct named `Point`. Writing `point: own Point` gives E1507.

An owner typed as a base class keeps the same scope guarantee. For example, if a factory
returns `own Reader` and the actual reader owns a file, the file stays open through the
owner's last statement in the block, even if `Reader` declares no fields or destructor.

A local and a field are each one of two places:

- **A local declared `own`** (`seen: own HashSet[u32] = ...`) is the value's one owner, which
  drops it where its scope ends.
- **A field declared `own`** (`has s: own HashSet[u32];`) owns its value: the object holding it
  drops it with itself, and makes its own class scoped. An object's `own` fields end where the
  object ends, right after its `__del__`, the last declared first (the reverse of the order they
  were made in, as a block's owners end), a class's own fields before those it inherits; nested
  objects end so to any depth, whether the object ends by its scope's end, `del`, being replaced
  or the collector ([Memory](memory.md#cycles)).

```jac
obj Tag {
    has n: int = 0;

    def __del__ {
        print("  drop", self.n);
    }
}

obj Holder {
    has a: own Tag,
        b: own Tag;

    def __del__ {
        print("  drop holder");
    }
}

def scope {
    g: own Tag = Tag(n=1);
    h: own Holder = Holder(a=Tag(n=2), b=Tag(n=3));
    print("end of scope");
}

with entry {
    scope();
}
```

```output
end of scope
  drop holder
  drop 3
  drop 2
  drop 1
```

- **A local, a parameter or a field with no ownership annotation is a managed place**, as a
  managed container's item is: it shares its value, which is counted, and is dropped when its
  last reference goes, wherever that is. An owner stored there is handed over. A local of a
  scoped class need not be `own`: `s = HashSet[u32].new()` shares the set with a field it is
  stored in, and the set outlives the local.

An `own` binding takes a value of a scoped class only from where it is made (the call that
makes it) or from another owner. One taken from a managed place is E1637: the
place still refers to the value, which the owner would end at its scope's end. A call is such a
place where the function's result may be a managed place's value: where a `return` gives a field,
a global, a parameter with no ownership annotation, `self`, or a local that took one of those
(`def kept(k: Seen) -> HashSet[u32] { return k.s; }`). A constructor, a function declared
`-> own T`, and one whose `return`s give only what it made give a value an owner may take; a
function declared `-> own T` whose `return` gives a managed place is E1637 at that `return`.

`o.f = None` ends a field's value where it is written: its drop runs at once where the field held
the only reference. A declared field always exists, so one that can be empty says so in its type,
`T | None`, and is given `None`; `del o.f` of a declared field is E0083.

```jac
obj Guard {
    has name: str = "";

    def __del__ {
        print("  release", self.name);
    }
}

obj Gate {
    has g: Guard | None = None;
}

with entry {
    k = Gate(g=Guard(name="first"));
    k.g = None;
    print("after None");
    print(k.g);
    second = Guard(name="second");
    k.g = second;
    print(second.name);
}
```

```output
  release first
after None
None
second
  release second
```

```jac
import from std.collections { HashSet }

obj Seen {
    has s: HashSet[u32];
}

obj Kept {
    has s: own HashSet[u32];
}

def shared -> Seen {
    s = HashSet[u32].new();
    s.insert(u32(4));
    k = Seen(s=s);
    s.insert(u32(5));
    print(k.s.len(), s.len());
    return k;
}

def distinct(xs: list[int]) -> int {
    seen: own HashSet[u32] = HashSet[u32].new();
    for x in xs {
        seen.insert(u32(x));
    }
    return int(seen.len());
}

with entry {
    print(shared().s.len());
    print(distinct([3, 1, 3, 2, 1]));
    k = Kept(s=HashSet[u32].new());
    print(k.s.is_empty());
}
```

```output
2 2
2
3
True
```

`shared`'s local and the field share one set, which outlives the local; `distinct`'s owner drops
its set where the function's scope ends.

See [Rust modules](../interop/rust-modules.md) for the Rust types a program uses.

## What is rejected

```jac
# expect: E1637
import from std.collections { HashSet }

def taken -> bool {
    s = HashSet[u32].new();
    t: own HashSet[u32] = s;
    return t.is_empty();
}
```

```jac
# expect: E1301, E1305, E1309, E1311
obj Buffer {
    has n: int = 0;
}

def finish(b: own Buffer) {
    print(b.n);
}

def use_after_move {
    a: own Buffer = Buffer();
    b = a;
    print(a.n, b.n);
}

def lin_dropped(flag: bool) {
    f: lin Buffer = Buffer();
    if flag {
        finish(f);
    }
}

def imm_written {
    v: imm Buffer = Buffer();
    v.n = 5;
}

def frozen_param(b: Buffer) {
    d = imm b;
    print(d.n);
}
```

| Code | Meaning |
|---|---|
| E1301 | An owner is read after its value was moved. |
| E1305 | A `lin` binding is not consumed on every path. |
| E1308 | A live borrow is sent across a `flow` boundary. |
| E1309 | A frozen value or one of its fields or items is written or exposed for writing. |
| E1311 | `imm` of a value that may be aliased, such as a parameter. |
| E1507 | A struct binding is marked `own`, `lin` or `imm`. |
| E1637 | A value of a scoped class is taken from a managed place into an owner. |

The errors of borrows and owned places (E1302 to E1304, E1306, E1315 to
E1323, E1328, E1330) are on
[Borrows and owned places](ownership-borrows.md).

## On other hosts

The checks run for every host. A `cpython`, `node`, `browser` or `hermes`
space then erases the states: its host frees an owned value when its last
reference goes, as its garbage collector does, not right after its owner's
last use, so `__del__` may run later there. CPython frees a function's
owners as the function returns, and an object's fields after its
`__del__` in the order they were declared; a JavaScript host never runs
`__del__`.

## Differences from Python and the reference design

- Python has no ownership: every binding is a counted reference, which is
  what an unmarked binding is here.
- A prefix `&` is always a borrow, however it is spaced (`& x`, `&(x)`).
