---
description: Binding a C library from Jac with an import block of declarations - functions, records, globals, callbacks and variadics - how the library is named and found on each platform, and how a program links.
keywords: C library, import from c, C record, opaque C type, C global, C callback, C variadic, library import, FFI
---
# C libraries

A Jac module calls a C library by declaring what it uses of it. The declarations go in the braces
of an `import from <library>` statement; nothing else is needed: no header, no wrapper, no build
step.

```jac
import from c {
    obj div_t {
        has quot: i32,
            rem: i32;
    }

    def labs(x: int) -> int;
    def strlen(s: str) -> u64;
    def div(num: i32, den: i32) -> div_t;
}

import from m {
    def sqrt(x: f64) -> f64;
    def modff(x: f32, whole: &mut f32) -> f32;
}

with entry {
    print(labs(-7), strlen("héllo"), sqrt(2.0));
    d = div(17, 5);
    print(d.quot, d.rem);
    whole = f32(0.0);
    frac = modff(f32(2.75), &mut whole);
    print(whole, frac);
}
```

```output
7 6 1.4142135623730951
3 2
2.0 0.75
```

`c` is the C library and `m` its mathematics. The block declares C functions (`def` with no
body), C records (`obj`), and C globals (`glob`). Each is a name of the importing module, used
like any other. Native code calls C: a program, or a native or wasm space of an app; code of a
cpython, node, browser or hermes space that uses a C function, record or global is refused
(E1540, "needs C code").

The declarations are the program's statement of the C interface. Nothing checks them against
the library: a declaration that disagrees with the C function it names is undefined behavior, as
a wrong prototype is in C. To have Clang read the real headers instead, make the code a
[C module](c-modules.md).

Related pages: [pointers and native memory](pointers-and-native-memory.md) for `ptr[T]`, views
and `pin`; [opening a library as the program runs](dl.md) for libraries that may be absent;
[C modules](c-modules.md) for C source compiled into the program; [C and C++](c-and-cpp.md) for
building a library with `neojac cc`. The other direction, a Jac module built as a C library, is
`neojac build --lib`: see [Building programs](../toolchain/build.md) (`neojac docs build`).

## Types in a declaration

A parameter, a result and a record field are written in these types. Anything else is refused
(E5090).

