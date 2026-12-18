---
description: Decorators, compile-time calls that record facts on the declaration they precede; the facts jaclang.comptime provides (inline, noinline, cold, align, packed, fast_math, reads and what the compiler holds it to, thread_local, weak, visibility, open_enum), writing your own and noting what it marks (note, noted), and what replaces a run-time wrapper, @staticmethod and @property.
keywords: decorator, decorators, @, inline, noinline, cold, align, packed, fast_math, fast-math, reads, only_reads, thread_local, weak, @visibility, open_enum
grammar: decorators, decorated
---
# Decorators

A decorator is a compile-time call on the declaration it precedes, and
nothing else. `@d` before a function, a method, a nested `def`, an
archetype or a `glob` calls the `comptime` function `d` while the program
compiles, giving it the declaration. What `d` records is a fact of the declaration
(inline it, align it, keep it cold); what the declaration computes is what
it would compute undecorated. A decorator never wraps or replaces a
function.

```jac
import from jaclang.comptime { inline, noinline, cold, align }

@inline
def dot3(a: list[float], b: list[float]) -> float {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

@noinline
@align(64)
def spread(x: int) -> int {
    return x * 3 + 1;
}

@cold
def rare(why: str) -> str {
    return "rare: " + why;
}

with entry {
    print(dot3([1.0, 2.0, 3.0], [4.0, 5.0, 6.0]), spread(4), rare("never"));
}
```

```output
32.0 13 rare: never
```

## Syntax

```ebnf
decorators ::= ("@" atomic_chain)*

decorated ::=
    ("@" atomic_chain)* (archetype | ability)
    | global_vars
    | test_decl
    | ability
    | enum_decl
    | impl_def
    | archetype

global_vars ::= decorators "glob" ("*" | access_tag global_var ("," global_var)*) ";"
```

A decorator is `@` and a name, optionally called with arguments
(`@align(64)`). Several stack, one per line, above the declaration.

## What a decorator call does

- **It is a call of a `comptime` function.** `@d(a, b)` before a declaration
  calls `d(decl, a, b)` as the program compiles: first the declaration (a
  function as a `Callable`, an archetype as a type, each global a `glob` declares as a `Global`,
  the type `jaclang.comptime` gives each global a `glob` declares as a compile-time value), then the
  decorator's own arguments. Those arguments are compile-time values (see
  [Compile-time evaluation](compile-time.md)), positional only.
- **Its first parameter says what it decorates.** A `comptime` function whose
  first parameter is a `Global` takes a glob, one whose first is a `Callable` a
  function, and one whose first is a `type` a struct or a class:
  `@per_thread` (of `g: Global`) on a `def`, and `@packed_twice` (of
  `t: type`) on a `def`, are E1053, as an argument of the wrong type is.
- **A declaration's decorators run top to bottom**, before any body is
  checked. A nested `def`'s decorators run when the function it is in is
  checked.
- **What a decorator records is a fact of the declaration.** The facts are
  recorded nowhere else: calling `inline(f)` in code that runs, or on a
  declaration other than the one the decorator was given, is an error
  (E1491).
- **The facts change how a function is compiled, never what it computes.**
  A host they mean nothing to (a `cpython`, `node`, `browser` or `hermes`
  space) compiles the function as it is. `reads` is of another kind: it
  says something of the function that the compiler checks, on every host.

## The facts

`jaclang.comptime` provides these. Each is of a function with a body, a
method among them, but `packed`, which is of a [struct](structs.md),
`align`, which is of either or of a global held in place, `thread_local`, `visibility` and
`weak`, which are of globals, and `open_enum`, which is of an enum.

