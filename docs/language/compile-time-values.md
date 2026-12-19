---
description: What a compile-time value may be and compute (ints of any size, floats, strs, bytes, collections, structs of plain data), what the evaluator runs, how a value is read where code runs, and target(), define(), bits(), signed(), sizeof(), alignof(), offsetof() and embed() from jaclang.comptime.
keywords: compile-time value, target, define, value of the build, vector_bits, bits, signed, sizeof, alignof, offsetof, embed
---
# Compile-time values

The compiler evaluates every `comptime` expression (see
[Compile-time evaluation](compile-time.md) for where `comptime` appears).
This page says which values it can hold, what it computes and how, and how
a compile-time value becomes part of the running program.

## The values

| Kind | Examples |
|---|---|
| `int` | `42`, `2 ** 100`, `i8.MAX`, `u128.MAX`. Exact, of any size. |
| `float` | `1 / 3`, `0.5`, `float(7)` |
| `bool` | `True`, `1 == 1.0` |
| `str` | `"neo" + "jac"` |
| `bytes` | `b"\x7fELF"`, `b"\x00" * 16`, `embed("logo.bin")` |
| `None` | `None` |
| An enum member | `Color.GREEN` |
| A sum variant holding plain data | `Shape.Circle(r=3)`, `Shape.Empty` |
| A struct of plain data | `Layout(rows=3, scale=0.25)` |
| `list`, `tuple`, `set`, `dict` of these | `[1, 2]`, `(1, "x")`, `{1, 2}`, `{"a": 1}` |

An `obj`, or a struct that is not plain data (one holding a `str`, a list or
any other reference), is not a compile-time value (E0108, with the reason).