| Jac type in the declaration | C type |
|---|---|
| `int` | A 64-bit signed integer: `int64_t`, `long long`, `long` on Linux and macOS |
| `i64`, `u64` | `int64_t`, `uint64_t` (`size_t` on 64-bit targets) |
| `i128`, `u128` | `__int128`, `unsigned __int128`, by value on Linux, macOS, Windows and wasm32. On `windows-x86_64`, the caller passes a pointer to a 16-byte-aligned copy and the callee returns all 128 bits in a vector register. |
| `i32`, `u32`, `i16`, `u16`, `i8`, `u8` | The integer of that width and sign (C's `int` is `i32`) |
| `bool` | C's one-byte `bool` |
| `float`, `f64` | `double` |
| `f32`, `f16`, `bf16` | `float`, `_Float16`, `__bf16` |
| `str` | `const char *`, NUL-terminated, UTF-8; `None` is `NULL` |
| `bytes`, `bytearray` | A pointer to the first byte; C is not told the length; `None` is `NULL` |
| `str \| bytes \| bytearray` (parameters only) | A pointer to the first byte of whichever it is given |
| `ptr` | `void *`; for a parameter, `None` is `NULL` |
| `ptr[T]` | `T *`; for a parameter, `None` is `NULL` |
| `ptr[T] \| &T` (parameters only) | `const T *`: a pointer the function only reads through |
| A C record declared in an import block | That `struct`, by value |
| `simd[T, N]` (a function's parameters and result) | A vector that fills a register of the target: `__m128`, `__m256i`, `float32x4_t` ([Vectors](#vectors)) |
| `Callable[[P, ...], R]` | A pointer to a function of that signature; `None` is `NULL` |
| `None`, or no result type | `void` |
| `&T`, `&mut T` (parameters only) | `const T *`, `T *`: the address of the caller's variable |

A C or Rust 64-bit signed integer is an `int`, the integer Jac code computes with, and an
unsigned one is a `u64`. The sized types are described in [Numbers](../language/numbers.md)
(`neojac docs numbers`). A sized result widens to `int` where one is wanted.

A `bool` crosses as the platform's C ABI passes `_Bool`, whichever side defines the function: a
`bool` a C function returns is its byte's low bit, whatever the byte's other bits hold (code
compiled with optimisations may leave them set), and a `bool` Jac gives is 0 or 1, widened as C's
compilers expect. A `bool` in a record's field, or behind a pointer, is a byte, as in C.

An `i8`, `u8`, `i16` or `u16` crosses the same way: one Jac gives (an argument, or the result of a
Jac function C calls) is extended to 32 bits as its type says, by its sign for `i8` and `i16` and
with zeros for `u8` and `u16`, as Clang has the caller extend it on x86_64 Linux, on Apple silicon
and on wasm32, and one C gives is read by its own bits alone, as Windows and aarch64 Linux leave
the rest to the reader.

An `i128` or `u128` crosses whole, as Clang passes `__int128` for the target: as one 128-bit value
on x86_64 and aarch64 Linux, on macOS and on wasm32. A C variadic argument of one is passed the
same way. On windows-x86_64 a declaration that uses one is refused (E5090), and so is a variadic
argument of one (E1157).

The other way, the width is the library's, not the program's: an `int` given to a C function's
sized-int parameter, or stored in a C record's sized-int field, narrows to that type, and a
`float` to an `f32`. The int is checked as the program runs, as `i32(n)` checks it: a value the
type cannot hold raises `OverflowError` where the call or the store is, and a compile-time int
that does not fit is refused when the program compiles (E1126). A `float` rounds as `f32(x)`
rounds it, never raising: past `f32`'s range it is an infinity, and a NaN stays a NaN. Nothing
else narrows: an `i64` given where an `i32` is declared is still E1053, and a Jac function's
`i32` parameter takes an `int` only converted by name, `i32(n)`.

```jac
import from c {
    def strtol(s: str, end: ptr[ptr[u8]], base: i32) -> int;
    def toupper(c: i32) -> i32;
    def atof(s: str) -> float;
    def abs(x: i32) -> i32;
}

with entry {
    rest = ptr[u8]();
    print(strtol("42abc", &mut rest, 10), chr(rest[0]));
    n = -5;
    total: int = abs(n) + 1;
    print(total, chr(toupper(ord("a"))), atof("2.5") * 2);
    try {
        abs(n * 1000000000);
    } except OverflowError as e {
        print("abs:", e);
    }
}
```

```output
42 a
6 A 5.0
abs: integer overflow
```

### Strings

A `str` argument reaches C as a pointer to its UTF-8 bytes, NUL-terminated, valid for the call.
A `str` result is copied into a new Jac `str` up to the first NUL; C keeps ownership of its
buffer. `None` is C's `NULL` both ways: a `None` argument passes `NULL`, and a result C returns
as `NULL` is `None`. Write `str | None` where C documents either, as the type says so to a
reader; a `str` is the same type to the compiler. A parameter declared as a union of `str`,
`bytes` and `bytearray` takes any of them, for a C function that reads bytes of a given length
through a `const char *`:

```jac
import from c {
    def getenv(name: str) -> str | None;
    def strlen(s: str | bytes | bytearray) -> int;
}

with entry {
    print(getenv("NEOJAC_DOCS_NO_SUCH_VARIABLE"));
    print(strlen("four"), strlen(b"abc\x00zz"), strlen(bytearray(b"hello\x00")));
}
```

```output
None
4 3 5
```

Declare a result as a pointer where the address itself is wanted, and test it:

```jac
import from c {
    def strchr(s: str, c: i32) -> ptr[u8];
    def strlen(s: ptr[u8]) -> u64;
}

with entry {
    at = strchr("key=value", ord("="));
    if not at.is_null() {
        n = int(strlen(at + 1));
        print(bytes((at + 1).view(n)).decode());
    }
    print(strchr("key", ord("=")).is_null());
}
```

```output
value
True
```

`bytes` and `bytearray` arguments pass the address of their first byte. C writes into a
`bytearray` in place:

```jac
import from c {
    def snprintf(buf: bytearray, n: int, fmt: str, *args: VaList) -> i32;
}

with entry {
    buf = bytearray(32);
    n = snprintf(buf, len(buf), "%s=%d %.1f", "x", 42, 2.5);
    print(n, buf[:n].decode());
}
```

```output
8 x=42 2.5
```

A string literal is C's static text where a pointer is wanted: `ptr[i8]("text")` is C's
`"text"`, its UTF-8 bytes NUL-ended, and `ptr[u16]("text")` and `ptr[u32]("text")` are C's
`u"text"` and `U"text"`, UTF-16 and UTF-32, NUL-ended. `ptr[i8](b"caf\xe9")` (and `ptr[u8]`, `ptr`)
of a bytes literal is its bytes as they are, NUL-ended: C's string of bytes that are not UTF-8
text. `ptr[array[i8, N]]("text")` is the same bytes as an array's place, `N` the literal's bytes
with the NUL (5 for `"text"`; another `N` is E1235), which C++'s `const char (&)[N]` takes.
Each is data of the program, made where it is compiled and never freed, and static data in a
`glob`'s value. Wide text, and an array's place, are made of a literal alone (E1619):

```jac
import from c {
    def memcmp(a: bytes, b: ptr[u16], n: u64) -> i32;
}

with entry {
    wide = ptr[u16]("héllo");
    four = ptr[u32]("ok");
    print(wide[0], wide[1], wide[5], four[0], four[1], four[2]);
    made = ("abc" + str(3) + "\0").encode("utf-16-le");
    print(memcmp(made, ptr[u16]("abc3"), u64(10)));
}
```

```output
104 233 0 111 107 0
0
```

### Variadic functions

`*args: VaList` as the last parameter makes the declaration variadic: C's `...`, which it is
the one way to write. Each extra argument is passed
as C's default promotions pass it: an integer as a 64-bit word, a float as a `double`, a `str`,
`bytes`, `bytearray` or pointer as an address. A function is passed through `...` as C passes a
function pointer there, as the pointer it is: `ptr(f)` (see [Callbacks](#callbacks)). Any other
argument is refused (E1157), a function value as it is among them. A C function takes no
`**kwargs` (E1158). The extra arguments are given to the variadic parameter, and are lent for the
call as every parameter of a C function is ([Passing addresses](#passing-addresses)): a pointer
into what the caller also lends (`s.c_str()` of a string) may be given. `*args: own VaList` takes
them over, so a borrow given to it is E1306.

In native code, `Callable[[i32, ...], i32]` is a pointer to a C variadic function taking an
`i32` followed by zero or more arguments. The ellipsis comes last inside the parameter list.
The call checks the fixed arguments and applies the same default promotions to the rest as a
direct call. For example, a `u8` is promoted to C's `int`, and an `f32` is promoted to `double`.
A function declared or defined with `*args: VaList` can supply the pointer. A fixed-arity
function cannot. Arguments are lent for the call. A variadic function that takes ownership
of an argument cannot supply this pointer (E5090).

Use `Callable[[i32, ...], i32] | None` when the pointer can be null. A cast from a nullable
pointer keeps the null when Jac infers the result. Calling a null pointer raises `TypeError`.
A destination that requires a non-null pointer still requires a null check (E1121).

A parameter typed `VaList` without the star is C's `va_list`: `def vsnprintf(buf: ptr[i8], n: int,
fmt: ptr[i8], ap: VaList) -> i32;` takes the list a function of C's `...` is given.

### Functions of C's variadic arguments

A Jac function defined with `*args: VaList` last takes C's variadic arguments by the C ABI: it
C calls it through its module's face ([Calling Jac from C](c-modules.md#calling-jac-from-c)).
Jac calls it with the same promotions (E1157). A Jac caller can catch an exception it raises,
even when the same function is exported to C. Only calls from C use the C boundary's exception
handling. Its result is what any function C
calls gives ([Calling Jac from C](c-modules.md#calling-jac-from-c)), an `i128` or a `u128` among
them, given whole as the target's C calling convention gives one
(`def:pub summed(n: int, *rest: VaList) -> u128`, called from C as
`summed(2, (uint64_t)3, (uint64_t)4)`). In its body `args` is the list of arguments.

- `args.next[T]()` reads the next argument as `T`, as C's `va_arg` does. `T` is what C's `...`
  carries after its promotions: `i32`, `u32`, `i64`, `u64`, `int` (C's word), `float` (a
  `double`) or a `ptr`; another type is refused (E1646).
- `args.copy()` is a list at the same place, which reads on apart from `args` (C's `va_copy`).
- `args` given to a parameter typed `VaList`, of a C function or of a Jac one, is C's `va_list`
  passed on, as C's ABI passes it: the giver's own list on x86-64's System V (Linux, macOS), where
  a `va_list` is an array given as its address, so that a reader there advances it; and a copy on
  AArch64's AAPCS (Linux), Apple's arm64, Windows and wasm32, where the giver's list stays where
  it was. As in C, a list given on is ended without being read again.
- `addressof(args)` is the list's address, a `ptr[VaList]`, C's `va_list *`: `p[0]` is the list it
  points at, where it is, so `p[0].next[T]()` and `p[0].copy()` read the giver's own list on every
  target, and a function that reads through the pointer advances it for its giver. `ptr[VaList]()`
  is the null one. A list is never written through the pointer (E1169): `copy()` copies one.
- The list ends where its scope does, as C's `va_end` ends it.

```jac
import from c {
    def vsnprintf(buf: ptr[i8], n: int, fmt: ptr[i8], ap: VaList) -> i32;
    def calloc(n: int, size: int) -> ptr[i8];
}

def total(n: i32, *args: VaList) -> i64 {
    t = i64(0);
    for i in range(n) {
        t += i64(args.next[i32]());
    }
    return t;
}

def say(buf: ptr[i8], fmt: ptr[i8], *args: VaList) -> i32 {
    return vsnprintf(buf, 64, fmt, args);
}

with entry {
    buf = calloc(64, 1);
    print(total(i32(3), i32(1), i32(2), i32(3)), say(buf, ptr[i8]("%d-%.1f"), i32(7), 1.5));
}
```

```output
6 5
```

Such a function is C's: what it raises reaches no Jac caller, and is reported where it returns
to its caller, as an exception of any Jac function C calls is. A `VaList` is a parameter or a
local of the function that holds it, never a field, a global, a result or an item of a
collection (E1169); a `ptr[VaList]` is plain data, which any of them may hold. Native and wasm; refused on any other host (E5090). This is how `neojac
port` writes a C function defined with `...` ([Porting C](port-c.md)).

C's `printf` writes through the C library's own buffer, which Jac's `print` does not share:
mixing the two can reorder a program's output. Format into a buffer with `snprintf`, as above,
or use `print`.

### Vectors

A C function that takes or gives a vector is declared with [`simd[T, N]`](../accel/vectors.md),
the vector of the same lanes: `__m128` and `float32x4_t` are `simd[f32, 4]`, `__m128d` is
`simd[float, 2]`, `uint8x16_t` is `simd[u8, 16]`, and `__m128i` and `__m256i`, which C types as 64-bit
lanes whatever an instruction makes of them, are `simd[int, 2]` and `simd[int, 4]`. The vector is
passed and returned as the platform's C calling convention passes it, in a vector register where
it has one free.

<!-- example: not checked: a library of the reader's own -->
```jac
import from mix {
    def mix_blend(a: simd[f32, 4], b: simd[f32, 4], t: f32) -> simd[f32, 4];
    def mix_sum(v: simd[u8, 16]) -> int;
}
```

- **A lane is an integer of 8 to 64 bits, an `f32` or a `float`,** and the vector fills a
  register of the target: 128, 256 or 512 bits on x86-64, 64 or 128 bits on AArch64. Any other
  vector is no C type (E5090), and none is on `wasm32`.
- **A 256-bit vector is passed in an AVX register and a 512-bit one in an AVX-512 register.** A
  program built for a processor without them (the x86-64 baseline has neither) cannot call such
  a function, and its declaration is E2355. `x86-64-v3` is a processor with AVX2 and `x86-64-v4`
  one with AVX-512: a project names its processor in jac.toml's
  [`[cpu]`](../reference/jac-toml.md#cpu), and
  [`--cpu`](../toolchain/build.md#--cpu-a-newer-processor) names one for a build.
- **A vector crosses as a function's parameter or result.** It is no field of a C record, no
  parameter of a callback and no C global (E5090). A `ptr[simd[T, N]]` is a pointer to one, which
  steps by the vector's size.

The processor vendors' intrinsics (`_mm_add_ps`, `vaddq_f32`) are C functions of vectors, which
neojac carries as modules of the standard library: see [machine](../library/machine.md).

## Records

An `obj` with fields in an import block is a C `struct`. Its fields are laid out as C lays them
out (same sizes, alignment and padding), and it passes to and from C functions by value with the
platform's C ABI. It is constructed and read as any object is: `div_t(quot=1, rem=2)`,
`d.quot`. Fields left out are zero.

A record's fields are of the types in the table above, other records included, and a
[struct](../language/structs.md) or union the program declares that holds only C plain data
(numbers, pointers, function pointers, and arrays, records and structs of those): a struct is laid
out as C lays out a struct of its fields, so it is that C record wherever C data holds it, a
record's field or a global of an import block ([Globals](#globals)), as the header `neojac port`
keeps beside a ported module declares it. A struct that holds a reference is no C data (E5090). A
record has no bases, methods, static fields or properties (E5090), and cannot contain itself
(E1150): link records through `ptr[T]` fields.

A field of an `obj` or a struct whose type is a C record keeps the record in the object's own
memory, as a C member is, and has a record's value semantics there: reading the field as a value
copies it, a field of it is read and written in place, and assigning the field copies the record
in. `addressof(t.pair)` is the field's own address, good while the object lives, and
`held[T](pair=p)` finds the object back from it
([An object found by a record it keeps](pointers-and-native-memory.md#an-object-found-by-a-record-it-keeps)).
A field typed `Pair | None` holds a reference to a record, not the record.

```jac
import from c {
    obj Pair {
        has a: i32,
            b: f32;
    }
}

obj Tally {
    has n: int,
        pair: Pair,
        last: Pair | None = None;
}

with entry {
    t = Tally(n=1, pair=Pair(a=i32(3)));
    w = t.pair;
    w.a = i32(9);
    t.pair.b = f32(1.5);
    o = Pair(a=i32(5));
    t.last = o;
    o.a = i32(6);
    print(t.pair.a, t.pair.b, w.a, t.last.a if t.last is not None else 0);
    t.pair = o;
    o.a = i32(7);
    print(t.pair.a, o.a);
}
```

```output
3 1.5 9 6
6 7
```

A record C declares packed or aligned is declared so: `@packed`, `@packed(n)` and `@align(n)`
(from `jaclang.comptime`) lay it out as C's `__attribute__((packed))`, `#pragma pack(n)` and
`__attribute__((aligned(n)))` do, as they do a struct's ([Decorators](../language/decorators.md#packed)):

```jac
import from jaclang.comptime { align, packed, sizeof }

import from c {
    @packed
    obj Header {
        has tag: u8,
            size: u32;
    }

    @align(16)
    obj Slot {
        has n: i32;
    }
}

with entry {
    h = Header(tag=u8(7), size=u32(300));
    print(sizeof(Header), sizeof(Slot), h.tag, h.size);
}
```

```output
5 16 7 300
```

An `obj` with no body is an **opaque type**: C knows its layout, the program does not. It has no
size, so it cannot be constructed or held by value (E1151). The program handles it as
`ptr[Name]`:

```jac
import from c {
    obj FILE;

    def tmpfile -> ptr[FILE];
    def fputs(s: str, f: ptr[FILE]) -> i32;
    def rewind(f: ptr[FILE]) -> None;
    def fgetc(f: ptr[FILE]) -> i32;
    def fclose(f: ptr[FILE]) -> i32;
}

with entry {
    f = tmpfile();
    if f.is_null() {
        raise OSError("no temporary file");
    }
    fputs("jac", f);
    rewind(f);
    print(chr(fgetc(f)), chr(fgetc(f)), chr(fgetc(f)), fgetc(f));
    fclose(f);
}
```

```output
j a c -1
```

### Bit-fields and arrays

A width after a field's type makes it a **bit-field**, as C's `unsigned ready : 1;`. Its type is
an integer type, or `bool`, at least that wide (E2263), and its width an integer literal (E0181).
The target's C layout determines how fields share a storage unit. Windows reserves
whole units and starts a new one when the storage size changes. On Linux AArch64,
unnamed bit-fields contribute to the record's alignment. Reads sign-extend signed
fields. Writes truncate the value to the field width and preserve neighboring bits.
An unnamed field only pads. For example, `_: u32: 3` corresponds to `unsigned : 3;`,
and `_: u32: 0` to `unsigned : 0;`. A record can have several unnamed fields.
A struct and a union have bit-fields too, laid out the same way
([Structs](../language/structs.md#bit-fields)); any other archetype has none (E2262).

In a record declared with `@packed` or `@packed(n)`, the target also determines
whether bit-fields may cross a storage unit. For example, a three-bit field followed
by a 64-bit field under `#pragma pack(1)` occupies nine bytes on Linux x86-64.
Reading or writing the second field preserves the first three bits. Windows starts
a separate unit when the field type changes size. The C module reader and
`neojac port` check every offset, the size and the alignment against Clang.

A field of type `array[T, N]`, `T` a number, a pointer, a C function pointer
(`Callable[[P], R] | None`), a C record, a Jac struct of plain C data or an array of these,
has C array layout in the record. For example, C's `const char *names[3];` is `names: array[ptr[i8], 3]`, and
`void (*callbacks[32])(void);` is `callbacks: array[Callable[[], None] | None, 32]`. `r.name` is
the array in place, so `r.name[0] = v` writes the record's memory, and assigning the field copies
a whole array in.

```jac
import from c {
    obj Flags {
        has ready: u32: 1,
            level: i32: 3,
            code: u32: 30,
            after: u8;
    }

    obj Label {
        has name: array[i8, 16],
            flags: i16,
            extra: array[u32, 2];
    }
}

with entry {
    f = Flags(ready=u32(1), level=i32(-2), code=u32(5));
    f.level = i32(9);
    print(f.ready, f.level, f.code, f.after);
    buf = Label(name=array[i8, 16](), flags=i16(3), extra=array[u32, 2](u32(0), u32(7)));
    buf.name[0] = i8(65);
    print(buf.name[0], buf.extra[1]);
}
```

```output
1 1 5 0
65 7
```

`f.level = i32(9)` keeps 9's low three bits, 1.

An array of pointers holds a machine word for each, as C's does, and one made with no values
holds null pointers:

```jac
import from c {
    obj Names {
        has names: array[ptr[i8], 3],
            count: i32;
    }
}

with entry {
    n = Names(names=array[ptr[i8], 3](), count=i32(1));
    n.names[0] = ptr[i8]("tea");
    print(n.names[0] == ptr[i8](), n.names[2] == ptr[i8](), n.count);
}
```

```output
False True 1
```

An array of C records stores each record with C's size and alignment.
Reading an item into a local copies the record. Assigning a field such as
`ps.items[2].weight` writes directly to the array. To keep a name for the same slot,
borrow the item with `&` for reading or `&mut` for writing.
A record declared opaque has no size, and an
array of one is refused. When a Jac struct replaces an element type, the array keeps the
same layout and the outer record keeps the same calling convention. For instance, C can
still pass and return a record holding two elements that each contain a `double`.

```jac
import from c {
    obj Pair {
        has key: i32,
            weight: f64;
    }

    obj Pairs {
        has count: i16,
            items: array[Pair, 3];
    }
}

with entry {
    ps = Pairs(count=i16(2), items=array[Pair, 3]());
    ps.items[2].weight = 4.0;
    copy = ps.items[1];
    copy.key = i32(2);
    held: &mut Pair = &mut ps.items[1];
    held.key = i32(7);
    print(ps.items[2].weight, ps.items[1].key, ps.items[0].key, copy.key);
}
```

```output
4.0 7 0 2
```

A C `union` is a Jac `union` ([Structs](../language/structs.md#unions)), declared in an import
block as a record is, and held by value as one is. A union or a record a system header declares
is declared the same way, with the fields of the header's layout:

```jac
import from c {
    union sigval {
        has sival_int: i32,
            sival_ptr: ptr;
    }

    obj lldiv_t {
        has quot: int,
            rem: int;
    }

    def lldiv(a: int, b: int) -> lldiv_t;
}

with entry {
    v = sigval(sival_int=i32(9));
    q = lldiv(47, 5);
    print(v.sival_int, q.quot, q.rem);
}
```

```output
9 9 2
```

### One record across the program

A C record's identity is C's own (C11 6.2.7). Declarations of one tag whose members agree, the
same fields with the same names, widths and types in the same order and the same decorators, are
one type across the program: two modules' `import from c` blocks that declare `stamp` alike name
the same type, and a `stamp` one module's function returns is the `stamp` the other's takes. A
record a [C module](c-modules.md)'s headers declare is the same type as a block's that agrees with
it.

Declarations of one tag that disagree are each their own module's type, as two C files may each
include a header that gives the tag other members (a kernel's header and the C library's, say).
Each module uses its own with its own layout, and the program compiles while no module sees both.
A module that sees both, by importing the two or by importing one and declaring the other, is
E1171, at the import that brings the second: one C record is one type wherever it is seen.

```text
main.jac:3:1: error[E1171]: the C record 'stamp' is declared with other fields in clock than in main, and both are seen here: one C record is one type wherever it is seen
```

A declaration with no fields, opaque, agrees with every complete one of its tag behind a pointer,
as an incomplete type does in C: a `ptr[stamp]` of a module that declares `obj stamp;` takes and
gives either module's.

### A record named in Jac other than by its tag

C keeps a record's tag apart from its other names, so a header may declare `struct stat` and the
function `stat` both. In Jac they would be one name. `obj <tag> as <name>` declares the C record
`<tag>` under the Jac name `<name>`: `obj stat as struct_stat { ... }` beside
`def stat(path: str, buf: ptr[struct_stat]) -> i32;`. The record is C's `struct <tag>` in every
way a record is (its layout, one type across the program by its tag), and the program names it
`<name>` alone. Only a C record has a tag: `as` on any other archetype is E2325.

```jac
import from c {
    obj tm as struct_tm {
        has tm_sec: i32,
            tm_min: i32,
            tm_hour: i32,
            tm_mday: i32,
            tm_mon: i32,
            tm_year: i32,
            tm_wday: i32,
            tm_yday: i32,
            tm_isdst: i32,
            tm_gmtoff: int,
            tm_zone: ptr[i8];
    }

    def timegm(t: ptr[struct_tm]) -> int;
}

with entry {
    t = struct_tm();
    t.tm_year = i32(70);
    t.tm_mday = i32(2);
    print(timegm(addressof(t)));
}
```

```output
86400
```

## Passing addresses

A parameter declared `&T` or `&mut T` takes the address of a variable or field of the caller:
the call site writes `&x` or `&mut x`. `T` is C plain data, that is a number, a bool, a pointer
or a C record (E1152). The address is valid for the call only. Whatever a C function is given, it is lent for
the call: a function lent a list or a string may give it to C, and what C keeps after it returns
is the declaration's to state (a parameter declared `own` takes the value over, so a borrow given
to it is E1306) and C's to keep true. `modff` and `strtol` above each
write a result through one.

A pointer parameter takes a pointer, `None` for C's `NULL`, or a variable lent for the call,
whose address the function is given. How the variable is lent says what the function may do
through the pointer, so the declaration says which the function is:

| Parameter | The C parameter | Takes a variable lent with |
|---|---|---|
| `ptr[T]` | `T *`: the function may write through it | `&mut x`, of a `T` variable |
| `ptr[T] \| &T` | `const T *`: the function only reads | `&x` or `&mut x`, of a `T` variable |
| `ptr` | `void *` | `&mut x`, of a variable of any C plain data |
| `bytes \| bytearray \| ptr` | `const void *` | `&x` or `&mut x`, of a variable of any C plain data |

- **`&x` given to a pointer the function writes through is E1328.** A shared borrow only reads
  ([Borrows](../language/ownership-borrows.md)), and the checker holds a C function to that as
  it holds a Jac one.
- **A typed pointer takes a variable of its item's type** (E1001): an `int` variable is not lent
  to a `ptr[i32]`, nor an `f32` to a `ptr[float]`.
- **A `void *` takes a variable of any C plain data** (E1152 for an `obj`), and C reads or writes
  as many bytes as it decides to. Nothing checks that the variable is as wide as C takes it to
  be: lend an `f32` variable where C reads a C `float`, not a `float` one.
- **A record is lent in place, a number by a copy:** the function is given the address of a
  copy of a number, and `&mut` copies what it left there back when the call returns.
- **`ptr[T]()` is the null pointer as a value**, for a field or a variable. An argument is
  written `None`.

Where C keeps the address after the call returns, the storage must not move: use `pin`, or
memory from C's allocator. See [pointers and native memory](pointers-and-native-memory.md).

## Callbacks

A `Callable[[P, ...], R]` parameter, C global or record field is a C function pointer. A named Jac
function of that signature is passed as it is, and C calls it:

```jac
import from c {
    def qsort(base: ptr[i32], n: int, size: int, cmp: Callable[[ptr[i32], ptr[i32]], i32]) -> None;
    def calloc(n: int, size: int) -> ptr[i32];
    def free(p: ptr[i32]) -> None;
}

def descending(a: ptr[i32], b: ptr[i32]) -> i32 {
    return b[0] - a[0];
}

with entry {
    nums = calloc(4, 4);
    nums[0] = 5;
    nums[1] = 30;
    nums[2] = 10;
    nums[3] = 20;
    qsort(nums, 4, 4, descending);
    print(nums[0], nums[1], nums[2], nums[3]);
    free(nums);
}
```

```output
30 20 10 5
```

A named function can be a callback as it is, or a static method whose parameters are all
positional with no default, which is the function itself ([Methods](../language/methods.md)), or
a lambda that uses no variable of the function around it
(`qsort(nums, 4, 4, lambda (a: ptr[i32], b: ptr[i32]) -> i32 { return a[0] - b[0]; })`); a
lambda that captures one, or a bound method, cannot, since C calls the pointer with no closure
(E1195), and
a `Callable` record field is assigned a named function, `None` or a conversion of a function value
(below), or a conditional expression each of whose values is one of these
(`None if f is None else Callable[[int], int](f)`). `None` passes `NULL`, which removes a callback
where C says so. A `str`
parameter of a callback receives C's `const char *` as a `str`. A callback's signature cannot
take `bytes` or a `bytearray` (C passes no length) (E5090). A function pointer's signature may
take and give a C record by value, passed as C's calling convention passes it: a C function
called through one ([dl](dl.md#calling-an-address)) gets and gives the record as a direct call
does, and so does a Jac function C calls through one. It may take
another callback: a `Callable` parameter inside a function pointer's signature is passed as its C
address, and a Jac function C calls through such a pointer takes it as a function value made from
that address ([below](#a-callback-that-takes-a-callback)). An exception a callback raises is
raised where Jac called into C ([below](#a-callback-that-raises)).

A record field of a `Callable` type holds a function pointer, called as a method is:

```jac
import from c {
    obj Measure {
        has scale: i32,
            measure: Callable[[str], int];
    }
}

def tenfold(s: str) -> int {
    return len(s) * 10;
}

with entry {
    m = Measure(scale=2, measure=tenfold);
    print(m.measure("abc") * m.scale);
}
```

```output
60
```

### A callback from another thread

A C function pointer can enter Jac on a thread a native library starts. Use
[`wait flow`](../language/async.md#tasks-flow-and-wait) for a C call that starts a worker or
waits for it. For example, `wait flow pthread_join(worker, result);` lets the worker run Jac
while the caller waits in C. Holding the Jac lock during such a wait can deadlock the program.

The callback takes the Jac lock, sets up the thread's runtime state and releases both when
the outermost callback returns. Keep any user data alive until the worker finishes. A callback
on a new thread has no calling Jac frame to catch an exception that escapes it. The program
reports the exception and stops. A program that runs Jac on just its starting thread also stops
with a diagnostic if another thread calls back without the thread runtime.

### A callback that raises

An exception a callback raises does not unwind through C's frames. The callback returns zero to
C (a null pointer, a record of zeroes, nothing where it gives nothing), C runs on, and the
exception is raised in the Jac code whose call into C ran the callback, once that call returns.

- **The call that runs the callback raises it**, whether or not that call gave C the callback:
  any call of a C function the program declares. With
  `def on_event(f: Callable[[int], None]) -> None;`, which keeps `f`, and `def poll() -> i32;`,
  which calls what `on_event` was given, an exception of the callback is raised at `poll()`, and
  a `try` around `poll()` catches it.
- **The Jac functions C calls meanwhile run as any other does.** While the exception waits for
  C to return, a callback C calls next (one that frees what the first one used, say) does all
  of its work and returns its value, and so does a Jac function C calls by its name
  ([Calling Jac from C](c-modules.md#calling-jac-from-c)).
- **One of those that raises as well** cannot be raised at the same call. It returns zero to C
  too, and its traceback is printed on standard error; the first exception stays the one
  raised.

### A callback that takes a callback

A function pointer's signature may hold another: `Callable[[Callable[[int], int], int], int]` is
C's `long (*)(long (*)(long), long)`. A Jac function of that signature given to C takes the inner
callback as a value made from the address C passed, and calls it as C does; a function value passed
the other way goes as its C address.

```jac
import from c {
    obj Table {
        has apply: Callable[[Callable[[int], int], int], int];
    }
}

def negated(n: int) -> int {
    return -n;
}

def twice(f: Callable[[int], int], x: int) -> int {
    return f(f(x)) + 1;
}

with entry {
    t = Table(apply=twice);
    print(t.apply(negated, 5));
}
```

```output
6
```

### A function pointer C gives

A C function's result, or a record's field, may be a function pointer: a `Callable` result is a
function value made from the address C gave, which the program calls, passes back to C and
compares by `ptr(f)`. `signal` gives the handler it replaces:

```jac
import from c {
    def signal(sig: i32, handler: Callable[[i32], None]) -> Callable[[i32], None];
}

def on_term(sig: i32) -> None {
    print("handled", sig);
}

def on_term_again(sig: i32) -> None {
    print("again", sig);
}

with entry {
    signal(i32(15), on_term);
    before = signal(i32(15), on_term_again);
    print(ptr(before) == ptr(on_term));
    before(i32(15));
}
```

```output
True
handled 15
```

### A function pointer that may be null

C's function pointer may be `NULL`, and `Callable[[P], R] | None` says so: a parameter, a result,
a record's field or a variable of that type holds `None` where C's holds `NULL`. Each place C gives
one is tested as it crosses: a result C returns as `NULL`, a field that holds it, a parameter C
passes it to a Jac function as, and `Callable[[P], R](p)` of a null address given to a place of
the `| None` type, are `None`. `ptr(f)` of an `f` that is `None` is the null address, and a call of one that holds `None` raises
`TypeError` (`'NoneType' object is not callable`), as Python's call of `None` does, where a call of
`NULL` stops C's program. Nothing makes a program test it first, though `if f is not None` narrows
it, as for any `T | None`. A
`Callable[[P], R]` place (no `| None`) holds a function value made from the address whatever it
is; calling one made from the null address is undefined, as in C. This is how `neojac port` writes
every C function pointer ([Porting C](port-c.md)): `f != NULL` is `f is not None`.

```jac
import from c {
    obj Duo {
        has a: i32,
            b: i32;
    }

    obj Steps {
        has run: Callable[[Duo], Duo] | None,
            total: Callable[[Duo], i32] | None;
    }

    def signal(sig: i32, handler: Callable[[i32], None] | None) -> Callable[[i32], None] | None;
}

def swapped(p: Duo) -> Duo {
    return Duo(a=p.b, b=p.a);
}

def total(p: Duo) -> i32 {
    return p.a + p.b;
}

with entry {
    op = Steps(run=swapped);
    print(op.total is None);
    try {
        op.total(Duo(a=i32(1), b=i32(1)));
    } except TypeError as e {
        print("TypeError:", e);
    }
    if op.run is not None {
        s = op.run(Duo(a=i32(1), b=i32(2)));
        print(s.a, s.b);
    }
    t: Callable[[Duo], i32] | None = Callable[[Duo], i32](ptr(total));
    if t is not None {
        print(t(Duo(a=i32(3), b=i32(4))));
    }
    gone: Callable[[Duo], i32] | None = Callable[[Duo], i32](ptr());
    print(gone is None, ptr(gone).is_null());
    print(signal(i32(15), None) is None);
}
```

```output
True
TypeError: 'NoneType' object is not callable
2 1
7
True True
True
```

### A pointer to a function pointer

C's `void (**out)(int)`, a place in C memory that holds a function pointer, is
`ptr[Callable[[i32], None] | None]`. Its item, `p[0]`, is read and written as a record's
function-pointer field is: a read gives the function C holds there, or `None` where it holds
`NULL`; a write takes a named function, `None` (C's `NULL`) or `Callable[[P], R](a)` of an
address. The item's type must admit `None`, since C memory may hold `NULL`, and its signature must
be one C has: `ptr[Callable[[i32], i32]]` or `ptr[Callable[[list[int]], int] | None]` indexed is
E1152.

A global declared in an `import from c` block holds the same pointer as its C counterpart.
For `glob:priv hook: Callable[[i32], i32] | None = None;`, assigning `hook = tripled;`
writes the C address of the named function. A read of `addressof(hook)[0]` then gives the
function. Writing `None` through that pointer makes `hook is None` true.

```jac
import from c {
    def malloc(n: u64) -> ptr;
    def free(p: ptr) -> None;
}

import from jaclang.comptime { sizeof }

def tripled(n: i32) -> i32 {
    return n * i32(3);
}

with entry {
    slot = ptr[Callable[[i32], i32] | None](malloc(u64(sizeof(ptr))));
    slot[0] = tripled;
    f = slot[0];
    if f is not None {
        print(f(i32(4)));
    }
    slot[0] = None;
    print(slot[0] is None);
    free(slot);
}
```

```output
12
True
```

`swapped` and `total` take and give the C record `Duo` by value, as C passes it through a
function pointer; `signal` gives `None` for the default handler it replaces, C's `SIG_DFL`.

### Converting a function value

A function converts to another function pointer type, or to a pointer, by calling the type, as a
data pointer converts by `ptr[T](p)`: `Callable[[int], int](f)` of a function `f` is its C
address as a function pointer of that type, and `ptr(f)` (or `ptr[T](f)`) the same address as a
pointer. `Callable[[P], R](p)` of a `ptr` calls the address by the new type, as C's cast does: a
signature that disagrees with the function's is undefined, as in C. Two function pointers are
the same function where their addresses are: `ptr(f) == ptr(g)`.

```jac
import from c {
    obj Op {
        has run: Callable[[int], int];
    }
}

def negated(n: int) -> int {
    return -n;
}

with entry {
    slot = ptr(negated);
    back = Callable[[int], int](slot);
    m = Op(run=Callable[[int], int](negated));
    print(back(4), m.run(5), slot.is_null());
}
```

```output
-4 -5 False
```

`f` may be a named function or a value of a `Callable` type: a variable, a parameter or a record's
field. A value made from a C address (what C passed, what a C record's field holds,
`Callable[[P], R](p)`) gives that address; a named function's value gives the address `ptr(f)` of
its name gives. That is how a function value reaches C, which takes no value as it is (E1195):
its conversion is passed.

The conversion has no answer for `None`, so a value whose type admits `None`
(`Callable[[int], int] | None`) is refused where it is converted (E1121): it is tested first,
`None if f is None else Callable[[int], int](f)`, which gives C its null pointer where `f` is
`None`. `None` that reaches the conversion through `any`, which the compiler cannot see, raises
`TypeError` as it runs.

```jac
import from c {
    obj Op {
        has run: Callable[[int], int];
    }

    def qsort(base: ptr[i32], n: int, size: int, cmp: Callable[[ptr[i32], ptr[i32]], i32]) -> None;
    def calloc(n: int, size: int) -> ptr[i32];
    def free(p: ptr[i32]) -> None;
}

def negated(n: int) -> int {
    return -n;
}

def descending(a: ptr[i32], b: ptr[i32]) -> i32 {
    return b[0] - a[0];
}

def sort_by(xs: ptr[i32], n: int, cmp: Callable[[ptr[i32], ptr[i32]], i32]) {
    qsort(xs, n, 4, Callable[[ptr[i32], ptr[i32]], i32](cmp));
}

with entry {
    m = Op(run=negated);
    copied = Op(run=Callable[[int], int](m.run));
    nums = calloc(3, 4);
    nums[0] = 5;
    nums[1] = 30;
    nums[2] = 10;
    sort_by(nums, 3, descending);
    print(copied.run(2), nums[0], nums[1], nums[2], ptr(copied.run) == ptr(negated));
    free(nums);
}
```

```output
-2 30 10 5 True
```

A function value with no C address is refused where the compiler sees it, and raises where it
does not: `ptr()` of a lambda written in place that captures a variable of the function around
it is E1195, and a value that reaches the conversion as it runs raises `TypeError` saying why: a
lambda that captures (`a lambda that captures has no C address`), a closure that captures
variables, a bound method (`ptr(w.m)`), a callable converted from another type, or a function
whose parameters or result C cannot take (a generator, a coroutine, a generic function, a `list`
parameter). A lambda that captures nothing has a C address wherever it was written, as a named
function has: `g = lambda (x: int) -> int { return x + 1; };` then `ptr(g)` is a function C
calls.

```jac
def address(f: Callable[[int], int]) -> ptr {
    return ptr(f);
}

with entry {
    k = 2;
    def scaled(n: int) -> int {
        return n * k;
    }
    try {
        p = address(scaled);
        print("C may call it:", not p.is_null());
    } except TypeError as e {
        print(e);
    }
}
```

```output
a closure that captures variables, or a callable converted from another type, has no C address
```

## Globals

`glob name: T;` in an import block names a variable the library defines (C's `extern T name;`).
The program reads and assigns it in place: after `glob opterr: i32;` in `import from c`,
`opterr` reads getopt's flag.

`glob name: T = value;` in an import block **defines** C data in the program itself, under that
symbol name. A scalar is read and assigned as a variable is. A C array is an `array[T, N]`, made
with `array[T, N](...)`, its items indexed and assigned in place as a variable's are, as an
array the library defines is (`glob doc: array[i8];` for C's `extern const char doc[];`);
`addressof(name)` is a `ptr[T]` to its first item. A `list` there is no C data (E1648):

```jac
import from c {
    glob limit: i32 = 9;
    glob weights: array[f32, 5] = array[f32, 5](f32(1.0), f32(3.0), f32(3.0), f32(5.0), f32(9.0));
}

with entry {
    limit += 1;
    weights[2] = f32(3.5);
    w = addressof(weights);
    print(limit, addressof(limit)[0], weights[2], w[4]);
}
```

```output
10 10 3.5 9.0
```

A global's type may be a struct of C plain data, as a record's field may ([Records](#records)):
C reads and writes the struct in place, under the global's name, as the record its header
declares, and so does the program:

```jac
struct Span {
    has lo: i32 = 0,
        hi: i32 = 0;
}

import from c {
    obj Log {
        has span: Span,
            n: i32;
    }

    glob window: Span = Span(lo=3, hi=9);
    glob journal: Log = Log(span=Span(lo=1, hi=2), n=5);
}

with entry {
    window.hi += 1;
    journal.span.lo = window.lo * 2;
    seen = journal.span;
    seen.hi = 7;
    print(window.lo, window.hi, journal.span.lo, journal.span.hi, journal.n, seen.hi);
    print(addressof(window)[0].hi, addressof(journal)[0].span.lo);
}
```

```output
3 10 6 2 5 7
10 6
```

`addressof(x)` gives the address of a C global or of a C record value, as a `ptr[T]`, and of any
other place of C plain data: a `glob`, a local, a parameter, a mutable struct borrow returned
by a call, a field or an item of one
([`addressof`](pointers-and-native-memory.md#addressof)). It takes nothing else (E1154).

- **`glob:priv name: T = value;`** in an import block is C data that is the module's alone, as C's
  `static` at file scope: its symbol is internal and named for the module, so it never meets a
  library's symbol of that name, nor another module's. Without `:priv` the data keeps its C name,
  for the module's C files to use.
- **A `glob` of an opaque record** (`glob first_counter: counter;`, C's `extern counter
  first_counter;`) is bound, and used through its address: `counter_next(addressof(
  first_counter))`. Reading it as a value is E1151, since its size is C's alone.
- **`@link_name("library_limit") glob limit: i32;`** binds the Jac name `limit` to the
  native symbol `library_limit`. Import `link_name` from `jaclang.comptime`. The same
  decorator on a definition exports its storage under that symbol. Only a public
  global in a native import block can have a link name. It must be a nonempty string
  on one line without a NUL byte. When porting a C++ namespace variable, port uses
  the symbol Clang supplies for the target.
- **`@visibility("hidden") glob limit: i32 = 5;`** keeps the native C symbol
  within the linked image. Import `visibility` from `jaclang.comptime`. The modes
  are `"default"`, `"hidden"` and, for Linux, `"protected"`. A protected symbol
  is visible to other images. References within its defining image always use
  that image's definition.
- **`@weak glob limit: i32 = 5;`** uses weak linkage for a C global the Jac module
  defines. Import `weak` from `jaclang.comptime`. The initializer must be constant.
  If another object defines `limit` with strong linkage, the linker picks that
  definition and both C and Jac use its storage. A private global has no public
  symbol for the linker to replace.
- **`@thread_local glob name: T;`** (`thread_local` from `jaclang.comptime`) binds a thread-local
  the library defines, C's `extern _Thread_local T name;`: each thread reads and writes its own.
  With a constant value it defines one in the program under the C name, made for each thread
  from that value ([Decorators](../language/decorators.md#thread_local)).

## Naming the library, and how a program links

What follows `import from` names the library: `z` by the platform's convention, `"libz.so.1"` as
a file, `vendor.chipmunk` as a library the project provides. How each is found on each platform, and
how a program links the libraries it binds, is in
[Naming and linking a C library](c-libraries-linking.md) (`neojac docs project library`).

## What is rejected

Errors in the declarations:

```jac
# expect: E5090 x2, E1152, E1158, E1648, E1150
import from c {
    obj Link {
        has next: Link,
            value: i32;
    }

    glob table: list[i32] = list(range(4));
    def twice(x: int) -> int {
        return x * 2;
    }
    def total(xs: list[int]) -> int;
    def strlen(s: &str) -> u64;
    def printf(fmt: str, **kwargs: any) -> i32;
}

with entry {
    print("declared");
}
```

Errors in the uses:

```jac
# expect: E1053, E1195, E1157, E1154, E1151
import from c {
    obj FILE;

    def abs(x: i32) -> i32;
    def printf(fmt: str, *args: VaList) -> i32;
    def qsort(base: ptr[i32], n: int, size: int, cmp: Callable[[ptr[i32], ptr[i32]], i32]) -> None;
}

with entry {
    n = 5;
    print(abs(i64(n)));
    qsort(
        ptr[i32](), 0, 4, lambda (a: ptr[i32], b: ptr[i32]) -> i32 { return a[0] - b[0] + i32(n); }
    );
    printf("%d\n", [1, 2]);
    print(addressof([n]));
    f = FILE();
}
```

| Code | Condition |
|---|---|
| E5090 | A type C cannot take (a list, a dict, a Jac object, a vector that fills no register of the target), a function with a body, a base or method on a record |
| E2355 | A function of 256-bit or 512-bit vectors, in a program built for a processor that has no register of that size |
| E1150 | A C record contains itself by value |
| E1151 | An opaque C type is constructed or held by value, or a global of one read as a value |
| E0181 | A bit-field's width that is not an integer literal |
| E2262 | A bit-field outside a C record |
| E2263 | A bit-field wider than its integer type, or of a type that is no integer |
| E1152 | A borrow parameter, or `pin()`, of something that is not C plain data |
| E1053 | An argument of another type than the parameter's, an `i64` where an `i32` is declared among them |
| E1154 | `addressof()` of what is no place of C plain data: a value no variable, field or item holds |
| E1648 | A C array in an import block declared a `list`, where it is an `array[T, N]` |
| E1157 | A variadic argument that is no C scalar, pointer, `str`, `bytes` or `bytearray` |
| E1158 | A C function declared with `**kwargs` |
| E1195 | A lambda that captures a variable of the function around it, or a bound method, passed as a callback, assigned to a `Callable` field of a C record or given to `ptr()` |

`neojac docs E1150` prints any of these with its message. The codes of naming a library
(E5148, E5149, W5021) are in [Naming and linking a C library](c-libraries-linking.md).

## Differences from Python and from the reference design

- In Python, C is reached through `ctypes` or `cffi` objects built as the program runs. Here the
  declarations are compiled: a call is a direct C call with no marshaling layer, and a mistyped
  argument is a compile error.
- `int` is 64 bits. A C `int` is `i32`, not `int`.