| Decorator | Fact |
|---|---|
| `@inline` | The function is inlined at every call, whatever its size, in every module that calls it: in a plain build as in a `--release` one. A function on a cycle of calls (one that calls itself, directly or through others) cannot be: E1493. |
| `@noinline` | Every call of it stays a call, in a [kernel](../accel/kernels.md)'s code too. |
| `@cold` | It runs rarely: a slow path kept out of line (it is `noinline` too), so the fast path that calls it stays small. |
| `@align(n)` | Its code starts at a multiple of `n` bytes, `n` a power of two up to 4096 (E1495). Of a struct and of a global, see below. |
| `@packed`, `@packed(n)` | Of a struct: its fields are laid out with no padding, or each at most `n`-aligned. See below. |
| `@fast_math(*flags)` | Its float operations may be computed as LLVM's fast-math flags allow. See below. |
| `@reads` | Calls of it may run at the same time as one another: it changes nothing but what it makes. The compiler holds it to that in the program's own code (E1643, [below](#reads)), and every override of a method declared so; a [parallel loop](flow-for.md) calls such a method on an object it shares; and a tool made of it is one a model's round runs with its other reads. See [By and sem](by-and-sem.md#tools-that-only-read-reads). `only_reads(f)` asks whether `f` was declared so. |
| `@same_rust_region(left, right)` | Requires two [Rust handles](../interop/rust-modules.md) to share one invariant lifetime. Name required parameters of a module function or shared method, or a direct field of the shared receiver such as `"self.ctx"`. Jac checks each direct call. |
| `@cxx_placed` | A Jac module function returning `own T` for a [C++ class](../interop/c-modules.md) can construct its result in the caller’s storage. Each return follows the same [construction and move rules](../reference/diagnostics/e51-2.md#e5281) as a C++ member defined in Jac. |
| `@link_name(symbol)` | Binds a public [C global](../interop/c-libraries.md#globals) declaration or definition to a native symbol while keeping its Jac name. |
| `@link_section(name)` | Places a native global with a constant initializer in the named object-file section. See [Placing global data](#placing-global-data). |
| `@visibility(mode)` | Sets a [C global](../interop/c-libraries.md) definition’s native symbol visibility to `"default"`, `"hidden"` or, on Linux, `"protected"`. |
| `@weak` | A native definition of a [C global](../interop/c-libraries.md) that a strong definition can replace when the program links. |
| `@interior` | Lets a method update a struct's private scalar through a shared borrow. See [Interior mutability](ownership-borrows.md#interior-mutability). |
| `@thread_local` | Of a `glob` of C plain data with a constant value: each thread has its own, made from the value. See below. |
| `@open_enum` | Of an enum whose value type is an integer type: it holds every value of that type, a value no member names among them. See [Open enums](enums.md#open-enums). |

### Placing global data

Import `link_section` from `jaclang.comptime` to give a `glob` of plain data
a section in the native object file. Its initializer must be constant so the
bytes are present before the program starts (E1492). A global can have only
one section, and cannot also be `@thread_local` (E1494).

```jac
import from jaclang.comptime { link_section, target }

@link_section("__DATA,__token" if target().os == "darwin" else ".token")
glob token: array[u8, 4] = array[u8, 4](65, 66, 67, 0);
```

Names use ASCII letters, digits, dots, underscores, dollar signs and hyphens.
Linux takes a single name and Windows takes up to eight characters. macOS
takes a segment and a section separated by a comma, up to 16 characters each
(E1053). Choose a section suitable for the data and the target linker.
Section placement leaves the global’s visibility and lifetime unchanged.
The compiler and linker may still discard unused data.

### align of a struct

`@align(n)` before a struct aligns it to `n` as C's `alignas` does: its
size is a multiple of `n`, so a C array of it (a [packed list](packed-lists.md)'s
storage, `ptr[P]`, a [tensor](../accel/tensors.md)'s elements) and a struct
holding it lay it out as C does. `n` is at least what its fields need
(E1561).

```jac
import from jaclang.comptime { align }

@align(16)
struct Vec3 {
    has x: f32 = 0.0,
        y: f32 = 0.0,
        z: f32 = 0.0;
}

struct Tagged {
    has tag: u8 = 0,
        at: Vec3 = Vec3();
}

def main {
    vs: list[Vec3] = [Vec3(x=1.0), Vec3(z=3.0)];
    ts: list[Tagged] = [Tagged(), Tagged(tag=1)];
    pv = ptr[Vec3](__list_data_ptr(vs));
    pt = ptr[Tagged](__list_data_ptr(ts));
    print(int(pv + 1) - int(pv), int(pt + 1) - int(pt), pv[1].z);
}

with entry {
    main();
}
```

```output
16 32 3.0
```

`Vec3`'s fields are 12 bytes; aligned to 16, each element of the list takes
16. `Tagged` puts its `Vec3` at offset 16, after the `u8` and its padding.

An aligned struct is at its alignment wherever it is: a local, a field of a
struct or of an object, an item of an `array`, the storage of a list of it,
the storage of a [tensor](../accel/tensors.md) of it on the processor, and a
value of its own on the heap (held as `any`, or a C record). An object that
holds one in place is allocated at that alignment, as a list's storage of it
is; one aligned to no more than 16 bytes, which every allocation gives, costs
nothing more. An accelerator's memory is aligned at 256 bytes, and a tensor
there of a struct aligned past that raises `ValueError`.

```jac
import from jaclang.comptime { align }

@align(64)
struct Line {
    has n: int = 0;
}

obj Counters {
    has tag: u8 = u8(0),
        line: Line = Line();
}

def main {
    ls: list[Line] = [Line(n=i) for i in range(100)];
    c = Counters();
    held: any = Line(n=7);
    print(int(__list_data_ptr(ls)) % 64, int(addressof(c.line)) % 64, held.n);
}

with entry {
    main();
}
```

```output
0 0 7
```


### align of a global

`@align(n)` before a `glob` holds each global it declares at a multiple of `n` bytes: what an
aligned load of a vector, a page or a cache line asks of the data it reads. The global is one
held in place, an `array`, a struct or a 64-bit number, and `n` is no less than its type aligns
to (E1561). A reference such as a `list`, a `str` or an `obj` has no such alignment (E1492).

```jac
import from jaclang.comptime { align }

@align(64)
glob lanes: array[f32, _] = [0.25, 0.5, 0.75, 1.0] * 4,
     count: int = 16;

with entry {
    print(int(addressof(lanes)) % 64, int(addressof(count)) % 64, lanes[5]);
}
```

```output
0 0 0.5
```

### packed

`@packed` before a struct, or a C record of an `import from c` block, lays its fields out as C's `__attribute__((packed))` does: each right
after the one before, with no padding, and the struct aligned to 1. `@packed(n)`, `n` a power of
two (E1495), is C's `#pragma pack(n)`: each field aligned to the lesser of its own alignment and
`n`. With `@align(n)` too, the packed struct is then aligned to `n`, as C's
`__attribute__((packed, aligned(n)))`, and its size rounded up to it. A field is read and written
where it lies, aligned or not.

```jac
import from jaclang.comptime { align, packed }

@packed
@align(4)
struct Header {
    has size: u32 = u32(0),
        used: u64 = u64(0);
}

@packed(2)
struct Halved {
    has tag: u8 = u8(0),
        n: i32 = i32(0),
        x: f64 = 0.0;
}

@packed
struct Tight {
    has tag: u8 = u8(0),
        n: i32 = i32(0);
}

def main {
    hs: list[Header] = [Header(size=u32(1)), Header(size=u32(2), used=u64(9))];
    qs: list[Halved] = [Halved(), Halved(n=i32(6))];
    ts: list[Tight] = [Tight(), Tight(tag=u8(1), n=i32(5))];
    ph = ptr[Header](__list_data_ptr(hs));
    pq = ptr[Halved](__list_data_ptr(qs));
    pt = ptr[Tight](__list_data_ptr(ts));
    print(int(ph + 1) - int(ph), int(pq + 1) - int(pq), int(pt + 1) - int(pt));
    print(ph[1].used, pq[1].n, pt[1].n, hs[1].size, qs[1].tag, ts[1].tag);
}

with entry {
    main();
}
```

```output
12 14 5
9 6 5 2 0 1
```

`Header` is 12 bytes, its `u64` at 4; `Halved` 14, its `i32` at 2 and its `f64` at 6; `Tight` 5.
A struct is packed once (two `@packed`s that disagree are E1494). A struct held in a packed one
below the alignment it needs is not supported yet (E5090): its own fields would be read where
they do not align.

### thread_local

`@thread_local` before a `glob` gives each thread its own: a thread reads and writes its
glob, which no other thread sees, and `addressof()` of it is its address in the thread that
asks. Each thread's is made from the glob's value as the thread starts, without running code,
as C's `_Thread_local` is, so the glob is C plain data (a sized number, `int`, `float`,
`bool`, a pointer, a C record, a plain struct, a union or an array of those) and its value a
constant: literals, constant records, structs and arrays of them, a C string, `addressof()`
of a glob that is no thread-local, a function. A value each thread makes by running code at its
first use is no `@thread_local` glob; `neojac port` writes Rust's lazy `thread_local!` of one as
a glob of the `rust` module's `LocalKey[T]` ([Porting Rust](../interop/port-rust.md)).

```jac
import threading;
import from jaclang.comptime { thread_local }

@thread_local
glob depth: i32 = i32(0);

glob seen: list[int] = [];

def nest(n: int) {
    for _ in range(n) {
        depth += i32(1);
    }
    seen.append(int(depth));
}

with entry {
    nest(3);
    t = threading.Thread(target=nest, args=(2,));
    t.start();
    t.join();
    print(seen, depth, addressof(depth)[0]);
}
```

```output
[3, 2] 3 3
```

The thread counted its own `depth` from 0, and the main thread's stayed 3.

`thread_local` takes the glob as a `Global` (`def thread_local(g: Global);`),
as `packed` takes a struct as a `type`, so a decorator of the program's own
that makes a glob thread-local takes a `Global` and gives it on:

```jac
import from jaclang.comptime { thread_local, Global }

comptime def per_thread(g: Global) {
    thread_local(g);
}

@per_thread
glob calls: i32 = i32(0);

with entry {
    calls += i32(2);
    print(calls);
}
```

```output
2
```

- **In an `import from c` block** it binds a thread-local the library defines, C's
  `extern _Thread_local int64_t count;` as `@thread_local glob count: i64;`, and with a value
  it defines one under the C name, as a `glob` there defines C data
  ([C libraries](../interop/c-libraries.md#globals)).
- **On a glob a wire gives C** (a [C module](../interop/c-modules.md#c-data-a-jac-module-gives-c)
  reads it), the header neojac writes for C says it, `extern _Thread_local int64_t count;`. That
  header is written before the program is checked, from the declaration as written, so the fact
  stands there as itself: a decorator of the program's own that makes it thread-local
  (`@per_thread`) is E2347 on a declaration a wire gives C.
- **Native and wasm.** WebAssembly without threads has one thread, whose glob it is. A JS
  host's module state is already one thread's: there the glob is a plain one. On a `cpython`
  host it is refused (E5090).

### fast_math

`@fast_math("reassoc", "contract")` names the flags it allows, and
`@fast_math` alone allows all of them. Another name is refused (E1572).

| Flag | Allows |
|---|---|
| `"reassoc"` | A sum or product regrouped, so a loop's float sum is computed a vector at a time. |
| `"contract"` | A product and a sum fused into one operation. |
| `"nnan"`, `"ninf"` | Assuming no NaN or infinity reaches an operation. One that does gives an undefined result. |
| `"nsz"` | Ignoring the sign of a zero. |
| `"arcp"` | A division computed as a product with a reciprocal. |
| `"afn"` | Approximated math functions. |

The flags apply to the function's own code (in a kernel's code too) and to
the closures written in it (a `flow for` body, a lambda). A function it
calls computes as its own declaration says, inlined or not.

Without `fast_math`, a float operation is IEEE's, rounded as written, in
every function, so its result is the same on every device. With it, results
may differ in their last digits as the regrouping does. That is the point
of the flag.

```jac
import from jaclang.comptime { fast_math }

@fast_math("reassoc", "contract")
def total(xs: list[float]) -> float {
    s = 0.0;
    for x in xs {
        s += x;
    }
    return s;
}

with entry {
    print(total([1.0, 2.0, 3.5]));
}
```

```output
6.5
```

### reads

`@reads` (`import from jaclang.comptime { reads }`) declares that calls of a
function may run at the same time as one another
([a model's round](by-and-sem.md#tools-that-only-read-reads) runs such
tools at once). The compiler holds the declaration to what it can see. A
`@reads` function is E1643, reported at the statement, when in the program's
own code it or what it calls

- assigns a name outside the call: a module's global, a captured name;
- changes an object the call did not make: an argument, a global's value,
  its own object (`self.n += 1`), a cache it fills;
- changes or walks a graph: `++>`, `del`, `spawn`, `visit`;
- reads stdin, or prints to a file it is given.

Reading a graph is allowed: an edge reference such as `[b ->:Holds:->]`,
with its conditions.

An object is the call's own when every value bound to its local is made
there: a display (`[]`, `{}`), a comprehension, a constructor call,
`list()`, `set()`, `sorted()`, or a list joined, repeated or sliced. What a
function returned, an item read back out of a container and a field read
back out of an object are not, even one the call made. So build in locals,
change a container by assigning its items, and make the object last:

```jac
# expect: E1643 x2
import from jaclang.comptime { reads }

obj Fit {
    has good: list[str] = [];
}

@reads
def group(words: list[str]) -> dict[str, list[str]] {
    d: dict[str, list[str]] = {};
    for w in words {
        d.setdefault(w[0], []).append(w);
    }
    return d;
}

@reads
def fit(words: list[str]) -> Fit {
    f = Fit();
    f.good.append(words[0]);
    return f;
}
```

```jac
import from jaclang.comptime { reads }

obj Fit {
    has good: list[str] = [];
}

@reads
def group(words: list[str]) -> dict[str, list[str]] {
    d: dict[str, list[str]] = {};
    for w in words {
        d[w[0]] = d.get(w[0], []) + [w];
    }
    return d;
}

@reads
def fit(words: list[str]) -> Fit {
    good: list[str] = [];
    good.append(words[0]);
    return Fit(good=good);
}
```

A destructor (`__del__`) is the call's where the call makes an object of
its class: that object ends with the call, so what its `__del__` changes,
the call changes. The destructor of an object the call is given is not the
call's.

What it reaches in the runtime's modules and in C (a file read, a
subprocess, a request) the compiler does not follow: that it changes
nothing is the declaration's word. So is what a value whose class the
compiler does not know (an `any`, what the runtime returned) does when it
is called, compared, printed or iterated. A function that is not declared
is never run alongside another, so leaving `@reads` off is always safe.

## Writing your own

A decorator of the program's own is a `comptime def` that composes the
facts. It is given the declaration first, then the decorator's arguments,
and may choose with `comptime if` as any compile-time code does, for
example by [`target()`](compile-time-values.md):

```jac
import from jaclang.comptime { inline, align, target }

comptime def hot(f: Callable) {
    inline(f);
    comptime if target().arch == "x86_64" {
        align(f, 32);
    }
}

comptime def aligned_to(f: Callable, n: int) {
    align(f, n);
}

@hot
def squared(x: int) -> int {
    return x * x;
}

@aligned_to(64)
def halved(x: int) -> int {
    return x // 2;
}

with entry {
    print(squared(4), halved(10));
}
```

```output
16 5
```

Each fact is recorded on the declaration the decorator was given, and only
there: `hot` may call `inline(f)` on its `f`, not on another function
(E1491).

`note(f, name, value)` records a fact of the decorator's own: that `f` is
marked under `name`, a str that is not empty (E1053), with `value`. It is of a
function of a module, not a method (E1492). The program reads what was noted
with [`noted(name)`](reflection.md#as-the-program-compiles), as the program
compiles: stdjac's `@job` notes each job's function so, and the code that runs
a job by its name goes through `noted("job")`.

What goes wrong as a decorator runs, a `comptime assert` that fails or a
helper given the wrong kind of declaration, is reported at the decorator
where the program applies it, with the lines of the `comptime def` it ran as
the report's frames ([comptime def](compile-time.md#comptime-def)): with a
decorator a library gives, the line to change is the program's own.

A decorator of an archetype or of an enum is given the type. It can check
the declaration's shape as the program compiles, with a `comptime assert`
and the [reflection](reflection.md) helpers:

```jac
# expect: E0109 x2
import from jaclang.comptime { fields, members }

comptime def small(t: any) {
    comptime assert len(fields(t)) <= 2, "a small class has 2 fields at most";
}

comptime def paired(e: any) {
    comptime assert len(members(e)) == 2, "an enum of two members";
}

@small
obj Pixel {
    has r: int = 0,
        g: int = 0,
        b: int = 0;
}

@paired
enum Signal {
    STOP,
    WAIT,
    GO,
}
```

## Run-time wrappers are calls

A function that wraps another as the program runs is not a decorator: `@`
before a declaration names a `comptime` function, and anything else is
refused (E1490); a Python callable is E5174. In a `cpython` space a
decorator that is not a `comptime` function runs as Python runs it, as the
function or class is made
([Classes and decorators in a cpython space](../interop/python-classes.md#decorators)).
Elsewhere, call the wrapper and bind its result where the program needs it:

```jac
def logged(f: Callable[[int], int]) -> Callable[[int], int] {
    def wrapped(x: int) -> int {
        print("calling with", x);
        return f(x);
    }
    return wrapped;
}

def double_of(x: int) -> int {
    return x * 2;
}

glob double: Callable[[int], int] = logged(double_of);

with entry {
    print(double(21));
}
```

```output
calling with 21
42
```

The same holds for a Python library's wrappers and registrations:
`glob fib = lru_cache(maxsize=32)(fib_of);`, `app.route("/hi")(hello);`.

## @staticmethod and @property

Python's `@staticmethod` and `@property` are not Jac. A static method is
`static def` (see [Methods](methods.md)), and a property is a field with
accessors, `has area: int { getter { ... } }` (see [Fields](fields.md)).
Writing the decorator is an error: W3001 and W3043 (`@name.setter` too).

```jac
# expect: W3001, W3043
obj Box {
    has width: int = 1;

    @staticmethod
    def unit -> int {
        return 1;
    }

    @property
    def area -> int {
        return self.width * self.width;
    }
}
```

## What is rejected

```jac
# expect: E1490, E1491, E1492 x3, E1493, E1494, E1495, E1496, E1561, E1572, E2382
import from jaclang.comptime { inline, noinline, cold, align, fast_math, thread_local }

def wrap(f: Callable[[int], int]) -> Callable[[int], int] {
    return f;
}

@wrap
def wrapped(x: int) -> int {
    return x;
}

@inline
comptime def twice(n: int) -> int {
    return n * 2;
}

@inline
obj Point {
    has x: int = 0;
}

@inline
def countdown(n: int) -> int {
    return 0 if n == 0 else countdown(n - 1);
}

@inline
@cold
def torn(x: int) -> int {
    return x;
}

@align(24)
def odd(x: int) -> int {
    return x;
}

@align(2)
struct Tight {
    has x: f32 = 0.0;
}

@fast_math("fast")
def blended(x: float) -> float {
    return x * 2.0 + 1.0;
}

def body -> int;

@noinline
impl body -> int {
    return 1;
}

@thread_local
glob label: str = "x";

@thread_local
glob made: i32 = i32(len([1, 2]));

with entry {
    inline(wrapped);
}
```

| Code | Meaning |
|---|---|
| E1490 | The decorator is not a `comptime` function (a run-time wrapper, a C function). Call a wrapper instead. |
| E5174 | Outside a `cpython` space, the decorator is a Python callable (`@dataclass`). |
| E1491 | A fact is recorded outside a decorator's evaluation, or on a declaration other than the one the decorator was given. |
| E1492 | A fact is applied to a declaration it is not of: a class (but `align` or `packed` of a struct), a C function, a `comptime` function, an abstract method; `packed` of anything but a struct; `thread_local` of anything but a `glob` of C plain data, `align` of a global that is not held in place, and any other fact of a `glob`; `open_enum` of anything but an enum whose value type is an integer type. |
| E1493 | `@inline` of a function on a cycle of calls. |
| E1494 | Two facts that disagree (`@inline` and `@cold`, two different `@align`s or `@packed`s). |
| E1495 | An alignment that is not a power of two up to 4096, `@packed(n)`'s among them. |
| E1496 | A decorator before an `impl` or a `test`. Write it before the declaration the `impl` is of. |
| E1561 | `@align(n)` of a struct with `n` less than its fields' alignment, or of a global with `n` less than its type's. |
| E1572 | `fast_math` given a name that is not one of its flags. |
| E2382 | A `@thread_local` glob with no value, or with a value that is no constant: code a call runs, the address of another thread-local. |
| E1643 | A `@reads` function that assigns a name outside itself, changes an object it did not make, or changes a graph. |
| E0033 | A decorator's argument is not known at compile time (a `glob`). |
| E1052 | A decorator's argument is passed by keyword (`@align(n=32)`). |
| W3001, W3043 | `@staticmethod`, `@property` or `@name.setter`. |

## Differences from Python and the reference design

- In Python and in the reference design a decorator is a function called when the
  definition runs, and its result replaces the function. Here it is a
  compile-time call that records facts, and the function stays itself.
  `@functools.lru_cache` and similar run-time wrappers are written as
  calls.
- `@staticmethod` and `@property` are not Jac's spellings: use
  `static def` and a `has` with accessors.