Any of these is held by a module's `comptime` global and by a class's
compile-time member (`comptime ZERO: Version = Version();` in a struct, or a
member an interface requires; see
[Interfaces](interfaces.md#compile-time-members)).

A member declared with `type` can hold a fixed array or vector type. For
example, `comptime Row: type = array[i32, 3];` in `Batch` lets a program
write `row: Batch.Row = array[i32, 3](1, 2, 3);`. The same rule applies
to `simd[i32, 4]`. A local variable named `array` or `simd` keeps its
usual indexing behavior.

## Ints

Compile-time ints are exact and of any size, as Python's are: their
arithmetic never overflows, and `int()` of a float is exact too. An int of
more than 65536 bits is refused (E0108). `i8.MAX`, `u128.MAX` and the other
sized types' `MIN` and `MAX` are compile-time ints.

A sized conversion's value (`u64(8)`, `i8(-100)`) carries its type's width
into a wrapping or a saturating operation, which is of that width as where
code runs: `u64(8) *% 8` is 64, `u8(250) +% 10` is 4, `i8(100) +| 100` is
127. The other operand is a plain int or of the same sized type; such an
operation with no sized operand has no width to take (E0108). Every other
operation of a sized value is exact, as an int's is.

## Floats

Compile-time float arithmetic is Python's, computed in 64-bit floats exactly
as the program would compute it, and mixed with ints by Python's rules: `1 /
3` is a float, `2 ** -1` is 0.5, `1 == 1.0` is `True`, `7.5 // 2` is 3.0,
`-7 % 2.5` is 0.5. `float()`, `int()`, `abs()`, `min()`, `max()` and
`round()` (to an int, or to a number of digits, which may be negative:
`round(1234.5, -1)` is 1230.0) work as Python's do.

An int and a float compare exactly, as in Python, whatever the int's size:
`2 ** 53 + 1 == 2.0 ** 53` is `False`. Where code runs, the int is first
converted to a `float` (see [Numbers](numbers.md)), so the same comparison
of two variables is `True` there. `1.0 is 1` is `False`.

What would raise, or would not be a finite float, is an error when the
program compiles (E0108): a division by zero, a float overflow, a negative
number to a fractional power.

```jac
comptime THIRD = 1 / 3;
comptime HALF = 2 ** -1;
comptime BIG: u128 = int(1e30);
comptime ROUNDED = round(2.5) + round(3.5);
comptime TWO_PLACES = round(2.675, 2);
comptime MIX = min(3, 1.5) + max(2, 4) + abs(-2.5);
comptime TRUNC = int(-3.9);
comptime FLOORED = 7.5 // 2;
comptime REM = -7 % 3;
comptime TOP: u128 = u128.MAX;
comptime SUM: int = i8.MAX + u8.MAX;
comptime TENS = round(1234.5, -1);
comptime EXACT = 2 ** 53 + 1 == 2.0 ** 53;
comptime PART = "ne" in "neo" and "x" not in "neo";

with entry {
    print(THIRD, HALF, BIG, ROUNDED, TWO_PLACES);
    print(MIX, TRUNC, FLOORED, REM, TOP, SUM);
    big = 2 ** 53 + 1;
    near = 2.0 ** 53;
    print(TENS, EXACT, big == near, PART);
}
```

```output
0.3333333333333333 0.5 1000000000000000019884624838656 6 2.67
8.0 -3 3.0 2 340282366920938463463374607431768211455 382
1230.0 False True True
```

## What the evaluator computes

A compile-time expression, and a `comptime def`'s body, is ordinary Jac
limited to what the compiler evaluates:

| Evaluated | Not evaluated (E0108) |
|---|---|
| Arithmetic, comparison, `and`, `or`, `not`, bitwise operators on ints, and a conditional expression (`a if c else b`, its condition a `bool`) | A comprehension |
| `+` of strs, bytes, lists and tuples; `*` of a str, bytes, a list or a tuple by an int | An f-string |
| Indexing (`xs[0]`, `xs[-1]`, `d["k"]`, `s[0]`, and `b[0]`, an int) | A slice (`xs[1:]`) |
| `in` and `not in` on a list, tuple, set or dict, and of a str in a str | A chained comparison (`a < b < c`) |
| `len`, `min`, `max`, `abs`, `round`, `int`, `float` | `str()`, `sum()`, `sorted()`, `divmod()` |
| `list(...)`, `tuple(...)`, `range(...)` | Methods of strs and lists (`.upper()`, `.append()`) |
| `d.keys()`, `d.values()`, `bytes.decode()` for UTF-8 | `d.items()`, `d.get()` |
| Calls of `comptime def` functions | Calls of ordinary functions |

A `comptime def`'s body runs assignments (tuple targets and augmented ones
too), `if`, `while`, `for`, `break`, `continue`, `return` and calls of
other comptime functions, itself included. To build a list, concatenate
(`out = out + [x]`).

## Structs of plain data

A [struct](structs.md) of plain data (holding no reference) is a
compile-time value:

- it is made by its class's call, its fields bound by position or by name
  and the rest their defaults, each a compile-time value of its field's
  type;
- its fields read with `p.x`: in a `comptime if`, in a type's arguments and
  anywhere a compile-time value goes;
- two are equal where their fields are.

Integer fields keep their declared width, including `i128` and `u128`.

The same rules for binding fields apply to a [sum](enums.md) variant
constructed at compile time. Two values of a sum are equal when both
their variants and the fields in them agree. A global array of these values
retains the variant tag and the fields of each item.

Where code runs it is the struct its literal makes (`Layout(rows=3,
scale=0.25)`), held in place, and a field read where code runs is that
field's literal. A `comptime` parameter takes one: the function is copied
for each value.

```jac
import from accel { tensor }

struct Layout {
    has rows: int = 4,
        scale: float = 1.0;
}

comptime LAYOUT = Layout(rows=3, scale=0.25);

comptime assert LAYOUT == Layout(3, 0.25) and LAYOUT.rows == 3;

def grid -> tensor[f32, LAYOUT.rows, 2] {
    return tensor[f32, LAYOUT.rows, 2](fill=LAYOUT.scale);
}

def placed(comptime l: Layout, x: float) -> float {
    comptime if l.rows > 2 {
        return x * l.scale;
    } else {
        return x;
    }
}

with entry {
    print(grid().tolist(), placed(LAYOUT, 2.0), placed(Layout(rows=1), 2.0));
    mine = LAYOUT;
    mine.rows = 9;
    print(mine, LAYOUT);
}
```

```output
[0.25, 0.25, 0.25, 0.25, 0.25, 0.25] 0.5 2.0
Layout(rows=9, scale=0.25) Layout(rows=3, scale=0.25)
```

## Reading a compile-time value where code runs

A compile-time global or local read by code that runs is its value's
literal, of the type its declaration gives it. Without a declared type, an
int one is an `int` and a float one a `float`, so:

- **To read one as a sized int or a narrow float, declare its type**
  (`comptime W: u128 = 2 ** 100;`, `comptime F: f32 = 0.1;`) **or convert
  it by name** (`u8(A)`, `i128(W)`, `f32(H)`).
- **An undeclared global whose value an `int` does not hold is an error**
  (E1126): `comptime P = 2 ** 61 - 1;` is a global and
  `comptime M = 2 ** 100;` is not. `comptime M: u128 = 2 ** 100;` is.

```jac
comptime A = 7;
comptime W: u128 = 2 ** 100;
comptime F: f32 = 0.1;
comptime P = 2 ** 61 - 1;

with entry {
    small: u8 = u8(A);
    print(small, W + 1, F, type(F), i128(P) * i128(P));
}
```

```output
7 1267650600228229401496703205377 0.1 <class 'f32'> 5316911983139663487003542222693990401
```

## target()

`target()`, from `jaclang.comptime`, is what the build targets: a
compile-time record with these fields.

| Field | Value |
|---|---|
| `os` | `"darwin"`, `"linux"`, `"windows"`, `"wasi"` or `"uefi"` |
| `arch` | `"aarch64"`, `"x86_64"` or `"wasm32"` |
| `device` | `"cpu"` |
| `cpu` | The processor `--cpu` names (`"x86-64-v3"`, the machine's own for `native`), or the one jac.toml's [`[cpu]`](../reference/jac-toml.md#cpu) names for the architecture; `""` for the platform's baseline |
| `vector_bits` | The widest vector that processor computes with in one register: 128 on the aarch64 and x86-64 baselines, 256 with AVX2 (`x86-64-v3`), 512 with AVX-512 (`x86-64-v4`), 0 on `wasm32` |

A `comptime if` on it compiles only the branch it picks, so the other
branches may name what this target does not have. Among a module's
declarations and an archetype's members, it picks the declarations a target
has ([comptime if](compile-time.md#among-declarations-and-members)). The record itself is no
value of the program (E1245): `t = target()` is refused, while
`target().os` is a `str` code can read.

<!-- example: not checked: its output depends on the machine that builds it -->
```jac
import from jaclang.comptime { target }

def page_size -> int {
    comptime if target().os == "darwin" and target().arch == "aarch64" {
        return 16384;
    } else {
        return 4096;
    }
}

with entry {
    print(target().os, target().arch, target().vector_bits, page_size());
}
```

```text
darwin aarch64 128 16384
```

That is its output on an Apple-silicon Mac; built with
`--target linux-x86_64 --cpu x86-64-v3` it prints `linux x86_64 256 4096`.

## define()

`define(name)`, from `jaclang.comptime`, is a value of the build: what the table of the
C module that lists the module in its `jac` gives the define `name`, for the target being built
([C modules](../interop/c-modules.md#the-manifest)). The defines are the table's own, its target
table's and the module's files table's, as Clang is given them for the C the module was ported
from. The value is

- a `str` for a quoted value (`HOME_DIR="{dir}"`), with `{lib}`, `{dir}` and `{platform}` filled
  as the build fills them when it compiles the module's C;
- an `int` for a number (`LEVEL=2`);
- `True` for a bare name (`PLAIN`).

It is read in compile-time code alone: a `comptime` global's or local's initialiser, a
`comptime if`'s condition, a `comptime def`. A compile-time global holding it is read where code
runs as any is, and `ptr[i8](HOME_DIR)` is its C string. The value is part of what the module is
built from: a build after the table changes it compiles the module again. A name the table does
not define, a module no table lists, and a call where code runs are E2383.

With this table in jac.toml, where `m/main.c` calls the Jac module's functions:

```toml
[c.m]
sources = ["main.c"]
jac = ["vals.jac"]
defines = ['HOME_DIR="{dir}"', "LEVEL=2", "PLAIN"]
```

<!-- example: not checked: it needs a C module's table -->
```jac
import from jaclang.comptime { define }

comptime HOME_DIR: str = define("HOME_DIR");

comptime LEVEL: int = define("LEVEL");

comptime PLAIN: bool = define("PLAIN");

def vals_home -> ptr[i8] {
    return ptr[i8](HOME_DIR);
}

def vals_level -> i32 {
    return i32(LEVEL);
}

def vals_plain -> i32 {
    return 1 if PLAIN else 0;
}
```

a C `main` printing `vals_home()`, `vals_level()` and `vals_plain()` prints the module's own
directory, `2` and `1`.

## bits(), signed() and sizeof()

`bits(T)` and `signed(T)`, from `jaclang.comptime`, describe a number type:

- `bits(T)` is how many bits a value of it is: `bits(i8)` is 8, `bits(int)`
  and `bits(float)` 64, `bits(f32)` 32, `bits(bf16)` 16, `bits(u128)` 128.
- `signed(T)` is whether it holds negative values: `True` for every int
  type but `u8` to `u128`, and for every float type.

Each is a compile-time value, so a body bounded by `Number` picks what a
type's width needs with `comptime if` (see
[How generic code is compiled](generics-compiling.md)). A type that is not a
number's is an error (E1570).

```jac
import from jaclang.comptime { bits, signed }

def describe[T: Number](x: T) -> str {
    comptime if bits(T) == 8 {
        return "a byte";
    }
    return f"{bits(T)} bits, signed {signed(T)}";
}

with entry {
    print(describe(u8(3)), describe(i32(4)), describe(f32(1.0)), describe(u128(1)));
    print(bits(int), bits(bf16), signed(u64), signed(f16));
}
```

```output
a byte 32 bits, signed True 32 bits, signed True 128 bits, signed False
64 16 False True
```

`sizeof(T)` is the bytes a value of `T` takes as C lays it out, for the target being built, as
C's `sizeof` is: a number type, a `bool`, a `ptr` (4 bytes on wasm32, 8 elsewhere), a C record,
a struct of those, with the padding C gives it, or an `array` of them. It is a compile-time
value too, so a generic body gets its type parameter's (`sizeof(T)`), and it says how many bytes
to ask C for (see
[Pointers and native memory](../interop/pointers-and-native-memory.md#records-in-place)). A
type C does not lay out, an `obj`, a `str` or a `list`, is an error (E1636).

```jac
import from jaclang.comptime { sizeof }

struct Pair {
    has a: i32 = 0,
        b: u8 = 0;
}

def twice[T: Number](x: T) -> int {
    return sizeof(T) * 2;
}

with entry {
    print(sizeof(u8), sizeof(int), sizeof(bool), sizeof(ptr[u8]));
    print(sizeof(Pair), sizeof(array[Pair, 4]), twice(i16(1)), twice(1.0));
}
```

```output
1 8 1 8
8 32 4 16
```

The other compile-time helpers of `jaclang.comptime`, which read a type's
fields and members, are on [Reflection](reflection.md).

## alignof()

`alignof(T)` gives the alignment in bytes that the target ABI requires for `T`.
An address is aligned for `T` when it is a multiple of that value. The compiler
evaluates the query for each generic specialization and accounts for a struct's
`@align` and `@packed` declarations. An array takes the alignment of its element.
As with `sizeof`, a type without a C layout gives E1636.

```jac
import from jaclang.comptime { alignof, sizeof }

def alignment[T] -> int {
    return alignof(T);
}

with entry {
    print(sizeof(array[u32, 3]), alignment[array[u32, 3]]());
}
```

```output
12 4
```

## offsetof()

`offsetof(T, "field")`, from `jaclang.comptime`, is how many bytes into a value of `T` the
field starts, as C's `offsetof` is: `T` a [struct](structs.md) or a C record, the field named
by a compile-time `str`. It is a compile-time int, so an array's length and an
[asm body](impl.md#asm-bodies)'s operand take it, where a field is read at its place in
memory.

```jac
import from jaclang.comptime { offsetof, sizeof }

struct Step {
    has code: u16 = 0,
        gain: f32 = 0.0,
        next: u64 = 0;
}

comptime GAIN_AT: int = offsetof(Step, "gain");

with entry {
    print(offsetof(Step, "code"), GAIN_AT, offsetof(Step, "next"), sizeof(Step));
}
```

```output
0 4 8 16
```

A type that has no fields C lays out is an error (E1243), a field the type has not is E1030,
and a bit-field, which starts at no byte, is E0108.

## embed()

`embed(path)`, from `jaclang.comptime`, is a file's bytes as the program is built: a
compile-time `bytes`. The path is a compile-time `str`, read from the directory of the source
file that names it. The file is an input of the build, as a source file is: a build after it
changed is a new build.

To read UTF-8 text, use `comptime TEXT = embed("message.txt").decode();`. The optional
encoding argument accepts `"utf-8"`, `"utf8"` or `"utf_8"` in any case. Invalid UTF-8 and
other encodings produce E0108. Decoding preserves line endings.

What a program does with the bytes is what it does with any compile-time bytes. Most often they
are a global array's value, which puts them in the program's image with no code run to make
them ([Arrays](../accel/arrays.md#data-in-the-image)). This program, saved as
`main.jac`, holds its own source:

```jac
import from jaclang.comptime { embed }

comptime SOURCE = embed("main.jac");
comptime FIRST: int = SOURCE[0];

glob text: array[u8, _] = embed("main.jac");

with entry {
    print(FIRST, text[0], text[1], text[2], len(text) == len(SOURCE));
}
```

```output
105 105 109 112 True
```

A file that cannot be read is an error (E0108, with the reason).

## What is rejected

```jac
# expect: E0108 x7, E1126, E1245, E1570, E1636, E2383
import from jaclang.comptime { target, bits, sizeof, define }

obj Thing {
    has n: int = 0;
}

struct Named {
    has name: str = "";
}

comptime A = 1e308 * 10;
comptime B = (-8.0) ** 0.5;
comptime C = 2 ** 70000;
comptime D = 1 // 0;
comptime E = [i for i in range(3)];
comptime T = Thing(n=1);
comptime N = Named(name="x");
comptime M = 2 ** 100;
comptime H: str = define("HOME_DIR");

def f -> int {
    t = target();
    return bits(str) + sizeof(Thing);
}
```

| Code | Meaning |
|---|---|
| E0108 | The compiler cannot evaluate this: it would raise (division by zero, float overflow, a negative number to a fractional power), it makes an int of more than 65536 bits, the evaluator does not run it (a comprehension, an f-string, a slice, a method), or the value is no compile-time value (an `obj`, a struct holding a reference). |
| E1126 | A compile-time int does not fit the type it is read as. |
| E1245 | `target()`'s record (or a type) is used as a value of the program. |
| E1570 | `bits()` or `signed()` of a type that is not a number type. |
| E1636 | `sizeof()` or `alignof()` requires a C layout. An `obj`, a `str`, a `list` and a struct holding any of them lack one. |
| E2383 | `define()` in a module no C module's table lists, of a name the table does not define, or where code runs. |

## Differences from Python and the reference design

- Python computes module constants when the module is imported, with
  everything the language has. Here a compile-time value is computed by
  the compiler, which runs only what the table above lists.
- A compile-time int is exact, as Python's int is, though an `int` where
  code runs is 64 bits (see [Numbers](numbers.md)).
