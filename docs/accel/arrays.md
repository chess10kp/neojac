---
description: The fixed-size array type array[T, N], a value held in place, and the other values a kernel holds in place - plain structs and 128-bit ints - including a tensor over an array of the kernel's own; and a global array made of compile-time values, which is data in the program's image.
keywords: array, fixed-size array, values held in place, stack tensor, data in the image, static data, lookup table
---
# Arrays and values held in place

An `array[T, N]` is `N` values of type `T`, held in place as C holds an array:
no heap, no reference. It is a value in every function, and one of the values a
[kernel](kernels.md) holds in place, besides numbers and
[vectors](vectors.md):

- `array[T, N]`
- a `struct` of plain data ([Structs](../language/structs.md))
- `i128` and `u128` ([128-bit ints](../language/numbers-128.md))

```jac
import from accel { tensor, kernel }

struct V3 {
    has x: f32 = 0.0,
        y: f32 = 0.0,
        z: f32 = 0.0;
}

def add(a: V3, b: V3) -> V3 {
    return V3(x=a.x + b.x, y=a.y + b.y, z=a.z + b.z);
}

def mulhi(a: u64, b: u64) -> u64 {
    return u64((u128(a) * u128(b)) >> 64);
}

def blur(i: int, x: tensor[f32, _], out: tensor[f32, _], hi: tensor[u64, _]) {
    w = array[f32, 3](0.25, 0.5, 0.25);
    s = f32(0.0);
    for k in range(len(w)) {
        s += w[k] * x[i + k];
    }
    v = add(V3(x=s), V3(x=1.0));
    out[i] = v.x;
    hi[i] = mulhi(u64(i + 1) << 40, u64(1) << 40);
}

with entry {
    x = tensor[f32, _]([1.0, 2.0, 4.0, 8.0, 16.0]);
    out = tensor[f32, _](shape=3);
    hi = tensor[u64, _](shape=3);
    kernel(blur).run(3, x, out, hi);
    print(out.tolist(), hi.tolist());
    print(add(V3(x=1.0), V3(y=2.0)), mulhi(u64(1) << 63, u64(4)));
}
```

```output
[3.25, 5.5, 10.0] [65536, 131072, 196608]
V3(x=1.0, y=2.0, z=0.0) 2
```

The same functions run in the kernel and in ordinary code.

## The array type

`array[T, N]`:

- `T` is a number type, a pointer (`ptr[T]`), a struct of plain data, a C
  record an `import from c` block declares with its fields, an object of a
  C++ class C++ copies and ends as plain bytes (trivially copyable and
  trivially destructible, as `v8::Local<v8::Value>` is), or another array
  (`E1420`). A pointer is a machine word, as C's array of pointers holds it,
  and an array made with no values holds null pointers; an item that is a C
  record is that record where it lies
  ([C libraries](../interop/c-libraries.md#bit-fields-and-arrays)).
- An array of a C++ class's objects holds each object's bytes in place, laid
  out by the class's size and alignment as C++ lays it out. `a[i]` is a copy
  of the item's bytes, an object of its own; `a[i] = x` copies `x`'s bytes in;
  `array[T, N](x)` and `array[T, N](a, b, c)` copy each value in. Such an
  array is made with its values: `array[T, N]()` is `E1235`, and an item
  left to the class's default constructor is written `T()`, which the
  constructor makes. Two such arrays are not compared (`==` and `!=` are
  `E1110`): their items are objects, which C++ compares by their own
  operators.
- A borrow of an item of such an array is the object where it lies, with no
  copy: `pegs_raise(&mut ps[1], 1, 10)` changes `ps[1]`, and given where a
  library's function takes a pointer to the class (the interface's
  `&T | None`), `&ps[0]` is the address the array starts at, so the function
  reads the items that follow it, as C++'s `f(ps)` does. Such an array is held
  by a local: a field of a struct, an `obj` or a sum's member that would hold
  one is `E1651`, and `in` over it is `E1111`, as over any array.
- `N` is a nonnegative compile-time int (`E1421`). It may be a literal, a `comptime`
  name or arithmetic on them. A run-time value is `E0033`.
  A global whose value is compile-time data counts it, written `_`
  ([below](#data-in-the-image)).

| Call | Gives |
|---|---|
| `array[f32, 4]()` | four zeros. Every number in it is 0, a struct's fields too |
| `array[f32, 4](x)` | `x` in every element |
| `array[f32, 4](a, b, c, d)` | each value in its place. Another count is `E1235` |
| `array[i8, 4](b"ab")` | of `i8` or `u8`, a `bytes` literal's bytes in their places and the rest zero, as C fills a `char` array from a string literal. A literal of exactly `N` bytes leaves no zero; more than `N` is `E1235`, and a `bytes` value made as the program runs is no item (`E1053`) |

```jac
with entry {
    name = array[i8, 3](b"ab");
    pad = array[u8, 5](b"\x01\xff");
    tag = array[i8, 2](b"ab");
    print(name, pad, tag, array[i8, 2](b"\xff"));
}
```

```output
[97, 98, 0] [1, 255, 0, 0, 0] [97, 98] [-1, 0]
```

`a[i]` reads an element. `a[i] = v`, `a[i][j] = v` and `a[i].x += v` write one
in place. `len(a)` is `N`, and `for i in range(len(a))` is the loop over one
that works everywhere.

A literal index outside the array is a compile error (`E1412`). Any other index
is checked when the program runs (`IndexError`), and a negative one is out of
range, as in a tensor.

An empty array such as `array[u32, 0]` has size zero and the alignment of
its element type. It has no valid index. This makes an empty field useful
for aligning a record. The field takes no space and the next field can
start at the same offset. The type `array[u32]` omits the length entirely
and follows the [C rules for an array of no length](#an-array-of-no-length).

```jac
import from jaclang.comptime { alignof, offsetof, sizeof }

struct AlignedBytes[T] {
    has marker: array[T, 0],
        payload: array[u8, 3];
}

with entry {
    print(alignof(AlignedBytes[u32]), sizeof(AlignedBytes[u32]));
    print(offsetof(AlignedBytes[u32], "payload"));
}
```

```output
4 4
0
```

```jac
struct V2 {
    has x: f32 = 0.0,
        y: f32 = 0.0;
}

with entry {
    zeros = array[f32, 4]();
    ones = array[f32, 4](1.5);
    each = array[i32, 3](1, 2, 3);
    each[1] = 20;
    m = array[array[int, 2], 2](array[int, 2](1, 2));
    m[1][1] = 9;
    vs = array[V2, 2](V2(x=1.0), V2(y=2.0));
    vs[1].x += 2.0;
    print(zeros, ones, each, len(each));
    print(m, vs);
    for bad in [3, -1] {
        try {
            print(each[bad]);
        } except IndexError as e {
            print("IndexError:", e);
        }
    }
}
```

```output
[0.0, 0.0, 0.0, 0.0] [1.5, 1.5, 1.5, 1.5] [1, 20, 3] 3
[[1, 2], [1, 9]] [V2(x=1.0, y=0.0), V2(x=2.0, y=2.0)]
IndexError: array index out of range
IndexError: array index out of range
```

## An array of no length

`array[T]`, with no length, is C's array whose declaration gives none: an
`extern const char doc[];` another file defines, and a record's last member
`double sizes[];`, C's flexible array member. It stands in three places, and
anywhere else is `E1647`:

- the type of a `glob` an `import from c` block binds with no value, which
  is C's `extern` array of no length;
- the last field of a [struct](../language/structs.md) or of a C record an
  `import from c` block declares. It takes no bytes and aligns the record as
  its items do, so the record's size and alignment are C's, and its items
  are the memory past the record's end. The record is made without it, and
  a copy of the record copies the fields before it, as C's assignment does.
- an argument of a C++ template's instance, where it names the C++ type
  `T[]`: `std_unique_ptr[array[i8]]` is `std::unique_ptr<char[]>`.

Such an array is indexed as C indexes it, `a[i]`, read and written with no
check, since nothing gives its length; `addressof(a)` is its first item's
address, a `ptr[T]`, and `addressof(a[i])` an item's. It has no `len`, it
is never copied, and it is no value: its name used as one, read or assigned
whole, is `E1151`, as an opaque C type's is. A cpython or JavaScript space
has no memory laid out as C's, and refuses it as it refuses a pointer
(`E1540`).

```jac
import from c {
    def calloc(n: int, size: int) -> ptr[u8];
    def free(p: ptr[u8]);
}

import from jaclang.comptime { sizeof }

struct Keys {
    has refs: int = 0,
        log2: u8 = 0,
        indices: array[i32];
}

with entry {
    k = ptr[Keys](calloc(sizeof(Keys) + 4 * 4, 1));
    k[0].refs = 7;
    for i in range(4) {
        k[0].indices[i] = i32(i * 10 + 1);
    }
    first = addressof(k[0].indices);
    print(sizeof(Keys), k[0].indices[3], first[2], k[0]);
    free(ptr[u8](k));
}
```

```output
16 31 21 Keys(refs=7, log2=0)
```

## A value, copied where it goes

An array, a struct and a 128-bit int are each a value, in any function, as a
field of a struct or an obj, and as a global. Assigning one, passing it and
returning it copies it, so a change to the copy leaves the original as it was.
An element or a field is written in place: `a[i] = v`, `m[i][j] += 1`,
`ps[k].x = 0.0`. Writing an element of a temporary copy, as in `f()[0] = v`,
would change nothing, and is `E1504`.

In ordinary code an array also:

- iterates: `for x in a` gives its elements in order,
- compares: `a == b` and `a != b` of two arrays of one type, element by element.
  Any other comparison is `E1110`,
- prints as a list of its elements does, by `str`, `repr` and f-strings:
  `[0.25, 0.5, 0.25]`,
- boxes into an `any` as such a list, and `x as array[f32, 3]` makes an array of
  it again. A list of another length is `ValueError`, and an int an element
  cannot hold is `OverflowError`.

```jac
def twice(a: array[int, 2]) -> array[int, 2] {
    a[0] *= 2;
    a[1] *= 2;
    return a;
}

with entry {
    a = array[int, 2](1, 2);
    b = a;
    b[0] = 99;
    print(a, b, twice(a), a);
    total = 0;
    for x in a {
        total += x;
    }
    print(total, a == array[int, 2](1, 2), a != b, f"{a}");
    boxed: any = a;
    back = boxed as array[int, 2];
    print(boxed, back);
    try {
        short = boxed as array[int, 3];
    } except ValueError as e {
        print("ValueError:", e);
    }
}
```

```output
[1, 2] [99, 2] [2, 4] [1, 2]
3 True True [1, 2]
[1, 2] [1, 2]
ValueError: expected 3 items, found 2
```

## In containers, frames and closures

- A list holds arrays, vectors and 128-bit ints packed (see
  [Packed lists](../language/packed-lists.md)).
- A set or a dict holds each array, vector or 128-bit int as a box of a copy of
  its own, as it holds a struct. `d[k]` is the entry's place: `d[k][j] = v`
  writes the entry. What is read out is a copy: a variable, a loop's target,
  `list(d.values())`, `d.copy()`, `{**d}`, an `any`.
- A key or a member is hashed and compared by its elements, and a 128-bit int
  as the int it holds. An array holding a NaN equals nothing, so it is never
  found.
- An array arriving from an `any` is converted to the element type, of the
  array's length.
- An iterator holds no array yet: `iter([array[f32, 2]()])` is `E5090`.

As a struct is, each of these values is held by a generator's or an async
function's frame across its yields and awaits, by the cell of a variable a
nested function captures, by a tuple (as an `any` holds it, read back as a
copy), and by a function value's parameters and result. Each is a copy where it
goes.

```jac
def steps(a: array[int, 2]) -> Iterator[int] {
    for i in range(len(a)) {
        yield a[i];
        a[i] += 100;
        yield a[i];
    }
}

with entry {
    a = array[int, 2](1, 2);
    print(list(steps(a)), a);
    d = {"k": a};
    d["k"][1] = 20;
    got = d["k"];
    got[0] = -1;
    print(d, got, a);
    t = (a, 5);
    b = t[0];
    b[0] = 99;
    print(t, b);
    nan = float("nan");
    seen = {array[float, 2](nan, 1.0): 1};
    print(array[float, 2](nan, 1.0) in seen);
}
```

```output
[1, 101, 2, 102] [1, 2]
{'k': [1, 20]} [-1, 20] [1, 2]
([1, 2], 5) [99, 2]
False
```

## In a kernel

A kernel holds these values in place, on the processor and on an accelerator:

- **Arrays**, of numbers, of plain structs, and of arrays.
- **Plain structs**: a `struct` whose fields are numbers of 64 bits or fewer and
  such structs, each default a literal (or `P()` of literals). A kernel holds
  one in place, as ordinary code holds it, so a function over structs runs in
  ordinary code and in kernels alike. So does a plain struct's method: one that
  changes `self` changes the place it is called on, a kernel's local or
  parameter or a field of one. A struct with an array or a 128-bit field is not
  held by a kernel yet (`E5090`).
- **128-bit ints**, with their arithmetic. A kernel converts none to or from a
  float (`E1540`): no CUDA device has an instruction for it.

A kernel holds no `obj`: an `obj` is a counted reference made on a heap, which a
device lacks (`E1540`).

A launch takes structs, nested ones too, arrays and 128-bit ints as arguments.
Each launch passes the kernel a copy of the value it is given, the kernel's own
to change. A `flow for` over tensors does the same with the values it captures
(see [Parallel loops over tensors](parallel-loops.md)). Arrays of structs are a
kernel's too, and so are tensors of them (see [Tensors](tensors.md)).

```jac
import from accel { tensor, kernel }

struct Clamp {
    has lo: f32 = 0.0,
        hi: f32 = 1.0;

    def apply(v: f32) -> f32 {
        return min(max(v, self.lo), self.hi);
    }

    def widen(d: f32) {
        self.lo -= d;
        self.hi += d;
    }
}

def clamped(i: int, c: Clamp, w: array[f32, 2], big: u128, y: tensor[f32, _]) {
    c.widen(1.0);
    y[i] = c.apply(y[i]) + w[i % 2] + f32(u64(big >> 100));
}

with entry {
    y = tensor[f32, _]([-5.0, 0.5, 2.5, 9.0]);
    c = Clamp(lo=0.0, hi=2.0);
    kernel(clamped).run(4, c, array[f32, 2](0.0, 100.0), u128(3) << 100, y);
    print(y.tolist(), c.lo, c.hi);
}
```

```output
[2.0, 103.5, 5.5, 106.0] 0.0 2.0
```

## A tensor over an array

In a kernel, `tensor[f32, 4, 4](view=a)` of an array local `a` is a tensor over
the array's memory. Its dimensions are all known, and it has as many elements as
the array, of the array's element type (`E1235` otherwise). Its items,
`t.vector(...)` and `t.store(...)` read and write the array in place, and it is
passed to another kernel function as any tensor is. A local is bound to one
once.

It is a kernel's alone: run in ordinary code, it raises `RuntimeError`.

```jac
import from accel { tensor, kernel }

def row_sums(t: tensor[f32, 4, 4], out: tensor[f32, _]) {
    for r in range(4) {
        out[r] = t.vector(r, 0, 4).sum();
    }
}

def stacked(i: int, out: tensor[f32, _]) {
    a = array[f32, 16]();
    t = tensor[f32, 4, 4](view=a);
    for r in range(4) {
        for c in range(4) {
            t[r, c] = f32(r * 4 + c) * 0.5;
        }
    }
    a[15] = 100.0;
    row_sums(t, out);
    out[4] = a[6];
}

with entry {
    out = tensor[f32, _](shape=5);
    kernel(stacked).run(1, out);
    print(out.tolist());
    try {
        stacked(0, out);
    } except RuntimeError as e {
        print("RuntimeError:", e);
    }
}
```

```output
[3.0, 11.0, 19.0, 119.5, 3.0]
RuntimeError: a tensor over an array is a kernel's: it runs where a kernel calls it
```

## Data in the image

A global declared as an array, whose value is a compile-time list, a bytes literal or an
expression of them, is data: the compiler evaluates the value and writes it into the program's
image as the global's value at start. No code runs to make it, so it costs a program's start
nothing and is there before any code runs, which is where a table of constants, a string's
bytes or a file's belong, and what a program with no runtime needs.

```jac
import from jaclang.comptime { align }

struct Step {
    has code: u16 = 0,
        gain: f32 = 0.0;
}

comptime def pack(a: int, b: int) -> int {
    return (a << 8) | b;
}

glob codes: array[int, _] = [pack(1, 2), pack(3, 4)] + [0] * 2,
     greeting: array[u8, _] = b"asm\n",
     steps: array[Step, _] = [Step(code=7, gain=1.5), Step(code=8)],
     tally: int = 40,
     slots: array[ptr[u8], _] = [addressof(greeting), ptr(scaled), None];

@align(64)
glob lanes: array[f32, _] = [0.25, 0.5, 0.75, 1.0] * 4;

def scaled(x: int) -> int {
    return x * 2 + tally;
}

with entry {
    print(codes, len(codes), greeting, steps);
    call = Callable[[int], int](slots[1]);
    print(slots[0][0], call(5), int(slots[2]), int(addressof(lanes)) % 64, len(lanes));
}
```

```output
[258, 772, 0, 0] 4 [97, 115, 109, 10] [Step(code=7, gain=1.5), Step(code=8, gain=0.0)]
97 50 0 0 16
```

- **The value** is what the compiler evaluates
  ([Compile-time values](../language/compile-time-values.md)): a list or a tuple, `+` of two,
  `*` by an int, a call of a `comptime def`, a `comptime` global, bytes, and
  [`embed(path)`](../language/compile-time-values.md#embed), a file's bytes.
- **Each item is fitted to the array's item type**: a number that fits it (`E1126`), a struct of
  plain data made by its class's call, another array's list, or an address. Bytes fill an array
  of `u8` or `i8`. An item of another kind is `E1053`, and another count than the array holds
  is `E1235`.
- **The length is counted where it is written `_`**: `array[u8, _]` is as long as the value.
  `_` is for such a global alone: a global with no value or with a value made as the program
  runs and a parameter's or a local's type each need the number (`E1421`).
  An empty list or empty bytes give length zero.
- **An address is data too.** `addressof(g)` of a global held in place, `ptr(f)` of a named
  function whose parameters and result are numbers and pointers, and `None`, no address, are
  compile-time values in such an array, so the image holds a table of strings or a table of
  functions, each address filled in where the program is loaded
  ([Pointers and native memory](../interop/pointers-and-native-memory.md)).
- **It is the global's value at start**, and the global is written afterwards as any other.
- **A decorator before the `glob` aligns it**: `@align(64)` holds each global the `glob`
  declares at a multiple of 64 bytes, where an aligned load, a page or a cache line needs it
  ([Decorators](../language/decorators.md)).

A global array made with the array's own call (`glob zeros: array[f32, 4] = array[f32, 4]();`)
is made as its module starts, as before. A space that runs on CPython or JavaScript has no
image to hold data in, and refuses a global array made of compile-time values (`E5090`).

## In a cpython or JavaScript space

A cpython or JavaScript space holds an array as a list of its elements of its
own, and the same value: copied where native code copies one, an element read
and written at an index of the array's alone (`IndexError` for a negative one),
compared and hashed by its elements, printed as a list, boxed into an `any` as a
list and made again of one (`ValueError` for another length, `OverflowError` for
a sized int out of its element type's range). An array of pointers is refused
there, as a pointer is (`E1540`).

Such a space holds a 128-bit int as its host's int, a Python int or a JavaScript
BigInt, checked against its type's range as natively.

It has no vectors and no narrow floats, nor arrays of them (`E1540`; see
[What code needs from the place it runs](requirements.md)).

## What is rejected

```jac
# expect: E1235, E1412, E1420, E1421, E0033, E1504, E1110, E5090
def pair -> array[f32, 2] {
    return array[f32, 2](1.0, 2.0);
}

with entry {
    a = array[f32, 4]();
    b = array[f32, 3](1.0, 2.0);
    c = a[4];
    s = array[simd[f32, 4], 2]();
    z = array[f32, -1]();
    n = 3;
    r = array[f32, n]();
    pair()[0] = 3.0;
    lt = a < a;
    im = iter([array[f32, 2]()]);
}
```

| Code | Line | Why |
|---|---|---|
| `E1235` | `array[f32, 3](1.0, 2.0)` | an array is made of no value, one value, or as many as it holds |
| `E1412` | `a[4]` | a literal index outside the array |
| `E1420` | `array[simd[f32, 4], 2]` | an array holds numbers, structs of plain data or arrays |
| `E1421` | `array[f32, -1]` | the length cannot be negative |
| `E0033` | `array[f32, n]` | the length is a compile-time int |
| `E1504` | `pair()[0] = 3.0` | the call's result is a temporary copy |
| `E1110` | `a < a` | arrays compare with `==` and `!=` alone |
| `E5090` | `iter(...)` | an iterator holds no array yet |
