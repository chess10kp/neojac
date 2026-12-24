---
description: C and C++ source compiled into a Jac program as a module - the cmodule.toml manifest and its keys, what Jac binds from the headers, wiring C modules together, C calling Jac, inline modules, C++ classes used and derived by Jac, and what goes wrong.
keywords: C module, cmodule.toml, C vector, freestanding C, {lib}, {platform}, {dir}, whole archive, inline C module, C++ module, C interface, calling Jac from C, jac/ header, static inline, C++ class, super.init, CRTP, libcxx, std_vector, header-only library, C data, extern, std_string, std_vector_iterator, std_atomic, headers per target, std_to_string, std_pair, C++ default argument, C++ function pointer, callback from C++, object file, relocatable object, start file, platforms, C module for another platform
---
# C modules

A directory holding a `cmodule.toml` is a C module: C (or C++) source that a program compiles with
it and imports as it imports a Jac module. In a project (a directory with a `jac.toml`) the manifest
is a table of `jac.toml`, `[c."<directory>"]`, which neojac writes as that file: `neojac absorb
<directory>` takes an existing one in ([Packages](../toolchain/packages.md#rust-crates-c-modules-and-python-projects)). Clang, inside neojac, reads the module's headers, so the
program binds what they declare without writing declarations of its own, and compiles its sources
into the program. To call a library that is already built, declare its functions instead: see
[C libraries](c-libraries.md) (`neojac docs C library`).

A C module is one of two things, by who holds its manifest:

| | The project's own | A dependency |
|---|---|---|
| Its manifest | A table of `jac.toml`, `[c."<directory>"]` | A `cmodule.toml` in its directory that `jac.toml` does not hold: a vendored library, a loose module beside a program with no `jac.toml` |
| Its interface | What its own files declare: the headers its `headers` key lists, per target, or every header in its directory where it has no `headers` key; and each function and variable its C sources define, whether a header declares it or not | The headers its `headers` key lists |
| Under an `archwire.jac` | Its files are modules, and a wire names the file that defines what it brings ([below](#wiring-c-modules)) | One module, whole; a library of headers alone (no `sources`) in the project is wired by its headers, as the project's own is |

## The shortest example

A program with a C module `geom`, a directory beside `main.jac`. It needs no `jac.toml`: a loose
`main.jac` builds with the module beside it, as a project's does.

`geom/cmodule.toml`:

```toml
headers = ["geom.h"]
sources = ["geom.c"]
libs = ["m"]
```

`geom/geom.h`:

```c
#include <stdint.h>

#define GEOM_VERSION 2

typedef enum { SHAPE_SQUARE = 1, SHAPE_CIRCLE = 2 } shape_kind;

typedef struct {
    double x;
    double y;
} point;

typedef struct polygon polygon;

extern int64_t points_made;

point point_new(double x, double y);
double point_length(const point *p);
const char *shape_name(int32_t kind);
int64_t geom_sum(int32_t n, ...);
int64_t geom_fold(int64_t start, int32_t times, int64_t (*step)(int64_t, int64_t));
polygon *polygon_new(void);
void polygon_add(polygon *poly, point p);
double polygon_perimeter(const polygon *poly);
void polygon_free(polygon *poly);
```

`geom/geom.c` defines them. `main.jac`, beside `geom/`:

<!-- example: not checked: needs the C module geom beside the program -->
```jac
import from geom {
    GEOM_VERSION,
    SHAPE_CIRCLE,
    geom_fold,
    geom_sum,
    point,
    point_length,
    point_new,
    points_made,
    polygon,
    polygon_add,
    polygon_free,
    polygon_new,
    polygon_perimeter,
    shape_name,
}

def add(acc: int, i: int) -> int {
    return acc + i;
}

def square(side: float) -> ptr[polygon] {
    poly = polygon_new();
    polygon_add(poly, point(x=0.0, y=0.0));
    polygon_add(poly, point(x=side, y=0.0));
    polygon_add(poly, point_new(side, side));
    polygon_add(poly, point_new(0.0, side));
    return poly;
}

with entry {
    p = point_new(3.0, 4.0);
    print(GEOM_VERSION, p.x, point_length(&p), shape_name(i32(SHAPE_CIRCLE)));
    print(geom_sum(i32(3), 10, 20, 12), geom_fold(100, i32(4), add));
    sq = square(2.5);
    print(polygon_perimeter(sq), points_made);
    polygon_free(sq);
}
```

```sh
neojac build main.jac -o main && ./main
```

```text
2 3.0 5.0 circle
42 106
10.0 3
```

`import geom;` works too, and the names are then `geom.point_new` and so on. A C module is found as
any import's module is: by its dotted path from the importing file's directory or the project's
root (`import from vendor.zlib { ... }` for `vendor/zlib/cmodule.toml`). A header of a C module of
the project is a module too, named from the importing file's directory as a relative import
names one, dotted where every part of its path is a Jac name and quoted where one is not
(`import from ..tally.tally { tally_sum }`, `import from "../kit/kit-c/plain" { plain_thrice }`),
and binds what its C module gives; under an `archwire.jac` a wire names it instead.

## What Jac binds from the headers

Clang reads the headers for the program's target. What they declare in files under the module's
directory, and under the directory of each header they name outside it (a library's installed
API, such as Node-API's `node_api.h`), becomes Jac declarations, in the types a
[C library](c-libraries.md#types-in-a-declaration) declaration takes. Declarations of the system's
headers (`<stdio.h>`, `<stdint.h>`) are not part of the module.

| C | Jac |
|---|---|
| A function | A function; a variadic one takes extra arguments as `*args` does. One declared without a prototype (`long long count();`) takes no parameters where the module's definition of it takes none, as C reads an empty list in a definition |
| `int32_t`, `int` | `i32`; `int64_t`, `long long` are `int`, the other integer types their sized type |
| `double`, `float` | `float`, `f32` |
| `const char *` parameter | `str \| bytes \| bytearray \| ptr[i8] \| None`: the text, the bytes of a buffer, a pointer passed as it is, or `NULL` |
| `const unsigned char *` parameter | `str \| bytes \| bytearray \| ptr[u8] \| None`, as a `const char *` is, with a pointer to bytes passed as it is: `shape_octet_sum(b"\x01\x02\x03", 3)` |
| `const void *` parameter | `bytes \| bytearray \| ptr \| None`: the bytes of a buffer, a pointer passed as it is, `NULL`, or `&x` of a variable of any C plain data: `UpdateTexture(texture, pixels)` with `pixels` a `bytes`, `SetShaderValue(shader, at, &level, kind)` with `level` an `f32` |
| `const char *` result | `str \| None`, `None` for `NULL`; a C++ class's member gives `ptr[i8]` instead ([below](#what-jac-uses-of-c)), and so does the interface of a source a Jac module of `jac` replaces, for a parameter too ([below](#the-manifest)) |
| `char *` | `ptr[i8]`, whatever the target's `char` signedness |
| Any other pointer `T *` | `ptr[T]`. A parameter is `ptr[T] \| None`: a pointer, `None` for `NULL`, or `&mut x` of a `T` variable, its address for the call. The interface of a source a Jac module of `jac` replaces gives each pointer parameter as its pointer alone, `ptr[T]` or `ptr` ([below](#the-manifest)) |
| A `const T *` parameter | `ptr[T] \| &T \| None`: as a `T *` is, and `&x` as well, since the function only reads through it |
| A `void *` parameter | `ptr \| None`: a pointer, `None`, or `&mut x` of a variable of any C plain data |
| A pointer to a function | `Callable[[P, ...], R] \| None`, which a named Jac function is passed as, or `None` for `NULL`; a C function of a module is passed as its own address, to a parameter or a record's field: with `int64_t pick(int64_t (*f)(int64_t), int64_t x)` and `twice` of one module wired in, `pick(twice, 21)` is C's `pick(twice, 21)`. Where a Jac function takes it (`def applied(f: Callable[[int], int], x: int) -> int`), a C function that takes and gives numbers and pointers is a function value as a named Jac function is, which calls it as a direct call does: `applied(twice, 21)` |
| A pointer to a function pointer (`int (**out)(int)`), a parameter's, a result's or a field's, a callback's parameter among them | `ptr[Callable[[i32], i32] \| None]`, [a place in C memory that holds a function pointer](c-libraries.md#a-pointer-to-a-function-pointer), as `neojac port` writes it: `struct Finder { int (*find)(int, int (**)(int)); }` is `find: Callable[[i32, ptr[Callable[[i32], i32] \| None]], i32] \| None` |
| A pointer to a function of no prototype (`long long (*)()`, Windows' `FARPROC` that `GetProcAddress` gives) | `ptr`: an address and no more, since what the function takes is not stated; C converts it to a prototype before a call, and so does a Jac program, `Callable[[ptr], i32](p)`, where it calls through it |
| A `struct` | A record, constructed by keyword (`point(x=1.0, y=2.0)`, fields left out are zero), passed and returned by value |
| A `typedef` that gives a record another name (`typedef Texture Texture2D;`) | A type alias of the record: `Texture2D` is the type and its constructor, as `Texture` is |
| A `struct` declared but never defined, however a header declares it (`typedef struct polygon polygon;`, `struct polygon;`, `typedef struct Handle__ *Handle;`) | An opaque type, a record with no fields that the interface declares, held as `ptr[polygon]`, `ptr[Handle__]`; its name is importable, by a wire as any record's |
| A `struct` holding bit-fields, or arrays of numbers, pointers, function pointers or records | A record with [bit-fields and arrays](c-libraries.md#bit-fields-and-arrays), checked against Clang's layout: `void (*callbacks[32])(void);` is `callbacks: array[Callable[[], None] \| None, 32]` |
| A bit-field with no name, which only pads (`unsigned : 24;`, `unsigned : 0;`) | `_: u32: 24`, `_: u32: 0`: laid out as C lays it out, with no name a program reads |
| A trailing array of no length, C's flexible array member (`double sizes[];` ending `shapes_bag`) | The record's last field, an [array of no length](../accel/arrays.md#an-array-of-no-length), `sizes: array[float]`: it takes no bytes and aligns the record as its items do, so the record's size is C's, and `bag[0].sizes[i]` reads the items past the record's end, unchecked |
| A `union`, a `typedef union` | A [union](../language/structs.md#unions), used by address and as a field, and passed and returned by value as the target's C calling convention passes it (`double number_value(union number n)` is `number_value(number(f=1.5))`) |
| A record with no name that is a field's type, by value, through a pointer or as an array's item (`struct { union { ... } amount; }`, `struct { struct { ... } *items; }`) | A record named by its record and field (`shape_tagged_amount`), reached through the field; a pointer to it is `ptr[shape_tagged_amount]` |
| A record with no name that is a variable's type at file scope (`static const struct { ... } codes[] = {...};`) | A record named for the variable, `struct_codes` where the variable holds the name |
| An anonymous member, a record with no name and no field name (`struct value { int32_t kind; union { int64_t whole; double real; }; }`) | A field `anon0` (the next anonymous member `anon1`) of a record named by its record and that name (`value_anon0`): C's `v.whole` is `v.anon0.whole`. Where the record has a field of its own named `anon0`, the member stays unnamed, and `neojac port` refuses a use of it |
| A record whose tag is also a function's name (`struct extent` beside `int64_t extent(struct extent *e)`) | A record named `struct_` and its tag, `obj extent as struct_extent` in the interface: `struct_extent(w=i32(6), h=i32(7))`. It is the one type `struct extent` is across the program, and a wire names it `struct_extent` (see [A record named in Jac other than by its tag](c-libraries.md#a-record-named-in-jac-other-than-by-its-tag)). A header of a C++ module is read so too, its C functions (`extern "C"`, glibc's `statx` beside `struct statx`) counted as any function |
| An `extern` variable | A global the program reads and assigns in place; one of an opaque type is used through `addressof()` |
| A thread-local variable (`extern _Thread_local int64_t shapes_tls_count;`) | A thread-local global, `@thread_local glob shapes_tls_count: int`, each thread reading and writing its own |
| An `extern` array of a length (`extern const uint32_t table[256];`) | A global of the array, `glob table: array[u32, 256]`, read and written in place |
| An `extern` array of no length, which another file defines (`extern const int32_t shapes_primes[];`) | A global of an [array of no length](../accel/arrays.md#an-array-of-no-length), `glob shapes_primes: array[i32]`: `shapes_primes[2]` is indexed as C indexes it, unchecked, since the declaration gives no length, and `addressof(shapes_primes)` is its first item's address, a `ptr[i32]`; the name alone is no value (E1151) |
| An enum constant, an integer `#define` | An `int` constant; a sign and a suffix (`(-17)`, `0xff00u`) are kept; an unsigned value above `int`'s range (`0xFFFFFFFFFFFFFFFFULL`) is a `u64` constant |
| A `#define` that is any other constant: an expression of integers (`(FLAG_A \| 1 << 4)`), a floating-point number (`3.14159265f`, `(PI/180.0f)`), a record's value (`(Color){ 245, 245, 245, 255 }`) | A constant of its type: an `int`; an `f32` for a `float` and a `float` for a `double`; the record, with each field's value |
| A header's `static const` variable of a number, or of a record or a union whose value is integers and floats (`static const int SHAPES_STEP = 4;`, `static const double SHAPES_HALF = 0.5;`, `static const union number SHAPES_ONE = { 1 };`) | A global of its value, which has no symbol in C either, each file that includes the header holding its own: `SHAPES_STEP` and `SHAPES_HALF`, of their types, and `SHAPES_ONE`, `number(i=1)`. A `_Bool` is a `bool` (`static const _Bool SHAPES_READY = 1;` is `True`), a `uint64_t` above `int`'s range a `u64`, and a record's bit-fields are given their values, one with no name none (`static const struct shapes_bitset SHAPES_BITS = {1, 9, -5};` is `shapes_bitset(on=1, level=9, n=-5)`). A float that is no finite number has no literal and is left out |
| A header's `static` array of numbers, or of strings for `char *` items (`static const char *SHAPES_NAMES[] = {"square", "circle"};`, `static const int16_t SHAPES_STEPS[4] = {3, -1};`) | A global of the array it is, made from its items, each interface holding its own as each file that includes the header does: `glob SHAPES_NAMES: array[ptr[i8], 2] = array[ptr[i8], 2](ptr[i8]("square"), ptr[i8]("circle"))`; the items the initializer leaves out are zero, as C's are |
| A header's `static` array of records whose items' fields are numbers and pointers, each pointer NULL, the address of an item of a file-scope array, a string literal, a function pointer the address of a function the interface binds, the header's own static function among them, or, in a `void *` field, such a function's address, an integer converted to a pointer, or the address of a compound literal at file scope (`static const struct shapes_run SHAPES_RUNS[3] = {{SHAPES_STEPS + 1, 2, 3, -0.5}, {0, 0, 0, 0}};`, CPython's codec tables; `{{"tripled", shapes_tripled, 1, "three times"}, {"caf\xe9", 0, 2, ""}}`, as CPython's `PyMethodDef` tables are; `{{1, (void *)&(struct shapes_abi){1, 0, 2, 0x30f0000}}, {2, (void *)shapes_slot_exec}, {3, (void *)2}, {0, NULL}}`, as CPython's module slots are) | A global of the array of the record, made from its items before any code runs, each interface holding its own: `glob SHAPES_RUNS: array[shapes_run, 3] = array[shapes_run, 3](shapes_run(first=addressof(SHAPES_STEPS[1]), lo=2, hi=3, scale=-0.5), ...)`; a string is `ptr[i8]("tripled")` (`ptr[i8](b"caf\xe9")` where its bytes are no UTF-8 text) and a function its name, `run=shapes_tripled`, whose shim the program then links; in a `void *` field a function is `ptr(shapes_slot_exec)`, an integer `ptr(2)`, and a compound literal a global of its own, named for the array and its place among the array's literals, `glob SHAPES_SLOTS_literal_0: shapes_abi = shapes_abi(major=1, ...)`, whose address the field holds, `ptr(addressof(SHAPES_SLOTS_literal_0))`: a global of a record is held by reference, so an array holding one's address is made as its module starts, not before any code runs; an item the initializer leaves out is zero. A function of another type than its field's (a C cast to another function type) leaves the array unbound, as does any other value |
| A header's `static` array of `char` a string literal fills (`static const char doc[] = "scaled";`, CPython's `PyDoc_STRVAR`) | A global of the array, the literal's bytes, its terminating zero and the rest of its length zero: `glob doc: array[i8, 7] = array[i8, 7](i8(115), ...)` |
| A `static inline` function of a header | A function of its C name, called through a C shim the module compiles |
| A function a header declares and the compiler itself is the definition of (`void _mm_pause(void);`) | The same |
| A vector type as a function's parameter or result: `__m128`, `float32x4_t`, a `vector_size` type | The `simd[T, N]` of its lanes ([Vectors](c-libraries.md#vectors)); a pointer to one is a `ptr[simd[T, N]]` |

**A header's `static inline` function** defines no symbol, so neojac writes a shim for it: a C
function that calls it, compiled with the module's flags (as bitcode in an inline module, so the
call costs nothing once LLVM inlines it). The interface declares it under its own name, and the
program calls it as any C function: `shapes_point_sum(&pt)`. Only the shims of the functions a
Jac module imports are compiled, those of an included header (`Py_INCREF` of `<Python.h>`)
among them. A function a header only declares, where the compiler knows it as a builtin of the
target and compiles a call of it as an instruction (`_mm_pause`, `_mm_clflush`), defines no
symbol either, and is bound through a shim the same way.

**A macro is a constant when Clang says it is.** A macro whose expansion could be one
expression is given to Clang's evaluator as the value of a variable of the macro's own type. One
that is an integer, a floating-point number or a record of those (a record's fields may be
records) is bound, and so `ClearBackground(RAYWHITE)` and `angle * DEG2RAD` are written in Jac as
in C. A macro that is no constant is no name of the module (E1145): one that calls a function,
names a type, is a string, or is a record with a bit-field, a pointer or an array in it.

A declaration the interface cannot express is left out, and a module that imports it is told why
(E5133):

- a `static inline` function taking C's `...`, which a shim cannot pass on;
- a function of a vector that fills no register of the target, of one lane (`__m64`), or of
  lanes that are `_Float16` or `__bf16`; a record that holds a vector, by value; and a global
  that is a vector;
- a record whose bound fields do not make C's size: an array of anything but numbers, pointers
  and records, a layout that differs from Clang's;
- a header's `static` variable that is no constant of the kinds above: one that is not `const`
  and no array, or an array of items other than numbers, strings and records of numbers and
  the pointers above.

A name the headers do not declare at all is E1145.

## The manifest

```toml
headers = ["counter.h"]            # a dependency's interface, read with Clang
sources = ["counter.c"]            # compiled into every program using it
jac = ["clamp.jac"]                # Jac modules its sources were ported to (below)
language = "c++"                   # its headers are C++ though they end in .h (below)
include = ["include"]              # header directories
defines = ["NDEBUG", "LEVEL=2"]    # -D, as NAME or NAME=VALUE
cflags = ["-fwrapv"]               # other Clang flags, for every source
cxxflags = ["-std=c++20"]          # Clang flags for its C++ sources alone
libs = ["m"]                       # C libraries its code calls
ldflags = ["-Wl,--gc-sections"]    # options for the linker of what it is linked into (below)
archives = ["lib/libfoo.a"]        # static libraries linked with its code
whole_archives = ["lib/libapi.a"]  # static libraries linked whole
also_in = ["vendor.engine"]        # C modules whose archives hold this code already (below)
crates = ["../engine/crate"]       # Rust crates outside the project its code links (below)
inline = true                      # compiled to bitcode, inlined with the Jac (below)
export = true                      # the program exports its symbols (below)
shared = "counter"                 # built into a shared library beside the program (below)
vendored = true                    # another project's code, kept in this one (below)
interpreter = true                 # an interpreter's C API: an extension module links none of it (below)
host = "neojac-python"             # its code is in a library neojac carries (below)
object = true                      # its artifact is one object file (below)
platforms = ["wasm32-wasi"]        # built for these platforms alone (below)

[files."counter.c"]                # flags for one source, besides the module's:
defines = ["COUNTER_FAST"]         # include, defines and cflags

[target.linux]                     # added for one target
sources = ["counter_posix.c"]

[target.darwin]
frameworks = ["CoreFoundation"]    # macOS frameworks its code calls
```

- `name` (in a project's table) gives the module a key of its own, by which a wire names it
  (`[c."probe/arch"] name = "_probe"`, `_probe ++> main { ... }`); the table stays keyed by its
  directory. It is identifiers joined by `.`, and a key no Jac or Python module of the program
  has (E2270). `neojac absorb --record` writes it, as the last part of the extension module the
  module is built into. Without it the module's key is its directory. A module at the
  project's root, whose directory names no module, takes a `name` (E5132 otherwise), which
  `neojac absorb` writes as the directory's own name. A program that reaches the
  module both by its `name` and through the wires of the files it holds (a ported file's
  `_probe ++> probe.arch.osx { ... }` beside a C file's own `-->` wires) reaches one module,
  built and linked once. A wire from the module, where its directory is also a Python package,
  names it by its `name`: the directory's dotted name is the package's (E2270).
- `headers`, where the table has the key, is the module's whole list of headers. An entry is a
  path from the module's directory, or `<name>`, a header found on the module's include path,
  the system's included (`headers = ["<Python.h>"]`). A module whose sources are all gone (every
  one ported to Jac) stays a module over such headers: its interface binds what the wires name,
  their `static inline` functions included, through a shim neojac compiles. A header beside a
  Jac module of its stem is that module's face to C ([below](#calling-jac-from-c)), never one of
  a C module's headers.
- Every key is optional. A dependency with no `headers` (one that is only `archives`, say: a
  library built elsewhere) has no interface: a program binds its functions by declaring them
  (below). A module of the project's own takes its interface from its files: the `headers` it
  lists, which may differ by target (`[target.linux] headers = [...]`), as
  `neojac absorb --record` writes them from what each platform's build read; where it has no
  `headers` key, every header of its directory. A module an extension module's record names is
  read for the platforms that record lists alone (`[extensions."<path>"] recorded`), as its build
  and `neojac port` read it; one no record names is read for every platform. A directory that holds every platform's headers
  (`arch/linux/init.h` beside `arch/osx/init.h`) names each target's, so that no target reads
  another's. A header of the project outside the module's directory that its build reads
  (`../include/clamp.h`) is the module's when `headers` names it: its `static inline` functions
  are bound with the module's, and a header of the project that defines such functions belongs
  to one C module, the one whose build reads it, as `absorb --record` writes it.
- Paths in `headers`, `sources`, `include`, `archives`, `whole_archives`, a files table's name
  and its `include` are relative to the module's directory, and may climb out of it
  (`archives = ["../../api/libplain.a"]`). A files table's `include` must name a directory
  (E5132).
- A target table is named by an operating system (`darwin`, `linux`, `windows`, `wasi`), an
  architecture (`x86_64`, `aarch64`, `wasm32`) or both (`"darwin.aarch64"`). What it holds is added to the module's lists
  when the program is built for that target; it may hold files tables too.
- `frameworks` names the macOS frameworks the module's code calls, so it belongs in
  `[target.darwin]`. At the top level it
  is refused (E5132, `macOS's go in [target.darwin]`) in a build for another operating system.
- `{lib}` in a path is the toolchain's `lib/`, which neojac carries inside itself and writes out
  into its store as a build needs it, and `{platform}` the program's platform (`linux-x86_64`,
  `macos-aarch64`, `windows-x86_64`, ...). So a module builds on the C libraries the toolchain
  has for each platform, another platform's fetched with that platform's neojac the first time
  ([build](../toolchain/build.md#--target-building-for-another-platform)):

  ```toml
  include = ["{lib}/clibs/{platform}/include"]
  archives = ["{lib}/clibs/{platform}/lib/libz.a"]
  ```

  A path naming any other place (`{root}`) is E5132.
- A define's value may name `{lib}`, `{platform}` and `{dir}`, the module's own directory, each as
  a C string's contents: `defines = ['DATA_DIR="{dir}/data"']`. A Jac module of the module's `jac`
  reads a define of its table at compile time, `define("DATA_DIR")` of `jaclang.comptime`, filled
  as its C's is ([Compile-time values](../language/compile-time-values.md#define)); `neojac port`
  writes a use of one that names a place as that, never as the building machine's path.
- An assembly source (`.S`, `.s`) is compiled too.
- `prebuilt_shared = "lib/foo"` (Windows) links `lib/foo.lib` and copies `lib/foo.dll` beside the
  program.
- An archive may have a shared library that holds the same code: a file `<archive>.shared` beside
  it names the library, by a path from the archive's directory (`libfoo.a.shared` holding
  `libfoo.so`). On Linux a plain build then links the library, not the archive, and the program
  finds it where it was at the build; a `--release` build links the archive in
  ([build](../toolchain/build.md#--release)). The LLVM a build of neojac itself links says this
  of its archives.
- `crates` names Rust crates the module's code links, by their directories, each holding a
  `Cargo.toml`: each is built in the program's one Rust link, against its one standard library,
  and wired whole into the C module, as `crate ++> cmod` does. It is for a crate the project's
  `archwire.jac` cannot name, outside the project; the project's own crate there is E5132, since
  its wire is the one way.
- `vendored = true` says the module is another project's code kept in this repository (a
  library's amalgamation, a dependency's sources): it is built as it is, and
  [`neojac port`](../toolchain/port.md#in-a-project) reads none of it (a path into it is E4011).
  No tool can tell that from the files, so `absorb` never writes it: the project says it. An
  extension module or an addon that uses it links it by its row's `links`
  ([Extension modules](../toolchain/packages.md#extension-modules)), and never takes its
  functions from the process that loads it (E5270); the extension exports its entry points alone,
  so its calls of them reach its own copy on every system.
- `jac` lists the Jac modules the module's own sources were ported to, by paths from its
  directory: [`neojac port`](../toolchain/port.md#in-a-project) takes a source off `sources` and
  lists its Jac here. They are the module's code as its C was, never a space's: a program, an
  extension module or a Node addon built from the module links them with the sources that stay,
  and no npm tree's space takes them, whatever the tree's `files` names. A program built from
  the module itself (`neojac build <dir>`, `neojac run <dir>`) starts the Jac runtime before
  a native `main`. Bare `with entry` blocks in the listed Jac modules run at startup. Clang
  identifies the definition of `main` for the selected target.
  When port translates `main`, it writes a function and calls it from `with entry:__main__`.
  This identifies the program's entry even when other modules have startup blocks.
  A native `main` and a named Jac main together, or named main blocks in multiple modules,
  produce E5132. If neither is present, one module with a bare entry can start the program.
  Ambiguous bare entries and a table with neither sources nor an entry also produce E5132.
  C modules are not built for wasm32 (E5090).
  Port preserves the language of the module’s public headers. If a source uses a different
  language, port writes `language = "c++"` or `language = "c"` under the translated file’s
  table. For example, `[files."embed.jac"]` can read `<memory>` as C++ while Jac callers keep
  using the module’s C interface. A native source’s suffix already determines its language.
  With neither a `language` nor a `headers` list, a module made entirely of C++ sources and
  their translated Jac files reads its implicit headers as C++.
- **A Jac module of `jac` binds what its source's translation unit declared**: its files table
  holds `headers`, the headers its source included, in their order (a path from the module's
  directory, or `<name>` for one found on the include path), with each macro the source set
  between two of them where it stood (`{ define = "OFF(x)=offsetof(PyFunctionObject, x)" }`,
  `{ undef = "X" }`: `headers = ["Python.h", { define = "OFF(x)=offsetof(PyFunctionObject, x)" }, "structmember.h"]`),
  and the flags the source was compiled with (`include`, `defines`, `cflags`), which port writes.
  Its interface is those headers read in that order, each macro set where it stands, and what a
  part of the source (a header only it includes that defines functions, ported with it) includes,
  where the part stood, under the
  module's flags and its own, with what the module's other
  sources define that its wires name and the headers do not declare. A C string there is the
  pointer C has, with its `NULL` and its identity, as the ported C keeps it: a `const char *`
  parameter and result are `ptr[i8]` (a `const unsigned char *` `ptr[u8]`), as a field and a
  global are, where the interface a program writes against the module gives a `str`, a copy.
  What it takes from another C module read as C++ (a header library's class, function or record)
  it binds from that module, which owns its classes, records and functions: a class is one Jac
  class wherever it is named, and an instance of libc++'s templates over it is the program's
  ([below](#a-std-class-over-a-modules-class)). libc++'s own headers
  are no module's but `libcxx`'s, so a translation unit that includes `<string>` binds
  `std::string` from `libcxx`, as a header library that includes it does.
  The generated C++ calls for a translated source compile together under its ordered headers
  and flags, so a header that defines a non-inline function supplies one definition to that
  source. Separate sources retain separate translation units. For example, two sources that
  include a header containing `static int next() { static int n = 0; return ++n; }` each start
  at 1. With `inline int next()` and external linkage, both use the same counter.
  An installed header can also belong to the translation unit itself. When the unit lists
  headers in several include directories, Clang reads their declarations and the requested
  template instances together. A request for a specialization uses the declarations already
  read, so it works even when a header has no include guard. A member template declared in
  an installed header can use the same types as the caller. When a local header and its
  caller both include an installed class, the defining file and the fully qualified C++
  type identify the same Jac class in both places. This also applies to a specific template
  instance. Conflicting definitions are diagnosed at the units that read them.
  Adding an include directory grants no access to private members of installed classes.
  A header library is such a module however the unit reaches it, through its table's `include`
  or by an `#include` of a path alone, and whether `jac.toml` or a `cmodule.toml` of its own holds
  its table: every reading of the project that sees its class, record, enum or class template
  takes it from the library, a header's unit as a source's, and never makes a copy of its own
  under a name of its own (`kit::Knob`, which a header of `duo` names by `#include
  "../kit/kit-c/plain.h"`, is `Knob` in every reading of `duo`, and the wire names kit's module:
  `"kit/kit-c/plain" ++> duo.dial { Knob }`).
  A C++ class, class template or enum of another header of its own module, which the
  module's other sources define (`duo::Stock` of `stock.h`, whose members `two.cpp` defines),
  it binds as a header library's, from the header's module: each header of a C++ module with
  sources that more than one of its sources includes is a module of its own (`duo.stock`;
  `tag.h`, though `tag.cpp` has its name), which owns its classes, so a class is one Jac
  class for every Jac module of `jac` that names it (`one.jac` gives `three.jac`'s `peek` its
  `Stock` and its `Pair[i32]`). When one header declares `class Item;` and another defines
  it, each translation unit uses the class from the defining header. Even a file that sees only
  the declaration can pass `nullptr` as `None` where a function expects an `Item *`.
  A C-like record such a header declares is its module's as a
  class is, and so is a function it declares, whichever source defines it: every unit that
  reaches the function binds it from the header's module, by the name it has there, and it stays
  that module's when the source that defines it is ported (the ported module's `def` defines it
  for C++). When that definition takes its parameter types from the same header, the wire
  from the header supplies those types. The return wire names the declarations the Jac module
  defines. It creates no import cycle and needs no reverse layer rule. An actual import from
  Jac in a C or C++ file still needs the rule for that direction.
  An overload only a source declares (`start(int, int)` beside the header's
  `start(int)`) is that source's, and no part of the header's name: the header's `start` stays
  `start`. A `friend` line in a class declares nothing of the class's header: a function or a
  function template a class befriends is the header's that declares it outside the class
  (node's `GetSockOrPeerName`, which `tcp_wrap.h` befriends and `node_internals.h` defines), and
  the class's header's only where friends alone declare it. The names a header gives are one
  answer for every reader of them: the header gives
  each C++ function it declares, and a wire for one names the header's module, the wire
  `neojac fmt --fix` writes into a source that stays C++ (`duo.internals --> duo.debug { safe }`
  for `cr::safe`, which `cred.cpp` defines) as the one port writes for a ported caller
  (`duo.internals ++> duo.user { safe, start }`); a C function is its definer's, as C links it.
  An enum such a header declares is its module's as a class is: a unit that reaches it binds it
  from there, and the header's module declares it. Two types of one name a header declares in two
  namespaces are each named by the qualified name, in the interface and in a wire alike
  (`duo.envf --> duo.env { duo_EnvF_Flags }`). Its shims, compiled with the module's flags into the module, call
  the members where the sources that stay define them; its enum is the interface's open enum.
  The header's module is read through a translation unit that includes the header: the first
  Jac module of `jac` whose unit names it, or, while port checks a file, that file's; where no
  Jac module of `jac` includes it, ported or not, the first source of the table that includes
  it, as the module's readings of its sources say. A Jac module's unit is the headers it
  includes, in its order, under its flags; a source's is the headers the source itself
  includes, in its order, under its flags, and nothing of its body. That is where the header is
  known to compile, and the unit is given what a Jac module's is of the module's dependencies
  outside the project. So a Jac program uses a class of such a module none of whose files is
  ported (`ledger.h`, which names `int64_t` and is read through `audit.cc`, which includes
  `<cstdint>` before it). No header of such a module is read alone or with its directory's
  other headers, so a header that does not compile alone (`tag.h`, which names `stock.h`'s
  classes without including it) is read where its sources read it. Every other unit that
  reads one of its classes reads the same class; one that reads it differently (a define of one file's that
  changes the class's members) is refused where the class is bound, naming the two units
  (E5133). A header under a table of its own (Node's `deps/uv`) is that table's. The module's
  headers are read as C++, as the table says once port has taken a C++ source off it
  (`language = "c++"`), and the wire names the header's module
  (`duo.stock ++> duo.one { Grade, Pair, Stock }`). The program of the module prints what it
  printed while the files were C++ ([Porting C++](port-cxx.md#library-classes)).
  A target table holds a target's own headers, after the base table's. The module's interface proper is read only
  where something other than its own Jac modules binds from it.
- `interpreter = true` says the module is an interpreter's C API, which the interpreter that
  loads an extension module gives it: a program that is an extension module
  ([Extension modules](../toolchain/packages.md#extension-modules)) compiles against the
  module's headers and links nothing of it, neither its sources nor its archives, libraries and
  frameworks, and takes those functions from the interpreter that loads it (on macOS it is linked
  as a bundle whose undefined symbols the loader resolves, as a C extension is). neojac's CPython
  says it of itself.
- `host = "<library>"` says the module's code is in a library neojac carries: `neojac-python`,
  CPython with what Jac code reaches it through, or `neojac-node`, the same of Node. neojac loads
  that library as its own interpreter, and a program using the module links it and has it beside
  the program (`libneojac-python.so`, `.dylib` on macOS; on Windows `neojac-python.dll` and
  `libnode.dll`), compiling none of the module's sources and linking none of its archives,
  libraries, frameworks and crates: those say what the library is made of, by the build of
  neojac's release, and a release carries the library and not the archives, so the sources,
  archives and crates such a table names need not be there. A program that is an extension module compiles what a module of
  `neojac-python` lists into itself, since the interpreter that loads it may be any CPython. The
  key is the runtime's own; another name is E5132. In a build for `wasm32-wasi` and in a bare
  program such a module is E5090.

  When you port part of a host in a source checkout, the host's tables can hold both Jac
  and native sources. If any table for the host lists a Jac module for the target, the
  program links the native parts of that host and the Jac code together. This keeps the
  host's private symbols available inside the host. You need the native build inputs for
  that target, including the archives. A release carries the finished libraries alone.

  In a Jac module listed by a runtime C module, a top-level `def:pub` also gives native code a function
  with that name and the C calling convention. Port writes it for a definition with external
  C linkage. For example, CPython's path setup can still call `pyembed_prefix` when its
  definition moves to Jac. A file-local C function has no such entry point.
- `platforms` names the platforms the module is for, as `--target` names them
  ([build](../toolchain/build.md#--target-building-for-another-platform)): `wasm32-wasi`,
  `linux-x86_64`, and the rest. It is built for those alone: in a build for another platform its
  program or object is not built and nothing is reported, and a program that imports it compiles
  and links none of its code there. Its files are read for those platforms alone too, a module
  for `wasm32-wasi` alone for that platform, which no other module's files are read for. A name
  that is no platform is E5132.
- `object = true` makes the module's artifact one relocatable object file, which another build
  links: the object of its one source, or the relocatable link of several (`-r`).
  `neojac build <directory> -o <file>` writes it, for the platform `--target` names. An object is
  linked into nothing and holds no Jac, so the keys that are a program's or a library's (`jac`,
  `libs`, `ldflags`, `frameworks`, `archives`, `whole_archives`, `crates`, `also_in`, `inline`,
  `export`, `interpreter`, `shared`, `prebuilt_shared`), in its table or a target table, are
  E5132, and so is an object with no sources. LLD makes no relocatable object for Mach-O or COFF,
  so for macOS and Windows an object has one source (E5090 otherwise). An object for
  `wasm32-wasi` alone that another build links is such a module:

  ```toml
  [c.start]
  object = true
  platforms = ["wasm32-wasi"]
  sources = ["start.c"]
  ```

  ```sh
  neojac build start -o start.o --target wasm32-wasi
  ```

  Its sources are compiled as every C module's are, `-fPIC` and `-ffunction-sections` among the
  flags neojac gives Clang after the table's own.
- A key the manifest does not know is E5132.

### Shared, exported and whole

- **`shared = "<name>"`** builds the module's code into a shared library, `lib<name>.so`,
  `lib<name>.dylib` or `<name>.dll`, which the build writes beside the program and the program
  loads. Every module naming the same `shared` goes into the same library. A build writes the
  library again when it is missing, and programs built into one directory share it.
- **`export = true`** makes the program export the module's symbols, those of its sources and of
  the static libraries it links, as an interpreter linked with `--export-dynamic` does, for the
  shared libraries the program loads to link against. Nothing else of the program is exported:
  its Jac, the other C modules (what their assembly sources define included) and its Rust
  modules are linked hidden. That holds for an ELF or Mach-O program. A Windows program exports nothing this way: there what an interpreter exports
  is its DLL's, as CPython's C API is `python315.dll`'s.
- **`ldflags`** are options for the linker of what the module is linked into: the program, or the
  extension module built from it. One written as a compiler driver is told, `-Wl,a,b`, is the
  options `a` and `b`. They are the linker's own (ld64's on macOS, ld's on Linux), so they belong
  under `[target.<os>]` wherever they differ, and an option the linker has none of fails the link.
- **`whole_archives`** links every object of an archive, not only those the link reaches. That is
  what a module that exports a C API needs of a library whose functions it exports though nothing
  in the program calls them.
- **An archive several modules name**, by one path or by several leading to the same file, is
  linked once into each output (the program, or a `shared` library), and whole if any of them
  lists it in `whole_archives`.
- **`also_in`** names, by their dotted names, the C modules that already hold this module's
  code: a library another module links whole that was built with these same sources. In a
  program with one of them the sources are not compiled, and the functions the headers declare
  are that module's; the code is in the program once either way.

## Inline modules

A module whose manifest says `inline = true` compiles to LLVM bitcode instead of objects, and the
program's module links it in, each source a unit of its own. The optimizer then inlines across its
C and the Jac, as it does between Jac modules, at the cost of optimizing its code again with the
program's on every build. C's own constructs carry through: `__attribute__((constructor))` functions run before
the program's code and `destructor` ones after it, and `used` data, weak references and computed
gotos are kept. `neojac build --c-archive` builds no program, so there an inline module compiles to
objects, which the archive holds with every other module's.

A program's functions of Jac are compiled for the processor its C is compiled for: the
platform's baseline as Clang defines it, or the one jac.toml's
[`[cpu]`](../reference/jac-toml.md#cpu) or `--cpu` names. So a function of an inline module is
compiled into the function of Jac that calls it in every build, and a shim neojac wrote for a
header's function leaves nothing of itself in the program.

## The vendors' intrinsics

The processor vendors' intrinsics are C functions that Clang's own headers define:
`<immintrin.h>` for x86-64, `<arm_neon.h>` for AArch64. neojac carries each as an inline C
module of the library, [`machine.x86_64` and `machine.aarch64`](../library/machine.md), so a
program imports an intrinsic and a call of it is the instruction it names:

<!-- example: not checked: a program for x86-64 alone -->
```jac
import from machine.x86_64 { _mm_add_ps, _mm_cvtss_f32, _mm_mul_ps, _mm_set1_ps }

with entry {
    a = _mm_set1_ps(f32(1.5));
    print(_mm_cvtss_f32(_mm_mul_ps(_mm_add_ps(a, a), a)));
}
```

```text
4.5
```

A project's own C module over a compiler's header is written the same way, for a header
`machine` has not: `headers = ["<x86intrin.h>"]` and `inline = true`, under
`[target.x86_64]` where the header is one architecture's. What holds of every such module:

- **An intrinsic that is a macro is no function.** One whose argument must be a constant
  (`_mm_shuffle_ps`, `_mm_extract_epi32`, `vgetq_lane_f32`) is a macro in the vendor's header,
  and is no name of the module (E1145). Write such an instruction in an
  [asm body](../language/impl.md#asm-bodies), or use the vector's own methods
  ([vector methods](../accel/vector-methods.md)).
- **An intrinsic needs the processor it is an instruction of.** The header says which feature
  each function needs (`_mm_shuffle_epi8` SSSE3, `_mm256_add_epi32` AVX2, `vsha1cq_u32` SHA-1), and
  importing one into a program built for a processor without it is E2355:

  ```text
  main.jac:1:29: error[E2355]: '_mm256_add_epi32' needs the processor features avx, avx2, which the processor this program is built for (x86-64) does not have: jac.toml's [cpu], or --cpu, builds it for one that does
  ```

  jac.toml's [`[cpu]`](../reference/jac-toml.md#cpu) names the processor a project is built
  for, its C modules with it, and `--cpu` names one for a build
  ([--cpu](../toolchain/build.md#--cpu-a-newer-processor)). A program that runs on any processor
  keeps such calls under a `comptime if target().vector_bits >= 256`
  ([compile-time values](../language/compile-time-values.md)).
- **`__m128i` and `__m256i` are vectors of 64-bit lanes,** as C declares them: `simd[int, 2]` and
  `simd[int, 4]`, whichever lanes an instruction computes on.
  [`v.as_lanes(T)`](../accel/vector-methods.md) gives the same bits as lanes of another width.

## C++ sources

A source Clang takes for C++ by its name (`.cc`, `.cpp`, `.cxx`, ...) compiles as
[`neojac c++`](c-and-cpp.md) compiles it, with libc++ and the module's `cxxflags` besides its
`cflags`. A header ending in `.h` that is C++ (a header-only library) is read as C++ when the
module's table says `language = "c++"`; a module with no sources may list its `headers` alone.
A C++ library built already is such a module that lists its `headers` and the `archives` it
links (LLVM's): Jac uses it as it uses a header-only library, a member its headers define
(inline, or a template's) called through the module's shim and one defined out of line at its
symbol in the archives.

C++ static objects are constructed before the program's code runs. Every program and shared
library links the toolchain's C++ runtime (libc++, libc++abi, and libunwind except on macOS)
statically, after everything else, so the linker takes only what something references, and a
program that references none of it links none.

### What a program binds of a C++ module

A C++ module's interface binds what the program names, and what the signatures of those reach,
never every class its headers declare: a library as large as LLVM's costs a program what it uses
of it.

- **What a program names** is every name its Jac writes: a class, a function, a method or a
  field, an operator by its `op_` name, a constructor by `make` or `init`, an overload by its
  name with its parameters' types (`push_back_move` names `push_back`). Of those, only the
  names some declaration of the library has count: the library's **index** of every name a
  program may name its classes, members and functions by, made once from its headers' parse and
  kept in the build cache, so a name that none of it has (a local's) asks for nothing. A name a
  module binds from another is asked of that module alone: a wire's names of the module it
  names, and a name a rendered interface takes from another module's interface (a class one
  header declares and another's signatures name) of the module that declares it. What a
  rendered interface declares asks nothing.
- **A C++ source that [`neojac port`](../toolchain/port.md) reads** names what its own code
  names, as Clang resolved it: a class by its qualified name, and a member by its own class's
  qualified name and its name (`clang::Decl::getKind`), so a member of that name of another
  class is not bound.
- **Of the module's classes and C++ functions** the interface binds those the program names, by
  their name or by their qualified name with `::` as `_` (`tally_Pair`). **Of each class it
  binds** it binds the members the program names, its constructors that take no argument, its
  copy and its destructor; and each class a bound member's signature names, by the same rule,
  so that what a call gives has its class. A Jac class deriving a C++ class has every virtual
  function a subclass may define.
- **Dynamic access to bound C++ methods** uses the names looked up across the Jac program.
  Calling `cls.make_i32(42)` and then `item.get()` through `any` keeps that factory and
  instance method available. Other bound methods need definitions only if the program uses
  them, for example through a direct call or virtual dispatch. A computed attribute name
  can select any public method, so all bound methods must then be linkable. Shared libraries
  and programs that expose Jac objects to Python also keep every bound method. A name
  computed at runtime cannot add declarations to the C++ module's interface.
- **A C++ union with a constructor or other C++ members** uses the same native object
  interface as a C++ class. C++ constructs and copies it, and a function can take or return
  the union by value. Read only its active member. A union cannot serve as a base class.
  Unions that C could declare keep their ordinary Jac union layout.
- **A class's name does not depend on what is named**: a class is named by its last part where
  no other class or record the library declares, a nested one counted, has it, and by its
  qualified name where one does. A record C could declare (a `struct` of plain fields, or one
  declared and never defined) is named by the same rule: with `duo::Hooks::Info`, a class (it
  holds a `std::vector`), and `duo::Tick::Info` and `duo::Imm::Info`, records, the three are
  `duo_Hooks_Info`, `duo_Tick_Info` and `duo_Imm_Info`. A `typedef` or a `using` of a class is that class, by the
  class's own name, however a header spells it (`using DefaultPolicy = IgnorePolicy;` written as
  a template's default is `IgnorePolicy`); only a typedef of a template's instance names it
  (`std::string`).
- **A use of a C++ function or variable is linked by its qualified name**, as C++ links it:
  `ada::parse` is not the inline `parse` another library defines in another namespace, and a
  wire for it names the module whose header declares it. One of C's linkage is linked by its
  name, as C links it.
- **A reading of a module's unit gives private and protected members of the module's own
  classes alone**: a library's class the unit reaches is read as the library's own reading reads
  it, and the library's headers the unit includes are read for nothing else. A class template's
  instance over a class another class keeps to itself (`std::list<Environment::ExitCallback>`,
  `ExitCallback` a private struct of `Environment`) is no class of any reading, the module's own
  too: no code outside that class may name it, so a field, a parameter or a result of its type
  is not bound, and the reason says the class that keeps it.
- **Clang parses a library's headers once** for a target: the parse is kept in the build cache,
  keyed by the library (its headers and its flags), and every reading of the library starts from
  it. What a reading binds is kept keyed by the library and what the program named of its
  index and asked for, so a program that names other things binds its own, from the same
  parse, and an edit that names nothing new of the library reads it no more.
- **A reading is read again only when what is asked of it grew.** A reading is made with what
  the program asks of it when it is made. The names asked of a reading are the names the
  program's own modules write (a member's name says nothing of whose class it is) and the names
  taken from that reading's module and from no other: an import from it, a wire that names it, a
  class another library's interface finds declared there. Once the program's modules are
  loaded, one walk of them gathers the instances of member templates and function templates
  they call. A reading whose asks grew is read once with all of them. What the interfaces read
  that way ask in turn (a name one takes from another module, an instance its own signatures
  call) is the next round, which reads again only the readings whose asks grew; a reading no
  one takes a new name from is not read again, and the program stands when a round grows none.
- **The store keeps Clang's reading of a unit separately from the Jac interface.** It keys
  precompiled headers, indexes and declaration rows by the Clang reader that made them and the
  reading's inputs, including flags, requested names and instances, and every file the reader
  opened. The reader's identity covers its source, the headers and file system it uses, its
  build options and the linked LLVM release. A change elsewhere in neojac can render a new
  Jac interface from those rows without running Clang again.
- **An instance a reading cannot make is left out of it**, and the rest is read: an instance or a
  call the program asks for that does not compile against the library's headers (a class no
  header the library lists declares, a member the library keeps to itself) binds nothing, and
  what was asked with it, before it or after it, binds as it would alone.

### What Jac uses of C++

A C++ file is wired into Jac as a C file is (`shapes.figures ++> main { Figure, Rect, scaled }`),
and Jac uses what it declares as C++ means it, through C-ABI shims neojac compiles from it.
Nothing needs to be `extern "C"`.

| C++ | Jac |
|---|---|
| A class | An `obj`, its methods called as Jac's: `r.area()`, `Figure.alive()` for a static one |
| A constructor | `C.make(args)` calls a constructor. If a static method already has the name `make`, constructors take names such as `make_()` and `make_i32(n)`. For `C()`, Clang selects the constructor for a call without arguments. It can be a template such as the one that makes an empty `std_unique_ptr[C]()`, or a constructor such as `explicit C(unsigned reserve = 0)` whose defaults the interface can supply. E1621 reports an unavailable or ambiguous default, or arguments passed directly to a class outside the aggregate case below. |
| An aggregate: a class with no constructor of its own and no base, whose fields each have a name and are neither bit-fields nor arrays (`struct Entry { std::string name; bool on; int weight = 3; };`) | A call of the class with its fields' values, in their order or by their names, as a Jac `obj` is made: `Entry(name, True, i32(30))`, `Entry(name=n, on=True, weight=i32(30))`, which C++ makes as `Entry{name, true, 30}` does. Every field is given: one C++'s list leaves out is given the value its initializer has. A field of class type is passed by value (below). A reference field can take an lvalue of class type. The aggregate borrows the object for its lifetime, so the object must outlive it. A temporary cannot supply the reference. An aggregate that borrows a field cannot change owners through `disown()` or `adopt()` because the raw handle would lose the borrow’s lifetime (E1306). It is bound where the program names the class; where a field's type is one the interface does not bind, the class is made by `Entry()` alone |
| A constructor template a call deduces a parameter of, of a class of a library's own | A member template named `make` (named by its parameters' pattern where the class has several), its how `c`: a program writes its instance with every template argument, `Global[Object].make[Object](isolate, o)`, which the asking module's unit declares as a function that gives `own Global[Object]`, made by `new` from the arguments; in a constructor's opening statement (`self.f = Global[Object].make[Object](...)`) the unit that defines the constructor's shim makes the member from the arguments in place, C++ choosing the instance. When the constructor takes a pack and default construction supplies no arguments, write the ordinary constructor call, for example `Wrap[i32].make()` |
| Any other constructor template | Each instance the program's C++ or its port names, a constructor named by its parameters, `make_` and their pieces, even where it is the class's one constructor: `std::string s(p)` is `std_string.make_ptr_i8(p)`; the constructors the class declares are named among themselves, so an instance a reading makes changes none of their names |
| A move constructor C++ declares for a class that declares none | `make_move`, as a declared one is, whether or not the program's code has made C++ declare it yet: `return p;` of a local `tally::Plain` is `return Plain.make_move(p);` |
| A copy, a destructor | `v.__copy__()`. An object whose destructor runs code is destroyed where its `own` owner's scope ends ([below](#c-values-whose-destructor-runs-code)); any other by `__del__`, when the Jac object is freed. A class whose destructor is not public has its constructor as `make` too, but only as `disown(Cls.make(...))`: the program has the handle and the class's own code ends the object (E1336). A parameter that takes such an object (a `std::unique_ptr`'s constructor) takes its handle: `std_unique_ptr[Sock, Closer].make_Sock(disown(Sock.make(k)))` |
| Single inheritance | The Jac classes derive each other: a `Rect` is a `Figure`, and a virtual call runs C++'s final overrider |
| A public base that is a C record | Its public fields are read and assigned on the class itself. In `struct Mark : Tagged, Counted {}`, `m.weight` and `m.count` reach the fields of `Tagged` and `Counted` where C++ places those bases in `m`. C++ looks up each name on the class, so a hidden field or one two bases give ambiguously is unavailable through it. |
| A second base, and more | The Jac class derives the first. The methods of another base, and of that base's own first bases, are the class's own (`d.speak()` of a `Dog` whose second base `Named` declares `speak`), called on the object as C++ calls them, except a name the class or its first bases declare, one two of its other bases both give (C++ finds no one member there), a constructor or a destructor, and a virtual method where a Jac class derives the class. A handle of another base, a function's `Named *` of a `Dog`, is of the same object, which C++ holds at another address; `held[Dog](n)` is the handle of the whole object, as `static_cast<Dog *>(n)` is, and `held[D](b)` of a base's handle where `D` is a Jac class deriving the C++ class is that Jac object ([a derived class's handle from a base's](pointers-and-native-memory.md#a-derived-classs-handle-from-a-bases)) |
| A virtual base | No base the Jac class derives: its public methods, and those of its own first bases, are the class's own, as a second base's are (`url.good()` of a `std::ostringstream`, whose `std::basic_ostream` has the virtual base `std::basic_ios`), each called on the object through C++, which finds the base wherever the object holds it. A class whose Jac base already has the virtual base's methods has them through that base. A virtual base no public path of inheritance reaches is none, as a private base is none. Nothing converts a handle to a virtual base or from one: C++ places that part at no fixed address, and port refuses such a conversion |
| An overload set | One function a member, named by its parameters' interface types: `scaled(double)` is `scaled_f64`, `scaled(int, int)` `scaled_i32_i32`, a second constructor `make_i32`; a parameter that points to a function of C++ types is named `fnx` then its result's and each of its parameters' names, as those types are named everywhere else: `apply(int (*)(const Info &), int)` is `apply_fnx_i32_Info_i32`; a name the namespace or the class declares once keeps it. A name declared more than once is named so whether or not the interface binds every one: `std::lock_guard`'s constructor from a mutex is `make_std_mutex`, though the one that also takes an `adopt_lock_t` is not bound. A member's bare name where it is overloaded (`s.compare(t)`) is E5133, whose reason lists the overloads by their names. A C function (one of an `extern "C"` block) that C++ functions overload keeps its own name, the one name C and every reading of its header give it, and only the C++ ones are named by their parameters: with `long tally_scaled(long, tally_mode_t)` and an inline `long tally_scaled(long, int)` beside it in `extern "C++"`, as `uv.h` has for `uv_tty_set_mode`, they are `tally_scaled` and `tally_scaled_word_i32` |
| A method that hides a base's method of its Jac name, with other parameters | Named by its parameters, as an overload is, so that the base's stays reachable: `Rect`'s copy assignment, which hides `Figure`'s, is `r.op_assign_Rect(other)` beside the inherited `op_assign`; one of no parameters is named `_none`. It is named so whichever header of the module declares the base: a move assignment that hides the base's is `op_assign_move_Info` as the copy assignment is `op_assign_Info`. One that hides it with the same parameters and another result (and is not virtual) is named so too, and by its result as well where that name is already a hidden base's: with `double value()`, `long long value()` and `int value()` down three classes, as V8's `Number`, `Integer` and `Int32` have `Value()`, they are `n.value()`, `w.value_none()` and `s.value_none_i32()`, each the function C++ calls through that class |
| An operator, a conversion | A method named `op_` and the operator's word: `c[i]` is `c.op_index(i)`, `s += t` `s.op_iadd(t)`, `c = d` `c.op_assign(d)`; a conversion `op_to_` and its type, `operator int()` `c.op_to_i32()`. Overloads are named apart as any member's. A class with a copy and a move assignment binds the move beside the copy as `op_assign_move`: `a = std::move(b)` is `a.op_assign_move(b)`. A comparison is the operator itself: `a == b`, `a != b`, `a < b`, `a <= b`, `a > b`, `a >= b` of a value of a C++ class is the comparison C++ makes of the two (E1624 where C++ has none), and its function's name is no name a program calls (E1654 for `a.op_eq(b)`) |
| An overload taking `T&&` beside one taking `const T&` | The rvalue one is the member's name and `_move`, the other keeps the name: `v.push_back(x)` copies `x`, `v.push_back_move(x)` moves it, as `a = std::move(b)` is `op_assign_move` |
| A member qualified `&&` or `const &&` | Add `_rvalue` or `_const_rvalue` to the member name. For example, `p.taken()` calls the lvalue overload and `p.taken_rvalue()` calls the rvalue overload on the same object. The latter can move from `p`. This also applies to operators and member templates such as `b.as_rvalue[int]()`. A port uses the overload Clang selected at the call site. |
| A non-member operator template | A function of the module named `op_`, the operator's word and the types of its parameters as the template writes them, its instance named at the call ([below](#function-templates)): `box + 2` is `op_add_tally_Box_T0[i32](box, 2)`. A non-member operator that is no template is a function named so too, always by its parameters' types, since argument lookup finds it beside every other operator of its word: `c - 2` of `operator-(const Counter &, int)` is `op_sub_Counter_i32(c, 2)`. A wire names either by its operator's name (`op_sub`) |
| A parameter whose default is a constant | Optional to a Jac caller, the default C++'s: `s.find_i8_uword(c)` is `s.find(c)` from position 0, and `s.substr(u64(1))` leaves `substr`'s `n = npos` to the member. A pointer's `nullptr`, or a value-initialized pointer (`pointer()`, `std::unique_ptr`'s `reset(pointer p = pointer())`), is a null pointer, `ptr[i32]()`, and `None` for a pointer to a class, so `u.reset()` empties a `std_unique_ptr[C]`: a header library's `int stepped(int by = 1, const int *extra = nullptr)` is `c.stepped()`, `c.stepped(i32(4))` or `c.stepped(i32(4), addressof(extra))`. A class's object made with no arguments (`int close(Mark mark = Mark()) const`, `const Mark &mark = Mark()`, as Node's `HandleWrap::Close(v8::Local<v8::Value> = v8::Local<v8::Value>())`) may be left out too: the parameter is `&Mark | None = None`, and where it is `None` C++ makes the object, `g.close()`. Only a trailing run of such parameters; a default that is no constant (`int then = seed()`) leaves its parameter, and those before it, required: a Jac caller gives it, and `neojac port` writes the default's expression where a C++ call left it out |
| A result by value | Owned by Jac; a result by reference is borrowed |
| A member's `const char *` result (`s.c_str()`, `s.data()`) | `ptr[i8]`, the pointer into the object; where C++ declares it so (`std`'s strings), a loan of it: the object is kept while the pointer is used ([below](#a-pointer-into-an-object)). `str(p)` copies its text (`str(s.c_str())`), and `print(p)` prints it ([Pointers](pointers-and-native-memory.md#what-a-pointer-does)). A free function's `const char *` result is `str \| None`, a copy, as a C function's is |
| A result that is a reference to a number or a pointer (`int &operator[](size_t)`, `int &at(size_t)`) | The read, and beside it the address of the place, `ptr[T]`, the member's or the function's name and `_at`: `v.op_index_at(i)[0] = x` for `v[i] = x`, `v.at_at(i)[0] += x` for `v.at(i) += x`, `slot_at(i)[0] = x` for a function's `slot(i) = x`. None where a member or a function of that name exists, and none for `const char *&` |
| A `std::nullptr_t` parameter (`int cleared(std::nullptr_t)`, `std::unique_ptr`'s `operator=(std::nullptr_t)`) | `None`'s type, given `None`, and C++ is given `nullptr`: `cleared(None)`, `u.op_assign_null(None)` |
| A fixed array field of a class (`unsigned table[4]`, `int rows[2][3]`) | A getter lends a pointer to the first element in the object (`ptr[u32]`, `ptr[array[i32, 3]]`). Writing `book.table[i] = n` changes the object's element. The array itself cannot be replaced. Const and volatile arrays and arrays whose elements have no typed pointer binding are left unbound. |
| A `va_list` or `va_list *` parameter | `VaList` or `ptr[VaList]`, including when a member takes the active list from a variadic function. Pass `ap` for `va_list` or `addressof(ap)` for `va_list *`. The list belongs to that invocation. |
| A pointer parameter or result | Typed as C++ types it: `int *` is `ptr[i32]`, `napi_value` (`struct napi_value__ *`) `ptr[napi_value__]`, `X **` `ptr[ptr[X]]`; a C record no header of the module declares is declared by the interface (`obj napi_value__;`), one type across the program with C's |
| An integer or floating-point reference parameter of a C++ method implemented in Jac | Both `int&` and `const int&` use `ptr[i32]`. Pass `addressof(n)` and read the value with `p[0]`. A `const` reference can observe writes to the same variable through a mutable argument. Only write through the mutable parameter. For an imported method with a native body, the ordinary binding takes a `const int&` by value. |
| A parameter that is a reference to a class (`const C&`, `C&`, or an alias such as `using Ref = C&;`) | A borrow, `c: &C`. C++ receives the original object with the reference’s declared qualifiers. Assignment through the reference is `op_assign`. |
| A parameter that is a class by value (`int take(Mark m)`) | A borrow, `m: &Mark`, of which C++ takes its copy. A class a program cannot copy (`void keep(std::unique_ptr<Mark> m)`) is moved from, as a parameter that takes it by `&&` is given: the Jac object is left as C++ leaves one moved from. A member that takes by value a class a program neither copies nor moves is not bound |
| A record C could declare (a C struct, or a record of an `extern "C"` block), by value, reference or pointer | The C record, one type across the program by its tag and members. Pass the record by value for `R`. For `R *`, `R &`, `const R &` and `R &&`, pass its address, `addressof(record)`, as a `ptr[R]`. A `const R &` parameter can observe updates through another parameter. A mutable reference can change the original record. Keep the storage live for every use |
| A pointer to a function of C++ types (`int (*f)(Counter &, int)`) | Its Jac form, `Callable[[Counter, i32], i32]`, given a def or a static method by its name, for a member's parameter or a free function's ([below](#a-jac-function-c-calls-back)); a pointer to a function of C types (`int (*f)(int)`) the same, `h.scaled(plus_one, i32(5))`, and one whose result is a pointer (Node-API's `napi_callback`, `napi_value (*)(napi_env, napi_callback_info)`) gives C the pointer the def returns, `Callable[[ptr[napi_env__], ptr[napi_callback_info__]], ptr[napi_value__]]` |
| A reference to a function (`void (&work)(void *)`) | Give a named definition or static method. A reference always names a function, so `None` is rejected. |
| A pointer to a member function of the class a Jac class derives (`int (T::*m)(int)`) | A method of the Jac class by its class, `Drop.plus_size` ([below](#a-jac-method-c-calls-through-a-pointer-to-a-member-function)) |
| A `std::function<R(A...)>` parameter, by value, by `const &` or by `&&` (`void keep(std::function<int(Counter &, int)> &&f)`) | `Callable[[A, ...], R]`, `Callable[[Counter, i32], i32]`, which takes any Jac callable, a closure among them, kept by the library for as long as it keeps the `std::function` ([below](#a-callable-c-keeps-in-a-stdfunction)); `Callable[[A, ...], R] \| None = None` where C++ defaults it to `nullptr` or to an empty function. A result or a non-const reference is unbound (E5133). A field of this type is exposed as a method. Class, function and member templates use the same [callable type](#a-callable-c-keeps-in-a-stdfunction) for a `std::function` template argument. For example, `std::vector<std::function<int(int)>>` becomes `std_vector[Callable[[i32], i32]]`. |
| `std::initializer_list<E>`, by value or `const &` | A Jac list, `list[E]`, its items made into `E`s one by one as braces make them: `total(std::initializer_list<int>)` is `total([i32(1), i32(2)])`, and one of the library's enum takes its open enum's values, `shades_weight([Shade.Light, Shade.Dark])`. Where `E`'s constructors, copy and move aside, are exactly one, public and no template, from one class or C record, the list holds those (`list[R]`); an `explicit` one raises `ValueError` when the call runs. Any other class's list holds its own objects, a standard container's constructor from a list among them: `std::vector<std::string> args = {"node"}` is `std_vector[std_string].make_list([std_string.make_ptr_i8(ptr[i8]("node"))])`. The overload is named `list` among its set's (`define_ptr_i8_list_ptr`). A `const std::vector<E> &` stays `&std_vector[E]` |
| A pointer to a record no header gives the members of (`napi_value`) | C's opaque handle, as a C function's is ([above](#what-jac-binds-from-the-headers)): a member taking or giving one is bound |
| `std::string`, `std::vector<int>`, `std::lock_guard<std::mutex>` | `std_string`, `std_vector[i32]`, `std_lock_guard[std_mutex]`: libc++'s classes, of the module `libcxx` ([below](#the-c-standard-librarys-classes)) |
| A pointer as a template's argument (`std::vector<Vt *>`) | `ptr[T]`: `std_vector[ptr[Vt]]`, `emplace_back[ptr[Vt]]`, a C record behind it the same type as C's |
| A thrown exception | A Jac exception: `std::out_of_range` is `IndexError` |
| A member function template | `o.m[A, B](args)`, the instance `m<A, B>`, made for the program ([below](#member-function-templates)) |
| A `constexpr` function a header declares and does not define (`constexpr bool IsSep(const char c) noexcept;`, defined in one source file) | Not bound: it is inline, so C++ calls it only in the file that defines it, and no definition written elsewhere can be `constexpr`. A ported source that defines it has it as its own function |
| A function template of a header library | `f_[A, B](args)`, the instance `f<A, B>`, made for the program ([below](#function-templates)) |
| A class template of the module | `T[A, B]`, the class `T<A, B>` by its template form, made for the program ([below](#class-templates)); a Jac class may derive one made with itself (CRTP, below); the standard library's are `libcxx`'s |

If two overloads would have the same Jac name because a class pointer
and a reference both name the class, the differing parameters keep the
way C++ passes them. For example, the overloads of `pick(int, ...)` on
`Item *`, `const Item *`, `Item &` and `const Item &` become
`pick_i32_ptr_Item`, `pick_i32_ptr_const_Item`, `pick_i32_refmut_Item` and
`pick_i32_ref_Item`. A typedef of `const Item` has the same effect.
The port calls the overload Clang selected, including when constructing
an object.

When a C++ overload returns a reference to a const number or character, port uses
the address of that element in the original object. For example, `&text[i]` on a
`const std::string&` calls the const subscript overload. Its address helper is
`op_index__neojac_const_at`. The pointer type `ptr[i8]` does not encode the C++
pointee's `const`. Read only through this pointer, and through `text.data()` when
C++ returns `const char *` (including the C++14 overload). Both addresses are
valid only while the string is alive and its storage remains valid.

A wire may name an overload set by its C++ name, and binds each member: `tally.tally ++> main {
twice }` binds `twice_i32` and `twice_f64`, which the Jac code calls.

A header library's function is the module's wherever in its directory it is defined: node-addon-api's
`napi.h` declares functions that `napi-inl.h`, a header only `napi.h` includes, defines. A wire
names it from the header the module lists (`headers = ["napi.h"]`), and so does a use of it from
another C++ file of the project. Of a library that lists several headers (LLVM's, which a file
reaches through as many as it includes), a wire names a class or a function from the header
that declares it: `toolchain.llvm.include.llvm.IR.Module ++> app.units { Module }`. A name a
header the table does not list declares is the listed header's that first brings that header
in, in the library's own reading, its listed headers taken in the table's order: a wire names
it from that header's module whichever listed header a source includes.

### Member function templates

A call of a C++ class's member function template names its instance by type arguments in brackets,
as a call of a Jac generic method may ([Generics](../language/generics.md)): `o.m[A, B](args)` calls
`m<A, B>`, and a static one is called by its class, `C.m[A](args)`.

- **Its type arguments are Jac types**, as the interface writes C++ types: a class of the module, a
  `libcxx` class, a number type (`i32` for `int`, `int` for a 64-bit integer, `float` for
  `double`), or `None` for `void`: `c.settled[None](True)` is `c.settled<void>(true)`.
- **An enum argument keeps its declaring namespace.** If Clang deduces
  `alpha::Reloc::ID` and `alpha::Code::ID` for a parameter pack, `port` can write
  `reader.combine[alpha_Reloc_ID, alpha_Code_ID](a, b)`. This selects the same
  specialization even when both enums use the same integer type.
- **A type argument says what C++ instantiated**: `T` is the type by value, `&T` is
  `const T &` and `&mut T` is `T &`, as a def's parameter given to C++ is read.
  `said.emplace_back[std_string](s)` is the instance for an rvalue, which moves `s` into the
  vector; `said.emplace_back[&mut std_string](s)` is `emplace_back<std::string &>`, the instance
  C++ makes for `said.emplace_back(s)` of a local, which copies it, and `[&std_string]` the one
  for a `const` string. A number given by reference is its place, a `ptr`:
  `duos.emplace_back[&mut i32, &mut i32](addressof(a), addressof(b))` takes the addresses of
  two `i32` locals, as port writes an `int` local whose address C++ takes.
- **A `const` in a type argument is written `const[T]`**
  ([E1652](../reference/diagnostics/e16.md#e1652)), and names another instance, as in C++:
  `b.data[const[i8]]()` is `data<const char>`, `b.data[i8]()` is `data<char>`. What the instance
  gives is typed as Jac types it, `ptr[i8]` for a `const char *`. A type argument whose const
  the interface cannot place (`const void *`) names no instance. A class template's argument is
  written so too ([Class templates](#class-templates)).
- **A C number type Jac's numbers do not name is written by its C name**, there and nowhere else
  ([E1653](../reference/diagnostics/e16.md#e1653)): `c_schar` (`signed char`), `c_char8`,
  `c_char16`, `c_char32`, `c_wchar`, `c_long`, `c_ulong`, `c_longlong`, `c_ulonglong` and `c_size`
  (`size_t`). Where on a target a C name's type is the type of a Jac number, the two are one name
  there: on Linux `c_long` is `int` and `c_ulong` and `c_size` are `u64`, so `std_vector[c_long]` is
  `std_vector[int]`, and `c_longlong` is its own instance beside them; on macOS `c_longlong` is
  `i64` and `c_size` is `c_ulong`. A value of the instance's members is the Jac number the target
  gives the C type. A declaration of the program's own of one of these names is that declaration,
  as a class named `ptr` is.
- **A template is named by its C++ name** where the class has one template of that name. Templates
  of one name are named as an overload set's members are, by the types of the parameters that do
  not name the template's own: `add(const T &)` is `add_`, `add(const char *, const T &)` is
  `add_ptr_i8`. A plain member beside a template of its name keeps the name too, as
  `Box[i32].keep(i32(3))` does below: type arguments in brackets name the template's instance,
  and a call with none the plain member. With `void reset()` beside `template <class S> void
  reset(const Box<S> &)`, as v8's `PersistentBase<T>` has `Reset()` beside `Reset<S>(...)`,
  `g.reset()` is the plain one and `g.reset[i32](b)` the template's instance.
  If two templates still have the same name after including their parameter types,
  a different template argument count distinguishes the later one. For example,
  `make_T0_args_1_to_4` takes one required template argument and up to three more
  with defaults. A trailing template parameter pack adds `_pack` to this suffix.
- **An operator template and a conversion template are member templates too.** An operator
  template is named `op_`, the operator's word and its parameters' types as the template writes
  them: `template <class U> Box &operator=(const U &)` is `b.op_assign_T0[float](3.5)`. A
  conversion template is named `op_to_` and the type it converts to as the template writes it,
  a template parameter `T` and its place among them: `template <typename T> operator T *()
  const` is `op_to_ptr_T0`, and where C++ converts by the type it needs (`int *seen = lent;`),
  Jac names the instance, `seen: ptr[i32] = lent.op_to_ptr_T0[i32]();`.
- **A pack's arguments are written each where the pack stands**: with `template <typename...
  Given> static int made(int base, Given &&...given)`, `Setup.made[&mut Counter, i32](i32(1), c,
  i32(2))` is `made<Counter &, int>`, the instance C++ deduces for `Setup::made(1, c, 2)` with `c` a
  local.
- **An instance is named by its template's arguments up to the last one that differs from its
  parameter's default**, every template's alike, a class's (`std_vector[i32]`), a free
  function's and a member's, and C++ fills the defaults left out: `g[i32](v)` of `template
  <class T, class A = std::allocator<T>> int g(const std::vector<T, A> &)` is
  `g<int, std::allocator<int>>`, and libc++'s `template <class _Up = value_type,
  enable_if_t<..., int> = 0> optional &operator=(_Up &&)` writes `_Up` only where it is no
  `value_type`, and never the parameter that only constrains. **An instance whose arguments are
  all their defaults is named by the template's name alone**, a class as the bare class is
  (`template <class A = int> class Names2`: `Names2<>` is `Names2`, and `Names2[i32]` written
  out is the same class), a function or a member as a plain one is, and every reading makes it: with `template <class U = int> U widened() const`,
  `c.widened()` is `widened<int>`; with `template <class U = int> U hundredfold(int k)`,
  `hundredfold(k)` is `hundredfold<int>` and `hundredfold[u8](k)` is
  `hundredfold<unsigned char>`.
- **Two member templates of one name that differ only in `const`** and that no parameter names
  apart (`template <class U = T> U &inner() &` and `template <class U = T> const U &inner() const
  &`, as `tl::expected`'s `value()` and `operator*` are) are one member template to Jac, `inner`, as
  two members that are no templates are one member: the first declared is the one bound, and a
  call C++ resolves to the other is a call of it.
- **A member template a base declares is called through the object**, a class template's base
  too: with `template <class T> class Global : public Handle<T> {}` and `Handle<T>` declaring
  `template <class S> void reset(const Box<S> &from)`, `g.reset[i32](b)` of a `Global[i32]` is
  `Handle<int>::reset<int>`.
- **The program's build makes each instance it names**, though nothing in the C++ makes it, and
  **the instance is the module's that names it**, as in C++ it is instantiated in the translation
  unit that uses it: it is declared in that module's own unit, a function whose first parameter
  is the object (`&` for a `const` member, `&mut` for any other, none for a static one), defined by
  that unit's shim. A Jac module that only imports the library has a unit of its own for what it
  names, read from the library's headers; a module of a C++ module (a ported source) has its
  module's, so an instance over a class of the module's own headers is made where that class is
  declared: `Pick.by_i32[Mark](k)`, `Pick` a library's and `Mark` the module's, as V8's
  `PersistentBase<T>::SetWeak` is instantiated over a class of Node's. So is a library's
  function template's (`kept[Mark](m)`), and an instance over a standard class that holds the
  module's (`kept[std_vector[Mark]](marks)`, as V8's `Just` of a `std::vector` of Node's
  `BaseObjectPtr`). **A module's unit is read once for all the module names, for each target**:
  [`neojac port`](port-cxx.md) gathers every instance a source's calls name before it writes
  anything, and a check every instance a module's Jac names, and each is asked of the unit in
  that one reading, with the names the module's own code writes. Each instance is answered on its
  own: one that does not compile, though Clang reports its error in the library's header, is
  left out with its reason, and the others are made. The reading is kept in the build cache by
  the unit's headers and flags, the module's names and the instances it names, so a second run
  that names the same reads nothing. The library's interface is the same whatever a program
  names: no instance a program names is a member of the library's class. `x.m[A](args)` calls the instance of the receiver's
  class, or of the nearest base that declares the template. Two modules that each name one
  instance each have it. An argument is named as the module's unit names it, wherever it is
  declared: a class of another header of the same C module (`realm.AddBindingData[BindingData,
  i32](k, 3)`, with `Realm` in one header and `BindingData` in another), a library's class by
  the name its interface gives it (`v8_Value` where the library declares another `Value`), a
  pointer as `ptr[T]` and a pointer by reference as `&mut ptr[T]`. A result of a class type is
  owned, as any result by value is. The standard library's classes' member templates
  (`emplace`, `emplace_back`) are still made by the reading that declares the class: `libcxx`'s,
  or that of the library over whose classes the instance is.
- **When no reading produces an instance**, [`neojac port`](port-cxx.md) reports E4001.
  The [draft](../toolchain/port.md) marks the unresolved call and records the reason.
  The unit may be unable to spell an argument, or no member template of that name may
  take that many arguments. The instance itself may fail to compile or have a parameter
  the interface does not bind (`it takes a duo::Stock * by reference, which Jac does not
  write through`).
- An instance the template does not take, or whose argument is no class or number type of C++, is
  E1620 where the program names another instance of the template that the build makes. Where it
  names none, the class has no member of that name, and the call is E1030 (`Counter has no field
  'to'`). E1030 names the class as the program writes it, an instance by its template form:
  `said.nothere[std_string, i8](i8(1))` of a `std_vector[std_string]` is
  `std_vector[std_string] has no field 'nothere'`, and the type arguments after the name are not
  judged.

The header library `tally/tally.h`, a C module of the project with `language = "c++"`:

```cpp
class Counter {
public:
    explicit Counter(int start) : count(start) {}
    int value() const { return count; }
    template <class T> T to() const { return T(count); }
    template <class T> int add(const T &x) { count += int(x); return count; }
    template <class T> int add(const char *why, const T &x) { count += int(x) * 2; return count; }

private:
    int count;
};
```

<!-- example: not checked: needs the C module tally, wired tally.tally ++> main { Counter } -->
```jac
with entry {
    c = Counter.make(i32(7));
    again = c.to[Counter]();
    print(c.to[float](), again.value());
    print(c.add_[i32](i32(2)), c.add_ptr_i8[float]("half", 1.5));
}
```

```text
7.0 7
9 11
```

### Function templates

A header library's free function template is called by its instance, named by type arguments in
brackets as a member template's is: `kept_[Counter](c)` calls `kept<Counter>`.

- **Free templates in different namespaces keep separate names.** If both `gauge` and `other`
  declare `template<class T> int get(T)`, Jac calls them as `gauge_get[i32](42)` and
  `other_get[i32](42)`. The names depend on the module's declarations, so a caller using
  just one of the two gets the same spelling.
- **A name that has templates names all its members by their parameters**, as an overload set's
  are, a template by the types of the parameters that do not name the template's own: beside
  `template <class T> T kept(T v)`, `int kept(const char *why)` is `kept_ptr_i8`, and the template
  is `kept_`. A wire names the set by its C++ name (`tally.tally ++> main { kept }`), and binds
  both.
- **A non-member operator template** is named `op_`, the operator's word and the types of its
  parameters as the template writes them: `template <class T> Box<T> operator+(const Box<T> &,
  const T &)` is `op_add_tally_Box_T0`, and `box + 2` is `op_add_tally_Box_T0[i32](box, i32(2))`. Two operator
  templates whose parameters are written alike but for a class's template arguments, as the
  standard library's `operator<<` of a `basic_ostream<C, T>` and of a `basic_ostream<char, T>`
  with a C string are, are each named with the class's arguments: with
  `Sink<C, T> &operator<<(Sink<C, T> &, const char *)` and
  `Sink<char, T> &operator<<(Sink<char, T> &, const char *)`, `s << "ab"` over a
  `Sink<char, int>` is `op_shl_duo_Sink_char_T0_ptr_char[i32](s, ptr[i8]("ab"))`, and over a
  `Sink<int, int>` `op_shl_duo_Sink_T0_T1_ptr_char[i32, i32](w, ptr[i8]("ab"))`.
- **Its type arguments are Jac types**, as a member template's are
  ([above](#member-function-templates)), and **each instance is the module's that names it**,
  made in that module's own unit, which includes what its source includes and so sees the
  template and every type the instance names, the module's own among them: `boxed[ptr[Stock]]`
  of a header library's `template <class T> Box<T> boxed(const T &t)` over the module's own
  `Stock`. A function template of the standard library is made in `libcxx`'s reading, and an
  instance of it that names a module's class in the unit of the module that names it, where
  the class is seen: with `class Data` in the module's header, `std::make_unique<Data>(k, 2)`
  is `std_make_unique_T1[Data, &mut i32, i32](addressof(k), 2)`, the template imported from
  `libcxx` as any of its templates is.
- **A type pack can expand inside a parameter's type.** Given
  `template<int n, class... T> int num(const Nest<T...>& x)` and a `Nest<int, int>` called
  `x`, the call `num<2>(x)` becomes `num[2, i32, i32](x)`. Clang checks the complete
  specialization, including the types it deduced from `x`.
- **Template overloads keep their own results.** When overload names would collide, the
  parameter's `const` qualifier and the positions and types of value parameters distinguish
  them. For a `std::tuple<int, double>`, `std::get<0>` selects by index and
  `std::get<int>` selects by type. When the selected function returns a mutable reference,
  `port` uses its address for an assignment such as `std::get<0>(pair) += 1`.
- **A pack of types that only constraints follow is the last parameter a program names**:
  libc++'s `template <class T, class... Args, enable_if_t<!is_array<T>::value, int> = 0>
  unique_ptr<T> make_unique(Args &&...args)` is called as a template whose pack is last, the
  pack's types written one by one after `T`, and no instance writes the parameter that follows,
  which only constrains.
- **A value parameter of an integer or bool type is written as its value**, a comptime
  argument: with `template <int K, typename T> int scaled(T x)` and `template <bool B> int
  signed_by(int x)`, `scaled[-2, float](2.5)` and `signed_by[False](k)` are `scaled<-2,
  double>` and `signed_by<false>`. A value parameter of any other type is not bound.
- **An array taken by reference is the array's place**, a `ptr[array[T, N]]`, as a number taken
  by reference is a `ptr[T]`: `inline int firsts(const char (&s)[3])` is `def firsts(s:
  ptr[array[i8, 3]]) -> i32`, and C++ is given the array the pointer points at. A string
  literal is given as `ptr[array[i8, N]]("ab")`, the address of its bytes, `N` its length with
  the NUL (`ptr[array[i8, 5]]("name")`); another length, or a str that is no literal, does not
  check (E1235, E1619). With `template <unsigned long N> int lettered(const char (&s)[N])`,
  `lettered[5](ptr[array[i8, 5]]("name"))` is `lettered<5>("name")`. An array of an item that
  is no C number taken by reference is not bound.
- **An instance of no template argument**, a pack the call leaves empty, is called by the
  template's name with no brackets: with `template <class... Rest> int counted_args(int first, Rest...
  rest)`, `counted_args(i32(10))` is `counted_args<>(10)`, the instance the library's own code
  makes where it calls `counted_args(5)`.
- **A function template of a C++ module's own header** is called the same way, its instance
  the module's that names it, as a member template's is
  ([above](#member-function-templates)): a ported source's call is asked of its module's unit,
  which makes the instance C++ deduces for the call and declares it as a function, and each
  template argument is written, a deduced one too. With `template <typename T> int doubled(T x)`
  in the module's header, `doubled(s.total()) + doubled(true)` is `doubled[i32](s.total()) +
  doubled[bool](True)`. A template of the header of the ported source's own stem is the
  module's own name, with no wire, as the header's `static inline` function is: with `template
  <typename T> int tripled(T x)` in `dial.h`, `dial.cpp`'s `tripled(k)` is `tripled[i32](k)` in
  `duo.dial`. A pack's arguments are written in order, a forwarded local as `&mut T`
  and its address: with `template <typename... Args> int summed(int base, Args &&...args)`,
  `summed(1, u, 2.0)` of an `unsigned` local `u` is `summed[&mut u32, float](1, addressof(u),
  2.0)`, and `summed(k)`, which gives the pack nothing, is written plain. A pointer variable is
  a place as a number is: `initials(k, name)` of `template <typename... Args> int initials(int
  base, Args &&...args)` and a `const char *name` is `initials[&mut ptr[i8]](k,
  addressof(name))`, the instance's parameter `ptr[ptr[i8]]`, through which C++ writes the
  pointer.
- **A function template's parameter that is a pointer to a function is given a function by its
  name**, in the brackets: with `template <typename T, int (*F)(const typename T::HandleType *,
  int)> int named(T *wrap, int n)` in the module's header, node's `GetSockOrPeerName`, C++'s
  `named<Wrap, near>` is `named[Wrap, near]`. The name is a function the module's headers
  declare, or a C library's function (`summed_by[Pool, cpool_total]`), imported as for a call of
  it; the module's unit makes the instance with that function's address. The argument is a
  function's name alone: a function Jac defines, a lambda, a method and a variable that holds a
  function are not taken there.
- An instance the template does not take, or whose argument is no class or number type of C++, is
  E1622.

With `tally/tally.h` holding

```cpp
template <class T> T kept(T v) { return v; }
inline int kept(const char *why) { return static_cast<int>(__builtin_strlen(why)); }
template <class T> Box<T> operator+(const Box<T> &a, const T &b) { return Box<T>(a.get() + b); }
```

<!-- example: not checked: needs the C module tally, wired tally.tally ++> main { Box, Counter, kept, op_add } -->
```jac
with entry {
    c = Counter.make(i32(13));
    print(kept_[Counter](c).value(), kept_[float](2.5), kept_ptr_i8("four"));
    print(op_add_tally_Box_T0[i32](Box[i32].make(i32(1)), i32(2)).get());
}
```

```text
13 2.5 4
3
```

### Class templates

A class template of the module is named by its template form, as the standard library's are
([below](#the-c-standard-librarys-classes)): `T[A, B]` is the C++ class `T<A, B>`, its arguments
Jac types as the interface writes C++ types (a class of the module, a `libcxx` class, a number
type, or `None` for `void`: v8's `Maybe<void>` is `Maybe[None]`). It is the module's own class, the same Jac class its functions take and give, with its
constructors, methods and operators bound as any class's are. The program's build makes each
instance the program names, whether or not the module's C++ reaches it.

Before exposing an operation that destroys an instance or passes it by value,
neojac asks Clang to check the destructor, including cleanup of members and bases.
For example, a header can declare `Stock` without defining it and still provide
`Item<Stock>` with a `Stock *` field. If `~Item()` calls `ptr->release()`, that
operation needs the definition of `Stock`. The interface skips overloads that
need this destruction and can still bind an overload taking `const Item<Stock> &`.

A class in an anonymous namespace belongs to its translation unit. A class or function
template instantiated with that class belongs to the same unit. For example, the C++ code
for `Wrap[Entry].make()` and `std_make_unique_T1[Entry]()` shares the unit that defines
`Entry`'s virtual methods. Two sources that include the same header declaring such a class
each get their own `Entry` and instances, under their own C++ standard and preprocessor
definitions.

Two translation units that include the same installed header share a Jac enum for each
externally visible C++ enum it declares. For example, a method that takes `Base::Linkage`
accepts a value of that enum from another file. If preprocessor settings give a member
different values in the two units, neojac reports E5133. An enum in an anonymous namespace
has internal linkage, so each translation unit gets its own type and values.

An instance has the members of the class body C++ picks for its arguments: the template's, or a
specialization's the header writes, partial (`template <Weighed T, int N> class Buf<T, N>`) or
explicit (`template <> class Buf<bool, 2>`). `Buf[Mark, 3]`, an instance of the partial one,
has that one's `Total()` and its constructor, and none of the template's `At()`.

A `const` at any depth of an argument is written `const[T]`, as C++ tells the instances apart
by it: `Box<const int>` is `Box[const[i32]]` beside `Box<int>`'s `Box[i32]`,
`std::vector<const char *>` is `std_vector[ptr[const[i8]]]` beside `std_vector[ptr[i8]]`, a
map's `std::pair<const K, V>` is `std_pair[const[K], V]`, and a pointer to a const class
`ptr[const[Counter]]`. Each is a class of its own, with its own members. What a member gives is
typed as Jac types it (`Box[const[i32]]`'s `get()` gives an `i32`). An argument whose const the
interface has no place for (`const void *`) names no class: one the module's C++ reaches is left
out of its interface, saying so.

An interface names a class template's number argument, for its target, by `int` where the type
is `intptr_t`'s, else by the width name whose type it is, else by the C name of the builtin type
itself ([Member function templates](#member-function-templates)): on Linux `std::vector<long>`
is `std_vector[int]` and `std::vector<long long>` `std_vector[c_longlong]`, on macOS
`std_vector[int]` and `std_vector[i64]`; `Buffer<char16_t, 64>` is `Buffer[c_char16, 64]`
everywhere, beside `Buffer[u16, 64]`, which is `Buffer<unsigned short, 64>`. Two C++ instances
are never one Jac class.

A class template whose last parameter is a pack of types (`template <typename V, typename...
Its> class Cat2`) has no Jac declaration of its own: each instance is a class of its own, named
by the template's name and all its arguments, one after another, the pack's where the pack
stands. `tally::Cat2<int, long, short>` is `Cat2[i32, c_long, i16]` on Linux, made by its
`make` members and called as any class is; `Cat2<int>`, whose pack is empty, is `Cat2[i32]`. The
template's name alone names no class. If the pack is the only parameter, `Nest<>` becomes
`Nest[]` and the bare name `Nest` reports E1622.
A default written out in full names the same instance as the default left out: with `template
<typename U, typename M = Meta<U>, typename... Xs> class Pm`, `Pm[i32, Meta[i32]]` is `Pm[i32]`,
the class `tally::Pm<int>` is.

With `tally/tally.h` holding

```cpp
template <class T> class Box {
public:
    explicit Box(const T &v) : held(v) {}
    T get() const { return held; }

private:
    T held;
};

inline Box<int> boxed(int v) { return Box<int>(v); }
```

<!-- example: not checked: needs the C module tally, wired tally.tally ++> main { Box, Counter, boxed } -->
```jac
with entry {
    bx: Box[i32] = boxed(i32(5));
    print(bx.get(), Box[i32].make(i32(6)).get());
    tc = Counter.make(i32(13));
    made = Box[Counter].make(tc);
    print(made.get().value());
}
```

```text
5 6
13
```

`Box[i32]` is the class `boxed` gives; `Box[Counter]` is an instance nothing in the C++ makes.
An instance whose argument is no class or number type of C++, or no integer for a value, is
refused by name.

- **A template's parameter that is a value of an integer type or a `bool` is a `comptime`
  parameter**: `template <class T, int N> class Ring` is `obj Ring[T, comptime N: int]` in the
  interface, and `Ring<int, 3>` is `Ring[i32, 3]`; `template <class T, bool Neg = false> class
  Flip` is `obj Flip[T, comptime Neg: bool = False]`, and `Flip<int, true>` is `Flip[i32, True]`.
- **A class template whose parameter is a pointer to a data member** (`template <typename T,
  Link<T> T::*M> class List`, node's `ListHead`) is given the member named by its class:
  `List[Item, Item.link]` is C++'s `List<Item, &Item::link>`. It names a field, not a value a
  program computes, and is taken only where the C++ parameter is a pointer to a data member:
  anywhere else `Item.link` as a template's argument is refused (E5090). A pointer to a member
  function as a template's argument is not bound.
- **A function template's parameter that is a pointer to a data member is given the member the
  same way, in the brackets**: C++'s `holder_of(&Watch::dial_, d)` of `template <typename Inner,
  typename Outer> Holder<Inner, Outer> holder_of(Inner Outer::*field, Inner *pointer)`, node's
  `ContainerOf`, is `holder_of[Watch.dial_](d)`. The member decides the instance, as C++ deduces
  it from the argument, and stands in the parameter's place: the function the program calls
  takes the parameters that are left. Jac has no value for a pointer to a member, so the
  argument is a field named by its class, bound where the call is written; a pointer to a
  member a program computes or keeps is not bound.
- **A parameter's default is the generic's default**, where it is a type the interface can
  say over the parameters before it and the module's class templates, or a value no parameter
  decides: `template <class T, class Step = Plus<T>> class Keyed` is
  `obj Keyed[T, Step = Plus[T]]`, and `Keyed<int>` is `Keyed[i32]`, the default left out as C++
  leaves it; `Flip<int>` is `Flip[i32]`, the class `Flip[i32, False]`. A default C++ computes
  from the other arguments (llvm's `SmallVector<T>`'s `N`, `template <class T, bool Big =
  IsWide<T>::value> class Wide`) is none, and such an instance is named with the argument C++
  gives it: `Wide<double>` is `Wide[float, True]`.
- **A class template a class declares is a template of the library's**, as one of its namespace
  is, named by its last part where no other template of the library has it: with `class Rack {
  public: template <class T> class Slot { ... }; }`, `tally::Rack::Slot<int>` is `Slot[i32]`, as
  clang's `DeclContext::specific_decl_iterator<FunctionDecl>` is
  `specific_decl_iterator[FunctionDecl]`.
- **A library's enum is an [open enum](../language/enums.md#open-enums)**, scoped or unscoped, of
  the integer type C++ gives it: `enum class Shade : unsigned char { Light = 1, Dark = 2, Darkest
  = 2 }` is `@open_enum enum Shade: u8 { Light = 1, Dark = 2, Darkest = 2 }` in the interface,
  `Darkest` another name of `Dark`'s value. A parameter, a result and a field of it take and give
  it, its value crossing as its integer, so a value no enumerator names comes back as it is:
  `darker(darker(Shade.Light))` of a C++ function that gives `static_cast<Shade>(7)` is
  `Shade(7)`. An enum of `uint64_t` is `enum Flags: u64`, and what C++ gives back is made the
  enum from that `u64` as it is (`Flags(v)`, [Open enums](../language/enums.md#open-enums)); both
  named and unnamed values keep all 64 bits, including `1ull << 63` and `UINT64_MAX`.
  A negative Jac `int` still raises `ValueError`. An unscoped enum's enumerators are also names of the module, as C++ names them in
  the enum's scope: with `enum Flag { FlagNone, FlagRead, FlagWrite }`, `FlagWrite` is
  `Flag.FlagWrite`. An enum of the translation unit's own scope that is not scoped is C's: its
  enumerators are integer constants.

- **A member template of an instance only the program names is made for it too.** With `Box`
  holding `static int keep(int v)` and `template <typename F> static int keep(int v, F f)`, which
  makes a `Counter` of `v` and returns `f(c, 1)`, `Box[i16].keep(i32(4), bump_by)` is the
  instance of `Box<short>::keep` for `bump_by` ([A Jac function C++ calls
  back](#a-jac-function-c-calls-back)), though nothing in the C++ makes `Box<short>`, and
  `Box[i32].keep(i32(3))` the static that is no template.

- **An instance of a template over another module's type is the program's.** With `ledger.h`, a
  header of a C++ module with sources, declaring `enum class Kind` and `tally::Box<Kind> kind()
  const;`, the instance `tally::Box<ledger::Kind>` is neither tally's nor ledger.h's: tally's
  reading cannot spell `ledger::Kind`, and a library's interface is the same for every program,
  whatever the program asks of it. It is read through the translation unit that reaches it (the
  unit of the module whose declaration names it, which reaches the template and every argument),
  and it is one Jac class for the program, named by its template and its arguments: a program
  writes it `Box[Kind]`, `Box` tally's and `Kind` ledger's, and never names where its class is
  declared. One that only the program writes is read through the unit of an argument's module
  where that reaches the template, and otherwise through the template's own module where that
  reaches every argument: `Buf[Ticket, 64]`, `Buf` a template of a module whose header includes
  tally's `Ticket`. Two units that read it differently are [E5133](../reference/diagnostics/e51.md#e5133),
  as for a class. The same holds of a template of one header of a module over a class of another
  (`ListNode<ReqWrapBase>`), of a class nested in such an instance, and of an instance among
  another's arguments. A declaration that names such an instance and that no name the program
  writes reaches (a function a source of the module defines that no Jac calls) is left out of
  the interface with its reason, as any declaration the interface cannot bind, and is no error.
  A class such an instance declares (`Slots<Grade, 3>::Mark`) is reached with the instance, and
  is the program's as the instance is: it is declared in the instance's module, with the
  instance, a private one too where the template is of the module's own directory (a private
  `Item` a `std::priority_queue` member of the template holds), and whatever reaches it (a
  standard library instance over it, a member's type) binds it from there. An instance of any
  template over such a class (`CopyOnWrite<ThreadsafeCopyOnWrite<M>::Impl>`), which only the
  instance that encloses its argument can spell, is declared there too, in that instance's
  module, the enclosing instance's arguments counting among its own arguments' homes; no
  reading is made with C++'s access control off. The same holds of a
  class an instance of a header's own template declares: it is declared with the instance, in
  the header's module. The class of such an instance, which no program writes, is named from
  its C++ spelling with every argument by its qualified name, the same in every reading that
  reaches it: `duo::Ref<duo::dc::Chan, false>` is `Ref_duo_dc_Chan_false` wherever it is
  declared, and a program writes it `Ref[duo_dc_Chan, False]`, the module having another `Chan`
  (`duo::ins::Chan`). The interface writes an instance as a program does wherever another
  module declares its class: in every signature it declares (a member's, a function's, a field's,
  a callable's), `static std::unique_ptr<Ag, Deleter> Make(int n);` of a header's class `Ag` is
  `static def Make(n: i32) -> own std_unique_ptr[Ag, Deleter]`, and a `std::vector<int>` is
  `std_vector[i32]`, so an `impl` of such a member restates its declaration as written
  ([W3010](../reference/diagnostics/w30-1.md#w3010)) in the form a program writes; the flat name
  stands only in the module that declares the class, and where no form can be written (a class
  nested in an instance). A class another module declares is written in every signature, and
  bound, by the name its home declares, as a program says it: `int count_at(tally::Counter *c)`
  of a header whose module houses `tally::Counter` is `def count_at(c: &Counter | None) -> i32`,
  and a `tally::Box<int>` it gives back is `-> own Box[i32]`, the template by its home's name too;
  only where two homes' classes of one name meet in one module is each written, and bound, by its
  qualified name (`tally_Counter`). A name made of a class's (an overload's by its parameters, an
  instance's by its arguments) is made of the name the class's home declares even there, so one
  function or instance has one name in every module that reads it. A module learns its homes' names when it binds what it houses,
  and is read once more where they differ from what it first wrote. [`neojac port`](port-cxx.md) writes such an instance as a
  program's Jac does (`low: own Tray[Grade] = trayed(Grade.Low);`, `sl.mark().get()`), and asks
  for its members what it asks for any class's: where an instance's template is a library's and
  an argument is a type of another module, the instance is read where the program's is, through a
  unit that reaches the template and every argument.

  <!-- example: not checked: needs the C modules tally and ledger, wired tally.tally ++> main { Box } and ledger.ledger ++> main { Kind, Ledger } -->
  ```jac
  with entry {
      lg: own Ledger = Ledger.make(7);
      kinded: own Box[Kind] = lg.kind();
      print(kinded.get().value);
  }
  ```

- **Classes or class templates of one name in two namespaces** (napi's `AccessorCallbackData` in
  `Napi` and in `Napi::details`) are each named by their qualified name, its parts joined by
  `_`: `tally::Pair<T>` is `tally_Pair[T]` and `tally::inner::Pair<T>` `tally_inner_Pair[T]`, as
  `tally::Mark` and `tally::inner::Mark` are `tally_Mark` and `tally_inner_Mark`. A wire names
  them so. A name only one class of the library has keeps its last part (`Box`). Classes a class
  declares count among them, whatever a program names: v8's `Context::Scope` is
  `v8_Context_Scope`, since `Isolate::Scope` is also a `Scope`, in a program that names only the
  first as in one that names both. If the ported file defines its own class of the same
  name, it keeps that name and imports the library class under an alias. For example,
  `Pin as gauge_Pin` leaves `Pin` for a class the file defines. Overloads keep their
  names from the library.
- **A function of a namespace whose name a class has** (Node's `node::Buffer::Data`, beside v8's
  class `Data`) is named by its qualified name too, `node_Buffer_Data`, since a module holds one
  thing under a name. The class may be the function's own module's or any library's its module
  reaches, and the function is named so in every reading, one that never names the class among
  them: a program writes one name for it, whatever else it uses.
- **An instance a library gives through a name of a class template's own** (napi's
  `ObjectWrap<T>::PropertyDescriptor`, which names `ClassPropertyDescriptor<T>`) is named by the
  instance it names, never by that name: `Keeper<T>::Weight`, a `Tag<T>`, is `Tag[T]`, and the
  library's own class `Weight` stays `Weight`.

### A Jac class deriving a C++ class

A Jac class may list a C++ class as its base, where C++ allows a class to be derived: it is
polymorphic, not `final`, and its destructor is public or protected. Its `init` makes the
object's C++ part with `super.init(args)`, C++'s `: Figure(4)`, as its first statement: the base's
constructor runs before the rest of `init`, as C++ runs a base's constructor before the derived
body. Where the base has several constructors a subclass may call, public or protected, each is
named as `make`'s overloads are, with `init` for `make`: `super.init_f64_f64(2.0, 3.0)`.

<!-- example: not checked: needs the C module whose figures.hpp declares Figure and described -->
```jac
obj Square(Figure) {
    has side: float;

    def init(side: float) {
        super.init(i32(4));
        self.side = side;
    }

    override def area -> float {
        return self.side * self.side;
    }
}

with entry {
    sq: own Square = Square(3.0);
    print(str(described(sq).c_str()), sq.sides());
}
```

```text
figure/4/9 4
```

`described` is C++, and calls `area`, which Jac overrides, and `name`, which `Figure` defines.

- **`super.init` is the first statement of `init`**, and stands nowhere else: after another
  statement, a second time, or in another method it is
  [E2335](../reference/diagnostics/e22-4.md#e2335). It runs the direct base's own constructor,
  so no other class's can be reached through it. Where `init` writes no `super.init`, or the
  class has no `init`, the base's constructor that takes no arguments makes the part, before
  `init`'s body runs (after the fields' defaults and before `postinit` where there is no
  `init`); where the base has none, that too is E2335.
- **The C++ part is a subclass of `C`** whose overrides call the Jac object’s method of
  the same name. A method the Jac class does not override, and
  `super.area()`, run C++'s own definition. A pure virtual method the Jac class does not
  override raises `NotImplementedError` when called.
- **Protected virtual methods are forwarded too.** A `protected` one, pure or with a
  definition of its own (napi's `AsyncWorker::Execute` and `OnOK`), is overridden as a public one
  is (`override def run`), and C++'s own calls of it reach the Jac method; `super.done(r)` runs
  C++'s definition. Jac has no `protected`: a program may call such a method on an object of a
  class that derives the C++ class, and on an object no Jac class derives it raises
  `RuntimeError`.
- **A subclass can call a protected nonvirtual method on its C++ base.** For a method
  such as `int count(int n) const`, `self.count(n)` selects the overload through the native
  subclass. Calling that method on a native object without a Jac subclass raises
  `RuntimeError`. This covers instance methods without a `&` or `&&` qualifier.
- **A private virtual method with a concrete implementation stays in C++.** For example,
  `obj Planned(Plan) {}` inherits `Plan.go()`, which still calls its private `step()`.
  A Jac method named `step` in this subclass is refused with E5133. A private pure
  virtual method can receive a Jac override.
- **The base must be polymorphic.** Jac can use a class with no virtual methods directly,
  and reports E5133 if an `obj` names it as its base. When a local header and a source
  file both import the same installed base, callbacks use the same class in both places.
- **The Jac object owns its C++ part**, which is deleted when the Jac object is dropped: a class
  whose destructor runs code makes the deriving class an owned value too, bound `own`.
- **The Jac class's `destroy` is its C++ part's destructor's body.** It runs once, when the part
  ends, before the base's destructor: where Jac drops the object, and where C++ deletes the part
  (`delete f` of the `Figure *` it was given). A C++ class with a member named `destroy` cannot
  be derived, and its interface says why (E5133).
- **A call that reaches the C++ part after it has ended**, or before it was made (a base
  member, or the object given to C++), raises `RuntimeError`: "the C++ Figure part of this object
  was never made, or has ended". What is the Jac object's own, its fields and the methods it
  defines, still answers.
- **A virtual method takes** numbers, C strings, pointers, enums, C records by value and classes
  (given to Jac borrowed), and gives nothing, a number, a pointer, an enum, a C record by value,
  a class by value, or a pointer or
  a reference to a class, which gives C++ the address of the object the Jac method gives (the
  null pointer for `None`) and owns nothing, as in the C++. A character pointer result keeps
  its address too. For example, an override of `virtual const char *name() const` returns
  `ptr[i8]`, whose bytes must stay alive for as long as C++ uses them. An enum
  crosses as it crosses the other way: its integer, made the interface's open enum on the Jac
  side (`Grade(p)`), and given back by its value (`.value`). A class given back by value is
  moved into C++'s result once (copied where the class has no move constructor), and the Jac
  side's object then ends, as C++ moves a result it does not construct in place; one the Jac
  method does not own (a handle C++ gave it) is copied into the result, and the object stays its
  owner's. The method's result is taken by an `own` binding, so one that gives back a place it
  does not make (a field, `self`) is E1637; give back a copy (`self.__copy__()`), as C++'s
  `return *this;` copies. A class with any other virtual method, or whose virtual method gives
  back a class that can be neither moved nor copied, cannot be derived, and its interface says
  why (E5133).

**A class template made with the deriving class**, C++'s CRTP, is a base too:
`obj Heavy(Counted[Heavy])` is `Counted<H>`, where `H` is Heavy's C++ part, a C++ class that
a module of the instance's own declares: neojac makes that module, with its C++, from the
template's headers, and it is built with Heavy's module. Its members are Heavy's methods of number and `bool` types, each
calling the Jac method, so what the template calls on `T` reaches Jac, and its overrides of
`Counted`'s virtual methods call Heavy's. As a base, only an instance whose arguments name
the deriving class itself, besides number types, is made; a Jac class deriving any other
instance, or a class template a C++ source rather than a header defines, is refused by name. A
program whose C++ instances do not compile (a Jac method's types disagree with the template's
virtual of that name) is E5200.

<!-- example: not checked: needs the C module whose figures.hpp declares Counted -->
```jac
obj Heavy(Counted[Heavy]) {
    has w: int = 5;

    def init(w: int) {
        super.init();
        self.w = w;
    }

    def weight -> int {
        return self.w;
    }

    override def unit -> i32 {
        return i32(3);
    }
}

with entry {
    hv: own Heavy = Heavy(7);
    print(hv.tally(i32(2)), hv.unit());
}
```

```text
13 3
```

#### C++ making the Jac object

A class template a header library declares may make the class it is made with, as a library that
keeps its users' objects does: `Keeper<T>::make(seed)` runs `new T(seed)`. A Jac class deriving
it, `obj Kid(Keeper[Kid])`, is then made by C++ too: `new T(seed)` makes the Jac object, running
its `init` with those arguments, and its `super.init` takes the C++ part C++ is making. `init`'s
parameters are C++'s constructor's: numbers, `ptr` and C++ classes taken by `&`, as
`def init(w: &Weight)` takes the `Weight` C++'s `new T(w)` lends it. Since C++ constructs the base
before any of `init` runs, each argument of `super.init` is one of `init`'s parameters, passed as
it is, once. A parameter C++ cannot give (a `str`), or another argument, is
[E2336](../reference/diagnostics/e22-4.md#e2336) where `init` declares it.

- **`T *` and `T &` are the Jac object itself.** A member of the base that gives `T *`
  (`static T *last()`) gives the object C++ holds, or `None` for a null pointer, typed as the
  class deriving the instance: `Keeper[Kid].last()` and `Kid.last()` are a `Kid | None`. Called
  through a class deriving `Kid` (`Grandkid.last()`) it is a `Kid | None` too, as C++'s
  `Keeper<Kid>::last()` gives a `Kid *` whoever calls it; the object it gives may be a `Grandkid`.
  A member that takes `const T &` takes the object, of `Kid` or of any class deriving it. A `T` by
  value is not bound.
- **An object C++ made is C++'s until C++ deletes it** (`delete` in `Keeper<T>::end()`): the
  delete runs its `destroy`, ends its C++ part and lets the Jac object go. An object Jac made
  ends where its owner drops it, as any other.
- **An object the program makes for C++ to keep** is lent to C as any Jac object is
  ([Pointers](pointers-and-native-memory.md)): `k: Kid = held[Kid](hold(Kid(4)));` is held until
  `release(held_at(k));`, which is how a port writes C++'s `new Kid(4)` and its `delete k`. Given
  where the base is taken (`base: Keeper[Kid] = k;`), it is the object itself.

<!-- example: not checked: needs the C module whose tally.h declares Keeper -->
```jac
glob gone: list[str] = [];

obj Kid(Keeper[Kid]) {
    has seed: int = 0,
        seen: bool = False;

    def init(seed: i32) {
        super.init(seed);
        self.seed = int(seed);
        self.seen = Kid.last() is self;
    }

    override def step -> i32 {
        return i32(self.seed * 10);
    }

    def destroy {
        gone.append(f"kid {self.seed}");
    }
}

with entry {
    made = Kid.make(i32(3));
    k = Kid.last();
    print(made, k is not None and k.seen, Kid.run(i32(2)), Kid.end(), Kid.run(i32(2)), gone);
}
```

```text
33 True 60 True -1 ['kid 3']
```

`make`, `run` and `end` are C++: `make` gives what its object's `step()`, Jac's override, gives
plus the seed, and `run` is `-1` once `end` has deleted the object.

A Jac class with no `init` of its own is made by C++ too, `new T()` running its base's default
constructor.

**Not done.** These parts of a Jac class deriving a C++ class are not built yet:

- a static of the object's class given by its address;
- C++ making the object for a class template a C++ source module's header declares, rather than a
  header library: such an instance is made in `libcxx`'s unit, and has no constructor for `init`
  yet.

### A Jac function C++ calls back

A C++ library that keeps a function and calls it later takes a pointer to a function of C++
types: `void on_bump(int (*f)(Counter &, int))`, or a free function that calls the one it is
given, `int with_counter(int (*f)(Counter &, int), int start)`. A Jac function is given there by
its name, or as a lambda that captures nothing, as a C callback is
([Callbacks](c-libraries.md#callbacks)), and C++ calls it through a function the interface writes
for that pointer type and that Jac function.

When a constructor forwards its arguments, the template argument records what C++ deduced.
For example, `std::thread worker(increment, arg)` with `void increment(void *)` and a local
`void *arg` becomes `std_thread.make[&c_function[[ptr], None], &mut ptr](increment, addressof(arg))`.
The constructor takes the function by reference. A function, a pointer and a wrapper
have distinct template arguments.

| C++ | Jac template argument |
|---|---|
| `void(void *)` | `c_function[[ptr], None]` |
| `void (*)(void *)` | `Callable[[ptr], None] \| None` |
| `std::function<void(void *)>` | `Callable[[ptr], None]` |
| `bool (*)(const int &, const int &)` | `Callable[[&i32, &i32], bool] \| None` |

A template argument preserves each parameter's C++ reference type. In the comparator above
`&i32` means `const int &`, and `&mut i32` would mean `int &`. These references describe the
native signature. Jac functions still take scalar parameters by value.


- **The parameter is the pointer's Jac form**, `Callable[[Counter, i32], i32]` for the member
  above, and the function given must have exactly that signature. A class the pointer takes,
  by reference or by value, is the library's class in the Jac signature
  (`def bump_by(c: Counter, step: i32) -> i32`): one taken by reference is the object C++ holds,
  lent to the call, so what the function does to it C++ sees; one taken by value is a copy the
  function owns. A class the function gives back by value is given to C++ as a copy; a pointer
  or a reference to a class it gives back gives C++ the address of the object, and the null
  pointer for `None`, owning nothing.
- **A record's field of that pointer type is the same pointer**, one word in the record, whatever
  its function takes: `struct Hook { int version; int (*run)(Ticket ticket); };` is laid out,
  its field `run: Callable[[Ticket], i32] | None`. A def given there by its name, where the
  record is made (`Hook(version=6, run=ticket_run)`, at a module's top level as in a function),
  or stored to the field (`h.run = ticket_run`), is given as the parameter's is: through the
  function the interface writes for that pointer type and that def, or, for a function a header
  declares, as that function. A lambda there is refused; the field is compared with `None`
  (`hook.run is not None`). Calling the field from Jac is not yet supported, and neither is
  reading it but to compare it with `None` (`later = hook.run`, which a call could then be made
  through): each is [E5090](../reference/diagnostics/e50.md#e5090), naming the field and its C++
  type, since its function takes or gives what C++ passes otherwise than C. C++ calls it
  (`linked(hook)`).
- **A def or a static method, given by its name, or a lambda that captures nothing**: a def of
  the calling module (`bump_by`), a def another module gives (`jhelp_bump`), a static method by
  its class (`Bumper.by_ten`), or a lambda written where it is given
  (`with_counter(lambda (c: Counter, step: i32) -> i32 { return c.bump(step); }, i32(2))`). A
  lambda that captures a variable of the function around it, a bound method, a function with
  captures, or a def or a lambda of another signature is
  [E1639](../reference/diagnostics/e16.md#e1639): a library that takes those takes a
  `std::function` ([below](#a-callable-c-keeps-in-a-stdfunction)).
- **Forwarding a native address** preserves the function pointer C++ gave Jac.
  In a Jac implementation of `void Relay::store(int (*fn)(int))`, the parameter is
  `fn: Callable[[i32], i32] | None`. Assigning `self.saved = Callable[[i32], i32](fn)`
  or calling `self.keep(Callable[[i32], i32](fn))` gives the C++ field or member the same
  address. C++ can compare it with the original function pointer and call it after `store`
  returns. A null pointer stays null.
- **A callback taking a C++ class by reference** can also enter a Jac definition.
  A parameter `int (*fn)(const Relay&)` becomes `fn: Callable[[&Relay], i32] | None`.
  Calling `fn(v)` gives the callback the C++ object `v` refers to. Forwarding
  `Callable[[&Relay], i32](fn)` to another member passes the original native address.
  This applies to class references and pointers with a scalar or void result.
- **A function a header declares is given as that C++ function**: a function or a static member
  of a header, whether C++ defines it or a Jac module of the C module does
  ([below](#a-member-of-a-c-class-a-jac-module-defines)), given by its name (`Tag.named`,
  `tagged`), is given as the function the header names, so a pointer C++ keeps or compares is
  that function (`f == &Tag::named` holds in the C++ that is given it). An instance of a function
  template or of a static member template is given so too, named with its template arguments and
  not called: with `template <class Wrap> static void Finish(Slot *s)` in `Stream`, `apply(slot,
  Stream.Finish[Twice])` gives C++'s `&Stream::Finish<Twice>`, and with `template <class Wrap>
  void finish(Slot *s)`, `apply(slot, finish[Twice])` gives `&finish<Twice>`. Only a function no
  header declares, a def of the program or a lambda, is given as a function the interface writes
  for it,
  which calls it. A header's function whose C++ type is the pointer's exactly is given whatever
  its parameters read as in Jac: a C library's `int cpool_fill(cpool_slot_t *slot, const char
  *name, cpool_done cb)`, whose `name` a Jac call may give a `str`, is given where C++ takes an
  `int (*)(cpool_slot_t *, const char *, cpool_done)`.
- **An exception the function raises unwinds C++'s frames** as a C++ exception, running their
  destructors, and is raised again in the Jac code that called the outer C++ function, as the
  same object (`e is` what was raised). Where the module's C++ is built without exceptions
  (`-fno-exceptions` in its `cxxflags`), nothing can unwind it: the program ends where the
  function raises, printing the function and the pointer's C++ type (`the Jac function
  jmain.bump_refused raised an exception through the C++ pointer to a function int
  (*)(tally::Counter &, int), in C++ built without exceptions`) and the exception's traceback.
- **A Jac callback passed to a `std::thread` constructor runs on its worker.** The constructor
  brings in the Jac thread runtime. The worker enters Jac with its own runtime state.
  Joining marks the caller as waiting so collection can proceed. An exception that
  escapes the worker ends the program and prints the exception and its traceback.
- **A C++ wrapper that waits for another thread also marks the caller as waiting.** The interface
  follows direct calls through the definitions Clang can see, including recursive calls. For
  example, a method that calls a helper that waits on a `std::condition_variable` lets a Jac
  worker signal it. Clang also follows calls to destructors of automatic variables,
  members and bases. Destroying a `std::jthread`, a
  `std::future` or a `std::shared_future` can wait for a worker too. For a `std::unique_ptr`
  with its default deleter, destruction, reset and assignment all follow the destructor
  of the object being deleted. A wait inside an
  uncalled lambda or a discarded `if constexpr` branch does not count. When the wait
  is behind a function pointer or in a separately compiled
  definition the header does not expose, use [`wait flow`](../language/async.md#tasks-flow-and-wait)
  at the call from Jac.
- **A task passed to LLVM's `ThreadPoolInterface::async` can enter Jac on a pool worker.**
  The binding follows the inherited method on `StdThreadPool`, including the overload
  that takes a task group before the task. A submission may return while the task still
  runs. Keep the task's inputs alive through completion. Before reading the results,
  call the pool's zero-argument `wait()`. If C++ also declares a group overload, the
  Jac binding may name the all-jobs method `wait_()`. Clang identifies the override
  that joins the whole pool. Waiting for a single group leaves other jobs running.
- **An owned pool can join a worker that borrows its receiver.** For example, a Jac
  object can declare `has n: i32 = 42, pool: own StdThreadPool = StdThreadPool();`
  and end a parameterless method with
  `self.pool.async[Callable[[], None]](lambda { result = self.n; });`. A caller can
  construct a fresh owner with `work: own Work = Work();` and call the method directly.
  The call consumes the right to use `work` (E1301). The caller still destroys it on
  exit, including an exceptional exit. Its last field is destroyed first, so the pool
  joins before the worker loses access to `n`.
  This form requires a sole owner and a final pool field. The worker can capture
  `self` alone to copy scalar fields. The field may also own a standard `unique_ptr` with
  its default deleter, filled by `std::make_unique`. Leaving the pool aliased, passing
  a bound method or letting `self` escape the task prevents this proof (E1306).
  To use the receiver again inside the method, call `wait()` on that pool immediately
  after submitting the task.

  A worker can also capture just a view of a fresh job. Declare
  `jobs: own list[own Job | None] = []` before the pool. In the method, construct
  `item: own Job | None = Job();`, borrow `view: &Job | None = &item;` and move
  the job into the list with `self.jobs.append(take(item));`. The final call can
  then be `self.pool.async[Callable[[], None]](lambda { result = view.value; });`.
  The handoff must be unconditional. The worker can copy a scalar field. The
  method cannot share the job, view or list with anyone else. The caller gives
  up access to the receiver until its pool has joined at scope exit.

  A task can call a receiver method with the job view, as in
  `lambda { self.count(view); }`. The method can add a job's integer
  field to an atomic counter with `fetch_add`. For an ordinary integer
  counter, it can hold a `std_lock_guard[std_mutex]` on a mutex the
  receiver owns. Declare the guard at the beginning of the block and
  update the counter in that block. For example, the worker can add
  `job.value` to a total or increment a completion count with `done += 1`.
  A guard used to protect the list append must leave scope before the task starts. A guard cannot
  authorize clearing the list or sharing the job. The compiler still
  checks that the pool joins before the receiver releases its fields.

  A worker can compute the number it adds or the index of a result
  slot. For example, `total.fetch_add(scaled(job.value, 2))` can call a
  translated helper that does arithmetic. The compiler checks the
  expression and every helper it reaches. The computation can read scalar
  job fields. A read from the receiver, access to mutable global state,
  or a call to a native function with unknown effects prevents the proof.

  A worker can wake waiters with `notify_one()` or `notify_all()` on a
  `std::condition_variable` or `std::condition_variable_any` the receiver
  owns. It can do so after releasing the guard. The notification alone
  does not tell the caller that the task has finished.

  Within the guard a worker can assign a literal such as `"done"` to a
  `std::string` the job owns. A pointer to shared storage needs a separate
  lifetime and synchronization check. A worker can also copy a string into a result slot,
  as in C++ `object[job.index] = job.path;`. The receiver owns the
  `std::vector<std::string>`, constructed with its count and the standard
  allocator. The job owns the string and supplies the integer index.
  The caller must keep the index in range, as for C++ `operator[]`.
  A separate alias to the storage or a write after the guard ends
  prevents this proof.

  The receiver's destructor runs before its fields are destroyed. It
  can use a separate scalar field, such as an integer file descriptor
  passed by value to a C cleanup function. The compiler checks that it
  leaves the worker's fields, the pool and the list of jobs alone. A
  receiver alias or a call that can expose those fields prevents this
  proof (E1306).

  A branch can call that same verified method directly and return before
  submitting a task. When the pool is created on demand, the caller can
  check its owning pointer before waiting. For example,
  `if self.pool.op_to_bool() { self.pool.op_arrow().wait(); }` immediately
  after `self.submit(take(item));` joins the pool on the path that needs it.
  Checking a different pointer leaves the call unverified (E1306).

  A pool created with `std::make_unique` can receive a configuration
  such as `llvm::hardware_concurrency(4)`. Clang checks which constructor
  the forwarded arguments select. Each argument must match a parameter
  of the same type by value. Arithmetic and enum values qualify, as do
  trivially copyable aggregate records without bases that contain only
  such values. A reference parameter or a pointer inside the configuration
  prevents the compiler from proving that the pool is independent (E1306).
- **A loop ported as a batch on LLVM's `StdThreadPool` borrows its callback until the pool
  joins.** In a C++ source compiled without exceptions, the loop must follow construction of
  the local pool, submit one task per item, and end at `pool.wait()` or the end of the block.
  Each task receives a copy of its plain `SmallVector` item at submission or works on its
  own element of a vector of objects. The pool still schedules the tasks. The submitting
  thread leaves the set of active Jac threads while waiting for the workers. A callback that would keep a
  borrow after the call is refused.
- **Other C++ callbacks in a program run on the thread that called into C++.** A library
  that calls the function from a thread of its own ends the program there, printing the
  function and the rule the call breaks, for example `neojac: the Jac function bump_by was
  called from C++ on a thread other than the one that started the program, while the program
  runs Jac on that one thread alone`, or, where the program has started threads of its own, `on
  a thread whose state the Jac runtime never set up`.
- **Host threads enter Jac through the extension or addon's C entry points.**
  Each calling thread gets its own Jac runtime state. Calls may overlap, including
  calls from Node's main thread and a worker. Access Python objects under the GIL
  and use Node handles only in their owning isolate. Those host rules still apply
  inside callbacks. A standalone program still checks for unregistered C++ threads
  as described above.

<!-- example: not checked: needs the C++ header library whose Hooks keeps a function pointer -->
```jac
def bump_by(c: Counter, step: i32) -> i32 {
    return c.bump(step * i32(2));
}

def remade_by(c: Counter, step: i32) -> Counter {
    c.bump(step);
    return Counter.make(c.value() * i32(10));
}

def bump_refused(c: Counter, step: i32) -> i32 {
    raise ValueError(f"no bump by {step}");
}

with entry {
    h = Hooks.make(i32(1));
    before = h.bumped(i32(3));
    h.on_bump(bump_by);
    h.on_made(remade_by);
    print(before, h.bumped(i32(3)), h.value(), h.remade(i32(2), i32(5)));
    h.on_bump(bump_refused);
    try {
        h.bumped(i32(4));
    } except ValueError as e {
        print(e, h.value());
    }
}
```

```text
-1 7 7 70
no bump by 4 7
```

`Hooks` keeps the counter it was made with, calls the kept `bump` with it by reference and `made`
with a `Counter` by value, and gives `-1` while it keeps none.

A static method is given by its class, and a free function of the library takes a Jac function as
a member does:

<!-- example: not checked: needs the C++ header library whose Hooks keeps a function pointer -->
```jac
obj Bumper {
    static def by_ten(c: Counter, step: i32) -> i32 {
        return c.bump(step * i32(10));
    }
}

with entry {
    h = Hooks.make(i32(1));
    h.on_bump(Bumper.by_ten);
    print(h.bumped(i32(2)), with_counter(bump_by, i32(5)));
}
```

```text
21 9
```

`with_counter` makes a `Counter` of its second argument and calls the function with it and 2.

**A member template that takes a callable** (`template <typename Hook> int bump_with(Hook hook,
int by)`), whose template argument C++ deduces from the function given, as napi's `Function::New`
takes one, is called by the template's own name with a def or a static method, and no type
arguments: `h.bump_with(bump_by, i32(2))`, `Hooks.run(Bumper.by_ten, i32(5))` for a static
template. The program's build makes the instance for the C++ type of the function given, one for
each function. An instance named by its type arguments takes a function for a parameter that
points to one in the same way, a lambda that captures nothing among them:
`h.SetWeak[Obj](o, lambda (data: &Info[Obj]) { seen(data); }, 3)`, as V8's
`PersistentBase<T>::SetWeak<P>(P *, WeakCallbackInfo<P>::Callback, WeakCallbackType)` is called.
So where the template takes a pointer to its parameter (`template <typename F>
static Fast Make(F *func)`, as V8's `CFunction::Make` does), and `F` is the function's type:
`Fast.Make(doubled)`. A function with a parameter or a result that is no C++ type, or one the
template's definition does not compile for, is
[E1641](../reference/diagnostics/e16.md#e1641).

<!-- example: not checked: needs the C++ header library whose Hooks has the member templates run and bump_with -->
```jac
with entry {
    h = Hooks.make(i32(1));
    print(Hooks.run(bump_by, i32(5)), h.bump_with(bump_by, i32(2)));
}
```

```text
1111 5
```

`Hooks::run(cb, start)` makes a `Counter` of `start` and gives `cb(c, 3) * 100 + c.value()`, and
`bump_with` calls the hook with the counter the `Hooks` keeps.
A library's registration has that shape: node-addon-api's `NODE_API_MODULE(name, InitAll)` is a
call of its `RegisterModule(env, exports, InitAll)`, given the module's own function, and
[`neojac port`](../toolchain/port.md) writes the addon's Node-API entry points over that call, with
the ported `InitAll` given by its name.

- **Where C++ calls the function with an rvalue of a copyable class** (`fin(Counter(start), 4)`,
  as napi's `Buffer<T>::NewOrCopy` calls its finalizer with `Env(env)`), the instance takes the
  class by value, and the def's `c: Counter` is the callback's own copy for the length of the
  call. Where the instance by reference compiles too, it is the one taken.
- **Two patterns of one name that differ only in parameters a template argument makes**
  (`template <typename Hook> int on_done(Hook)` and `template <typename Hook, typename Arg> int
  on_done(Hook, Arg *)`, as napi's `AddCleanupHook(hook)` and `AddCleanupHook(hook, arg)`) are
  named apart by those parameters' pieces: the first keeps `on_done`, the second is
  `on_done_T0_ptr_T1`. Only names that would collide change.
- **A `T *` the function given does not deduce is `void` where the argument is a Jac `ptr`**:
  `h.on_done_T0_ptr_T1(noted, p)` with `p = hold(note)` makes `on_done` over `void *`, and the def
  takes a `ptr` (`def noted(p: ptr)`), which `held[Note](p)` reads back
  ([Pointers](pointers-and-native-memory.md)).
- **A `T *` that points to a class or a C record is written in brackets**: with `template
  <typename T, typename OnClose> void CloseHandle(T *handle, OnClose callback)`, as Node's
  `Environment::CloseHandle` is, a call that gives a `ptr[Handle]` and a function is
  `env.CloseHandle[Handle](h, Timer.closed)`. The brackets hold the template arguments the function
  given does not make, in the template's order, and the function's own is still the one C++
  deduces from it. A call with no brackets is the instance over `void *`.
- **A header's function given to a template makes the instance of its own C++ type**: with
  `template <typename LibFunction, typename... Args> int Dispatch(LibFunction fn, Args... args)`,
  as Node's `ReqWrap<T>::Dispatch` is, and a C library's `int cpool_fill(cpool_slot_t *slot, const
  char *name, unsigned long n, unsigned int flags, cpool_done cb)`, the call is
  `req.Dispatch[ptr[i8], u64, u32](cpool_fill, name, 4, 1, Filler.done)`. `LibFunction` is
  `cpool_fill`'s type as C++ declares it, and C++ is given `cpool_fill` itself. The brackets hold
  the pack's types that no function makes, in the pack's order; a function in the pack
  (`Filler.done`) makes its own. A lambda that captures nothing, given in a function's place,
  makes its own too, by the types it writes: `req.Dispatch[ptr[i8], u64, u32](cpool_fill, name, 4,
  1, lambda (slot: ptr[cpool_slot_s], status: i32) { seen(slot, status); })` is the instance over
  `void (*)(cpool_slot_s *, int)`. Each parameter of such a lambda is written with its type.
- **The file's own object crosses such a `T *` as itself**: given `held_at(note)`, the address C
  holds a `Note` at while `hold(note)` is in force, `h.on_done_T0_ptr_T1(note_kept, held_at(note))`
  takes a hook that takes the `Note` (`def note_kept(note: Note)`), and C++ gives it the object.
  The instance is still the one over `void *`: a template that needs the class complete (one
  that copies `*arg`) has no instance for a Jac class, and giving it one is
  [E1641](../reference/diagnostics/e16.md#e1641).

<!-- example: not checked: needs the C++ header library whose Hooks has the member templates on_done and finish -->
```jac
obj Note {
    has n: int = 0;
}

def noted(p: ptr) {
    held[Note](p).n += 5;
}

def note_kept(note: Note) {
    note.n += 7;
}

def nothing_noted {
    print("hook of no arguments");
}

def fin(c: Counter, k: i32) -> i32 {
    return c.value() + k;
}

with entry {
    h = Hooks.make(i32(1));
    note = Note();
    p = hold(note);
    print(h.on_done(nothing_noted), h.on_done_T0_ptr_T1(noted, p), note.n);
    h.on_done_T0_ptr_T1(note_kept, held_at(note));
    print(note.n);
    release(p);
    print(Hooks.finish(fin, i32(3)));
}
```

```text
hook of no arguments
1 2 5
12
700
```

`on_done` calls the hook with no argument or with the one it is given, and gives `1` or `2`;
`Hooks::finish(fin, start)` gives `fin(Counter(start), 4) * 100`.

### A callable C++ keeps in a `std::function`

A library that takes a `std::function<R(A...)>` may keep it past the call, as Node's
`SetProcessExitHandler` keeps its handler: the parameter is `Callable[[A, ...], R]`, and takes any
Jac callable, a closure, a lambda, a bound method or a def. What crosses is the callable held by
[`hold`](pointers-and-native-memory.md#a-callable-c-keeps): the `std::function` made of it holds
one reference to it, each copy the library makes holds one more, and each copy destroyed gives
its one back. So a closure, and what it captured, stays while the library keeps any copy of it,
though nothing in Jac names it, and ends when the last is destroyed, once.

- **A callback can lend a pointer into its storage.** For example, a C++
  lambda can resize a captured string and return `text->data()`. When porting
  that lambda with its caller, the generated signature on x86-64 is
  `Callable[[u64], &ptr[i8]]` for a `size_t` argument and a signed `char`.
  Finish using the pointer before the next resize can invalidate it.

- **The library keeps what it is given, so what it is given may not borrow.** A closure that
  captures an `own` local or a `&` parameter, or a `&Callable` parameter given on, would be
  called after what it borrows has ended: it is
  [E1306](../reference/diagnostics/e13-1.md#e1306), as given to `hold`. A closure over managed
  values, which it holds, and a def are given. A bound method is given as any callable is, and
  the object it is bound to, with its fields, stays while the library keeps a copy:
  `keeper.keep(Kept(s=s.copy()).call)`; `neojac port` writes a C++ lambda that owns what it
  captures as such an object ([Porting C++](port-cxx.md)); a lambda held in a local is the
  object, an owned local that ends where its block ends, and the local given on by its name is
  the copy C++ makes of the closure, made field by field, and its bound method, while the local
  stays the caller's; given as `std::move(f)`, it is the local's bound method
  (`keeper.keep(f.call)`), which moves the object to what keeps it. `this` captured beside what
  the lambda owns, in a member of a class port writes as an `obj`, is a field of the closure, the
  object's handle. A capture that makes a variable of its own (`[q = std::move(p)]`,
  `[c = tally::Copied(k)]`) is a field made by what C++ initializes it with
  (`Pocket.make_move(p)`, the move constructor's binding, `p` left as C++ leaves it). A capture
  of an object by reference beside what the lambda owns is a borrow field, `&mut` where the body
  changes the object and `&` where it only reads it; such a closure is a view, held by a local
  that is not `own`, unless it owns an object whose class has a destructor: then its local is
  `own`, and it ends where its block ends, as C++'s closure does. A number or a pointer it
  captures by reference is the local's address, a `ptr[T]` field, and the body reads and writes
  it through that address. So is an object of a class port writes as a `struct`, plain data: the
  field is its local's address, and the body changes the local through it. A struct that holds
  what is no C plain data (a handle of an object, a library's object) is refused there, since
  Jac takes no address of it.
- Its arguments and its result are the library's types as the interface gives them anywhere: a
  class by reference is the object C++ holds, lent to the call, as for a pointer to a function
  ([above](#a-jac-function-c-calls-back)).
- A parameter C++ defaults to `nullptr` or to an empty function is `Callable[[A, ...], R] | None =
  None`: left out, or given `None`, the library gets an empty `std::function`.
- An exception the callable raises crosses C++ as one through a pointer to a function does.
- **A template whose type parameter C++ deduces from the callable it is given** (`template
  <class Fn> void later(Fn &&cb)`, as Node's `SetImmediate` and `OnScopeLeave` are) is called at
  the instance whose argument is the callable's type, written as any type argument is:
  `s.later[Callable[[i32], None]](lambda (k: i32) -> None { say(k); })` is
  `later<std::function<void(int32_t)>>`, the `std::function` the callable crosses as, made in
  the asking module's unit as every instance is. Two signatures are two instances. A parameter
  that is a class or None (`Callable[[Environment | None], None]`, as Node's `SetImmediate`
  gives its callbacks an `Environment *`) is a pointer to the class in the instance,
  `std::function<void(Environment *)>`; a number or None there names no instance. A class the
  callable takes by reference is written as the reference it is: `Callable[[&mut Counter, i32],
  i32]` is `std::function<int(Counter &, int)>`, `&Counter` there `const Counter &`, and
  `Counter` the class by value, of which C++ gives the callable a copy; the three are three
  instances. A parameter of the template that has a default keeps it in the instance:
  `env.SetImmediate[Callable[[Environment | None], None]](cb)` leaves `flags` to C++'s
  `kRefed`. What may be
  given, and what the instance may do with it, is said by its parameter's type, read from the
  instance's body. Where every use of the callable is a call of it, or its giving on by
  reference, forwarded or by value to a function whose body is seen and that does the same (to
  a depth of four calls; the copy C++ makes for a call by value ends with that call), the
  instance only lends it, and the parameter is `&Callable[[A, ...], R]`
  (`std::find_if`, `std::count_if`, a template that calls what it is given), which takes any
  callable, a closure that borrows among them, as a `&Callable` parameter of Jac's does. Where
  it is moved or copied into the object the instance returns and nowhere else, and that object's
  class is an instance at the same `std::function`, the parameter is `Callable[[A, ...], R]`:
  the object keeps it, the `std::function` holding the Jac callable for as long as the object
  lives, and the result holds what the callable holds, so a closure that borrows may be given
  there, and the value the call gives borrows what the closure borrows (`OnScopeLeave`).
  Anywhere else (stored past the call, captured, given to a function whose body is not seen, as
  `std::call_once` gives its callable, or copied into a temporary bound to a reference), and
  wherever the reading cannot tell, it is `Callable[[A, ...], R]`, which the library may keep,
  so a closure that borrows is E1306 there. The C++ side is the same in all three: the
  shim makes the `std::function` from the Jac callable for the call. `neojac port` writes a C++
  call that gives a lambda to a member template, or to a function template, as this call, at the
  lambda's Jac type: `std_find_if[std_vector_iterator[i32], Callable[[i32], bool]](v.begin(),
  v.end(), lambda (x: i32) -> bool { return x > base; })`. A class template of a library whose
  argument is a `std::function` (Node's `OnScopeLeaveImpl<std::function<void()>>`, which
  `OnScopeLeave` returns holding the callable it is given) is read: its instance is named at the
  callable's Jac type, `OnScopeLeaveImpl[Callable[[], None]]`, and holds what the callable
  holds, so the value `OnScopeLeave[Callable[[], None]](...)` gives borrows what the closure it
  keeps borrows: a local that owns it ends where its block ends, and what the closure borrows
  may not be moved or deleted before then
  ([E1304](../reference/diagnostics/e13-1.md#e1304)).
- A standard container can name a callback with the same Jac type. For example,
  `std::unordered_map<int, std::function<int(int)>>` becomes
  `std_unordered_map[i32, Callable[[i32], i32]]`. Iterating this map lets a ported method
  test and call the stored target in place. A mutable callback retains its state between
  calls. A callback taking an object by value uses the header that defines the object.
  For `handlers[key] = f;` the port checks the exact specialization of the native
  parameter `f`. It lends that parameter to the assignment, which copies its target once,
  including any state it holds. Assigning an empty callback clears the entry.
- A member returning a `std::function` by value or taking one by non-const reference to fill
  is unbound. [E5133](../reference/diagnostics/e51.md#e5133) identifies the unsupported member.
- A class that holds a `std::function<int(int)> on_step` exposes a method named `on_step`.
  Calling `t.on_step(v)` invokes the target stored in the C++ object. In a ported method,
  `if (on_step)` and `on_step == nullptr` test that same field without copying the target.
  A local copy such as `auto saved = on_step;` keeps its own native target until the end of
  its scope when the local is used only for direct calls. Clang checks every use, including
  captures. Port refuses a copy whose lifetime or use it cannot preserve.
- When C++ passes a `const std::function<int()>&` to a ported method, the implementation
  borrows the original callable for that invocation. Calling it changes the original target
  if the target is stateful. Assigning that parameter to a field of the same class and
  specialization copies the target at the assignment. Assigning `nullptr` clears the field.

<!-- example: not checked: needs the C++ header library whose Later keeps a std::function -->
```jac
obj Kept {
    has n: i32 = i32(0);

    def __del__ {
        print("freed the closure, at", self.n);
    }
}

def kept_closure(l: &mut Later) {
    k = Kept(n=i32(5));
    l.keep(
        lambda (c: Counter, step: i32) -> i32 {
            k.n += step;
            return c.bump(k.n);
        },
    );
}

with entry {
    l: own Later = Later();
    kept_closure(&mut l);
    print(l.run(i32(10)), l.copied(i32(10)));
    l.set(i32(2), bump_by);
    print(l.run(i32(1)));
    l.set(i32(3));
    print(l.run(i32(1)));
}
```

```text
16 17
freed the closure, at 7
5
-1
```

`Later::keep` keeps the function, `run(x)` calls it with a `Counter` of `x` and the step `set`
gave (1 at first), and `copied(x)` calls a copy it makes and destroys. `set(k, f = nullptr)`
replaces the function, and with it the closure's last reference goes.

### A Jac method C++ calls through a pointer to a member function

A class template the Jac class derives may take a pointer to a member function of its argument,
`int (T::*m)(int)`, as a library's table of an object's methods takes them. A method of the Jac
class is given there by its class, `Drop.plus_size`, and C++ calls it on the object it has, the
Jac object, through a function the interface writes for that method. A list of entries C++ takes
in braces may hold them too.

- **The method's parameters and result are the pointer's**, with the object first: for
  `int (T::*m)(int)`, a method `def plus_size(x: i32) -> i32`, whose type by its class is
  `Callable[[Drop, i32], i32]`.
- **Only a method of the class, given by its class**: a lambda, a bound method (`Drop().plus_size`,
  one object's) or a method of another signature is
  [E1623](../reference/diagnostics/e16.md#e1623).

<!-- example: not checked: needs the C++ header library whose Pool takes pointers to T's member functions -->
```jac
obj Drop(Pool[Drop]) {
    override def size -> i32 {
        return i32(6);
    }

    def twice(x: i32) -> i32 {
        return x * i32(2);
    }

    def plus_size(x: i32) -> i32 {
        return x + self.size();
    }
}

with entry {
    print(
        Drop.call(Drop.plus_size, i32(5)),
        Drop.table([Drop.slot("twice", Drop.twice), Drop.slot("plus", Drop.plus_size)], i32(5)),
    );
}
```

```text
11 219
```

`Pool<T>::call(m, x)` makes a `T` and gives `(t->*m)(x)`; `slot` keeps a name and a method, and
`table` runs each on one `T`, adding ten times its result and its name's length.

### C++ values whose destructor runs code

A C++ class whose destructor is not trivial (`std::string`, `std::vector`, a class of the module
that frees what it holds) is a scoped [owned value](../language/ownership.md): a local declared
`own` holds it as its one owner, and the C++ object is destroyed where that owner's scope ends, as
C++ destroys it. A local or a field with no ownership annotation is a managed place: it holds one
counted, and destroys it when its last reference goes, or where a `T | None` field is given
`None`. An `own` binding takes
one only from where it is made, not from a managed place (E1637). A Jac class deriving such a
class is one too.

A function returning a managed value such as `-> std_string` can return a fresh
constructor result directly or through a managed local. The caller can use it
after the function returns. A branch that takes an owned field from a borrowed
object is rejected, even when the other branch creates a fresh value. A function
returning a borrow cannot return a temporary.

If a class restricts dynamic allocation, an automatic object can still live in the calling
function’s stack frame. For a local such as `Scope guard(k);`, port uses the size and alignment
Clang gives the declaration on each target. The generated Jac passes that storage to
`Scope.make`. The C++ constructor runs there, and the owner runs the destructor at the end of
the block. The storage belongs to the frame, so the destructor never calls `operator delete`
on it.

- **A C++ function's class parameters are borrows** (`def described(f: &Figure)` in the
  interface): an owner is lent for the call, and C++ copies a by-value parameter itself.
- **`addressof(o)` of an owner is the class's handle**, as a library's function gives for a
  `C *`: an object of the class that does not own the C++ object, so `o` stays its owner and ends
  it where its scope ends ([`addressof`](pointers-and-native-memory.md#addressof)). For a Jac
  subclass the handle has the type of its nearest imported C++ base. Calls through that
  base still reach the Jac overrides. A managed place could end the object while the handle
  is used, so taking its handle gives E1333.
- **A handle keeps its owner in place through the handle's last use.** When
  `entry.option` owns a C++ string, `view = addressof(entry.option)` borrows that
  field. Copying the handle keeps the same loan. You can update `entry.index`
  while using `view`. Finish using all copies of the handle before replacing
  `entry.option` or moving `entry` into an owning collection.
- **The address of a C++ reference member points to its referent.** For a translated
  `const Source &fixed` member, `port` writes `(&fixed)->value()` as `self.fixed.value()`.
  The field already borrows the object. The call keeps the const overload and the loan
  still depends on the original owner.
- **`addressof(items[i])` gives a handle to an inline C++ object** when a fixed array stores
  the class's objects in place. Replacing that item updates the value observed through the
  handle. The handle borrows the array's storage and cannot escape it or take ownership.
- **`ptr(o)` is the address of the C++ object**, an untyped `ptr`, where C++ gives a `T *` for
  a `void *` (a callback's user data, a tracing argument): `read_back(ptr(w))`. Of `None` it is
  the null pointer. Of an owner it is a loan of the object, kept while the pointer is used and
  not stored past it, as [a pointer into an object](#a-pointer-into-an-object) is.
- **`held[C](p)` is the object at an address**, the way back: where C++ casts a `void *` to a
  `C *` (`static_cast<Wrap *>(handle->data)`), `held[Wrap](p)` is the handle of the `Wrap`
  there, and `None` where `p` is null, a `Wrap | None`. It is unchecked, as the cast is: the
  address is taken to hold a `Wrap`. For a typed data pointer such as `unsigned char *bytes`,
  `port` translates `reinterpret_cast<Wrap *>(bytes)` to `held[Wrap](ptr(bytes))`. The cast
  preserves the address and leaves ownership with the original owner.
- **An opaque C handle can carry a C++ loan.** If a wrapper returns
  `reinterpret_cast<Module *>(handle)`, Clang can follow the pointer back to the argument
  when the wrapper's definition is visible. A ported constructor can store a reference to
  that module through an unchanged handle parameter. The caller must keep the module alive
  for as long as the reference is used. Passing a wrapped local to a function that keeps
  the reference can let the local escape its scope (E1306). Adopting the borrowed module
  as an owner gives E1334.
- **`disown(o)` gives an owner up and is its handle; `adopt(h)` makes an owner of a handle's
  object**, for an object whose end C++ decides (one that deletes itself, one a C++ function keeps
  and deletes later), and one the program is to end that C++ gave as a pointer
  ([`disown` and `adopt`](pointers-and-native-memory.md#disown-and-adopt)).
- **`a is b` of two values of C++ classes is the identity of the C++ object**: their addresses,
  `None` as null, as C++'s `==` of two pointers is. An owner and a handle of one object are the
  same object.
- **A pointer a member gives is a loan of its receiver where C++ declares it so**
  ([below](#a-pointer-into-an-object)).
- **The C++ standard library's classes are `libcxx`'s** (below): a local holding the string
  `text` returns is declared `sep: own std_string = text(" ");`, with `std_string` imported from
  `libcxx`.

### A pointer into an object

A mutating C++ method needs a mutable receiver. For example, while a pointer from
`s.c_str()` is still in use, `s.clear()` would invalidate it and the checker rejects
the call. Read accessors can share a receiver, so a range can use both `begin()` and
`end()` on the same vector.

When a local C++ aggregate holds a mutable reference to a native object, the
aggregate borrows that object for its lifetime. For example, after
`Reading r{s}` binds a `Stream &in` field, `port` can write a call to `s.next()`
as `r.in.next()`. This works for an aggregate translated to Jac or kept in C++
when the two locals still denote the same objects and later calls only need
them as receivers. Taking an alias of `r` or capturing it in a lambda prevents
that proof. A `const Stream &` field cannot grant mutable access.

For mutable global storage, using `name.c_str()[0]` immediately keeps the pointer
inside one expression. Saving the pointer in a local or returning it from a
function requires a lifetime guarantee. For example, an exported getter that
returns `records[i].label.c_str()` lets a caller keep that address across
`records.clear()`. Even if callers usually finish reading before the next
mutation, the ABI cannot express that limit. `port` reports E4001 at the source
and keeps the operation in the draft. This also applies to a saved local pointer
with no intervening writes, because Jac cannot yet prove the lifetime of that
borrow from a mutable global.

A private collection of separately owned objects can provide a longer lifetime.
When appending leaves those objects in place and the compiler can prove no one
can mutate a label or remove its owner, the lookup can return a borrowed
`&ptr[i8]`. Each arm of a conditional return must have a valid lifetime.

An inline non-virtual C++ method can also share its receiver when it returns
a number, a Boolean or an enum by value and the compiler can prove it only
reads the object. For example, `consume(p, p->count())` can read a count while
the first argument borrows `p`, even when `count` lacks a `const` qualifier.
The proof checks calls inside the method. A helper that writes to the object
or a method returning a mutable alias cannot use this rule.

A function that returns a read-only handle to a native C++ class can declare
`def lookup(depth: i32) -> const[Level] | None;`. This is how `port` can preserve
the pointee's `const` in a result such as `const Level *`. Once the caller rules
out `None`, calling `level.get()` selects the `const` overload. Local aliases keep
this restriction. The caller cannot write through the handle, pass it to a
mutable parameter or return it as a mutable handle. Calling the function by name
keeps the result contract. Taking it as a function value loses that contract and
is rejected.

A parameter like `p: const[Level] | None` accepts either a mutable or a read-only
handle. Both select the read-only overload inside the function. An override must
also accept a read-only handle, so a call through the base method preserves the
same restriction. For a C++ `const Level *` parameter, `port` can use `&Level`
when it proves the pointer stays within the call. For a virtual method or a
function that retains the pointer, `const[Level]` preserves the access restriction
while allowing the usual lifetime checks to follow the handle.

A field can keep the same restriction. For example, `has item: const[Level] | None = None;`
holds a pointer to a read-only level. You can replace the pointer or clear it by
assigning `None`. Reading the field selects the const overload of `get` and copying
the handle to a local still prevents calls to methods that change the level.

A type assertion such as `p as Level` keeps this access restriction. Jac rejects
boxing the read-only handle as `any` or placing it in an unqualified collection.
Both would let another reader obtain a writable handle. If callers need to
share the object, pass the read-only handle directly.

When a native method returns a pointer by reference, the object's qualifier
determines which methods a caller can use. For example, `const Level *&`
gives read-only access to the level. With `Level *const &` the pointer slot
is fixed and the level can still be updated.

When translating a C++ function that returns a reference to a class pointer,
`port` keeps the address of the original pointer slot. For example, a
`Level *&pick(Level *&a, Level *&b, bool first)` that returns
`first ? a : b` lets `pick(x, y, false) = p` change `y`. A local reference
bound to the result observes later writes to that same slot. The Jac boundary
uses `ptr[ptr]`, so a caller working directly with the raw address must
respect the C++ qualifiers and the lifetimes of both the slot and the object.

Each reachable return path needs storage that survives the call. A reference
parameter names the caller's slot, and a function-local `static` pointer has
its own persistent slot. A pointer passed by value lives in a separate local
slot. Returning a reference to that slot is refused even when the object it
points to has static storage.

The qualifier describes access. A borrowed result such as `&Level` also carries
a lifetime requirement. Neither `const[Level]` nor an unqualified `Level` lets
a function return the address of a local owner that will be destroyed on return.

A C++ function can tie a returned class pointer or reference to a parameter with
`[[clang::lifetimebound]]`. For example, in
`Entry *find(Table& t [[clang::lifetimebound]])`, the result borrows `t`. This also applies to
parameters of static and instance methods. The returned handle cannot be passed to
[`adopt`](pointers-and-native-memory.md#disown-and-adopt) to delete the entry.

A non-static C++ method can return a pointer or reference into its receiver. The result
[borrows](../language/ownership-borrows.md) the receiver when the method declares
`[[clang::lifetimebound]]`. The same rule applies to standard string and container accessors
that Clang tracks, including `c_str`, `data`, `begin`, `operator[]` and `front`.

For class pointers and references, neojac also checks method definitions visible in a
project source or header. A return path through the receiver, an embedded field or a
tracked accessor on that field makes the result a loan. For example, if `rows` is a
`std::vector<Entry>` field, the result of `Entry &first() { return rows[0]; }` borrows
the receiver. This holds through local reference aliases and when just one branch returns
the field. A declaration that port keeps in C++ retains the inferred lifetime bound when
the method body moves to Jac.

When a C++ header declares a method implemented in Jac, callers also track the loans
in its Jac body. Suppose `Window.data` returns `self.values.data()`, a pointer into
the window's storage. While that pointer is in use, `w.count()` can increment a
separate `hits` field if the checker can prove the call leaves `values` alone.
Changing the implementation to lend storage or to stop lending it updates callers
even when the header stays the same. An explicit lifetime bound still applies.

For a native `std::deque` of plain records, `front_at()` and `back_at()` return
pointers to elements. Inserting at either end keeps those records at the same
addresses, even when a helper performs the insertion. An iterator from `begin()`
expires on insertion. Clearing the deque invalidates both pointers and iterators.

A visible helper can forward a loan through a class pointer or reference argument.
For example, `return identity(&member);` borrows the receiver if `identity` returns
its argument. When a helper always returns its second argument, the first argument
can be used again independently. A method implemented outside the class keeps the
same parameter dependencies when port separates its definition from the declaration.

For a local pointer, the compiler checks the assignments that can reach the returned
value. If a branch sets `p = &member` and another sets `p = new Entry()`, `return p`
can still lend the receiver. Passing that result to `unique_ptr::reset` is refused.
An unconditional assignment of a fresh allocation before the return ends the earlier
loan. A write through an escaped pointer slot can change the result again, so the
compiler treats that result as a possible loan. Declare the bound explicitly when
the implementation is elsewhere or the relationship passes through code the compiler
cannot follow.

A temporary array of pointers can go away while an object it points to survives.
For example, after copying caller-provided pointers into a local buffer, a function
can return `buffer.data()[0]` if the caller keeps the object alive. Returning
`&buffer.data()[0]` would leave the caller with the address of a dead slot.
The compiler can prove this distinction for a wrapper whose only field is a
`std::unique_ptr<Item*[]>` and whose destruction only releases the array. It also
recognizes a deleter that just deallocates the array with `std::allocator`.
Copying a pointer to a local object with `memcpy` or `memmove` still leaves it
bound to that object. If the deleter may destroy the objects, the compiler keeps
the buffer's lifetime bound on the loaded pointer.

If a function receives a caller's buffer, it cannot leave a pointer to a local
object in that buffer. Jac checks indexed writes and follows the contents
through a defaulted move assignment. A setter in an installed header can also
keep a pointer. When the receiving class has a pointer array and the setter's
effects are opaque, pass only pointers that may outlive the call. The same
check applies when a second translated function makes the write.

Two local closures can share a sequence of pointers while both read it. In
`visible(items[i])`, a C++ parameter of type `Item *const &` receives the address of the
pointer slot in `items`. For a standard vector or deque with its usual allocator, or a
standard array, the compiler can follow that reference through visible helpers to a
read of the pointer value. This includes a helper that returns the reference for its
caller to read immediately. A helper that saves the address, writes through it, or
has no visible body leaves the capture exclusive. Indexing a map can insert an entry,
so this rule does not apply to its `operator[]`.

If a visible function returns the address of a static or thread-local object, that
object keeps its own lifetime. For example, a method that returns `&stable` for a
function-local `static Entry stable;` leaves its receiver free for other uses. The
result can be read, but port rejects handing it to `unique_ptr::reset` or deleting it
through a local pointer. This restriction also follows a call to a visible helper
that returns the static object's address.

A reference to a number, a pointer, an enum or a
C record is read where the member returns (`int &operator[](size_t)` gives the `int`), so the
result is a copy, which lends nothing, a `const` reference's as any other's: `std::vector<T *>`'s
`op_index(0)` is the pointer the vector holds, kept or given by value as any pointer is, and
`std::string`'s `s.op_index(i)` is the `char`, a number (`c: i8 = s.op_index(1);`). The object is kept while the pointer is used,
and while a copy of it (`q = p`), a pointer computed from it (`p + 8`) or the same pointer read
as another type (`ptr[u8](p)`, C++'s `reinterpret_cast`) is: as C++ keeps a local
to the end of its scope, where a managed local would otherwise go at its last use. Given by value
to a parameter whose type is a pointer, a Jac function's or C's, it lends the object for the call
alone; what the function then does with the pointer is not followed
([Pointers](../language/ownership-borrows.md#pointers)).

```jac
import from libcxx { std_string }

def tail -> str {
    s = std_string.make_ptr_i8("a string longer than the small buffer holds");
    rest = s.c_str() + 2;
    return str(rest);
}

with entry {
    print(tail());
}
```

```output
string longer than the small buffer holds
```

An `own` owner given away while such a pointer is used is E1304, as with any borrow: with
`p = l.text()` of a member marked `[[clang::lifetimebound]]`, `m: own Label = l` before `p`'s last
use is `'l' is destroyed while still borrowed`. A public field of class type read through such a
loan carries it on, since the field is a place inside the object: with
`e = v.op_index(u64(0))` of a `std_vector[std_pair[std_string, i32]]` and `f = e.first`, giving
`v` away (`give(v)`, to a parameter `own`) before `f`'s last use is E1304 too. When the compiler has no declared or
inferred bound, the caller must keep the receiver alive. A managed local can release its object
at the last use. An `own` local keeps its object until its scope ends. Even a checked loan has
limits at the native boundary.

- **a member that changes the object** (`s.append_ptr_i8(...)`, a vector's `push_back` past its
  capacity) called while the pointer is used may leave it dangling;
- **a pointer stored in a field or a global, returned, or given to C to keep** outlives the
  function's loan: the object goes when its owner's scope ends, or with its last reference, and
  the pointer then dangles.

Keep the object where the pointer goes (a field beside it), or copy what it points to
(`str(p)`), as C++ asks.

### The C++ standard library's classes

The classes of the C++ standard library a program uses have one home, the module `libcxx`, which
neojac makes for each program from the libc++ it ships: `import from libcxx { std_string,
std_vector }`. A C module's interface names them rather than declaring its own, so the string one
module's function gives is the string another's takes.

- **A class is named `std_` and its C++ name**: `std::string` is `std_string`, `std::mutex`
  `std_mutex`, and one of a namespace inside `std` with each `::` as `_`:
  `std::chrono::system_clock` is `std_chrono_system_clock`. A header library's function that takes
  a `std::chrono::system_clock::time_point` binds, and is given what the clock's members make:
  `since_ms(std_chrono_system_clock.from_time_t(1000))`, `since_ms(std_chrono_system_clock.now())`.
- **A class has its `std` name however a header spells it**: where a header writes
  `std::basic_string<char>` before any `std::string`, a function of it taking one still takes a
  `std_string`, and `import from libcxx { std_string }` binds.
- **A class template is named by its template form**, as a program's own C++ template is:
  `std::vector<int>` is `std_vector[i32]`, `std::lock_guard<std::mutex>` is
  `std_lock_guard[std_mutex]`. libcxx makes each instance the program names, whether or not any
  C++ of the program reaches it. A class a program imports and never names makes nothing:
  `import from libcxx { std_unique_lock }` with no use is no error. A template argument may be a
  pointer, `ptr[T]`, a pointer to a C record among them: `std::vector<Vt *>` is
  `std_vector[ptr[Vt]]`, the record the same type as C's.
- **A `std` class over a class of a C++ module is that module's** ([below](#a-std-class-over-a-modules-class)).
- **Its members are bound as a C++ class's are**: overloads by their parameters' types, so a
  `std::vector`'s default constructor is `make_()`, which `std_vector[i32]()` calls; `at` past the
  end raises `IndexError`, and `v.at_at(i)[0] = x` and `v.op_index_at(i)[0] = x` store as
  `v.at(i) = x` and `v[i] = x` do, through the address `at_at` and `op_index_at` give.
- **Each C++ module specifies its standard** with `-std=` in `cxxflags`. This applies to its
  listed Jac files too. A standalone Jac file uses Clang's default unless its import names a
  standard. For example, `import from libcxx.cxx20 { std_set }` selects C++20 for that module.
  The names are Clang's standard identifiers, such as `cxx17`, `cxx20` and `gnucxx20`.
  A module can select one standard. For a listed Jac file, set it in the table. When modules use
  different standards, neojac asks Clang for each group of standard library instances in its own
  standard and compiles the corresponding shims with the same flags. The instances share one
  `libcxx` interface. For example, a C++17 module can use `std_shared_ptr[i32].unique` while
  a C++20 module uses `std_set[i32].contains`, even if both modules use `std_set[i32]`.
  A module can import only the names Clang finds in its own standard. For example,
  `std_popcount` needs C++20 even when another module already imports it. The standard also
  determines the result of a member template. On a `std_vector[i32]`, the call
  `v.emplace_back[i32](i32(5))` gives `None` in C++14. In C++17 it returns a reference to
  the new element, which Jac reads as an `i32` when used as a value.
- **A class whose destructor runs code is bound `own`** (below).
- **A move assignment is `op_assign_move`**, beside the copy: `a = b` is `a.op_assign(b)`, or, where
  `operator=` has more overloads, the copy's name among them (`op_assign_std_string`), and
  `a = std::move(b)` is `a.op_assign_move(b)`, which leaves `b` as C++ leaves a moved-from value
  (a string empty).
- **A free function, a constant or an enumerator of `std` is named `std_` and its C++ name too**,
  looked up in `std` as C++ looks it up, a function libc++ gives through a `using` of a namespace
  of its own (`std::signbit`) among them: `std_to_string` is `std::to_string`, an overload set a
  program imports by that name and calls by its member's, named by its parameters as every C++
  overload set is (`std_to_string_i32(i32(420))`). A C function `std` gives again
  (`std::printf`) is C's, imported from `c`, and so is one libc++ gives as `const` overloads that
  differ from it only in a pointee's constness (`std::strrchr`, `strchr`, `strstr`, `strpbrk`,
  `memchr` and their wide forms): a call C++ resolves to one of them is a call of the C function,
  as [`neojac port`](port-cxx.md) writes it.
- **A function template of `std` is called by its instance**, as a header library's is
  ([Function templates](#function-templates)). Where the set has more than one template, each is
  named by all its parameters, one whose type is a type parameter of the template by its place,
  `T0`, `T1`: `std::min(a, b)` is `std_min_T0_T0[i32](a, b)`, beside `std_min_T0_T0_T1` (with a
  comparator) and `std_min_std_initializer_list`, and `std::max` likewise. The name the set
  shares names none of them: `std_min[i32](3, 7)`, or `std_min(3, 7)`, is
  [E1642](../reference/diagnostics/e16.md#e1642), which lists the members to write. The import is
  the set's name, `std_min`. Two templates libc++ declares alike but for their constraints
  (`std::copy_n`'s) are one Jac template, `std_copy_n_T0_T1_T2`. A template over a container's
  iterators is called with the iterator's class: `std::sort(v.begin(), v.end())` is
  `std_sort_T0_T0[std_vector_iterator[i32]](v.begin(), v.end())`.
- **An object the standard library declares at namespace scope**, of one of its classes, and
  makes before the program runs (`std::ranges::find`, a function object:
  `inline constexpr auto find = __find{};`) is a global of its class in `libcxx`, named as a
  program writes it, `std_ranges_find`. It is the library's own object, one for the program, not a
  copy: `std_ranges_find.op_call_mv_T0_T1_T2[&mut std_vector[i32], i32](v, k + 1, std_identity())`
  calls its `operator()`.
- **A `std` template that takes a callable deduces it from a def**, as a header library's member
  template does ([A Jac function C++ calls back](#a-jac-function-c-calls-back)):
  `std_call_once(flag, started_once)` runs `started_once` once for the `std_once_flag`. A def
  taking a class from a project header cannot be deduced in `libcxx` alone (E1641). When
  sorting a vector of pointers to that class, give the iterator and comparator types explicitly.
  For example, port translates `std::sort(v.begin(), v.end(), newer)` for a vector of
  `Record *` with a `bool newer(Record *, Record *)` comparator to
  `std_sort_T0_T0_T1[std_vector_iterator[ptr[Record]], Callable[[Record | None, Record | None], bool] | None](v.begin(), v.end(), newer)`.
  The unit that sees the header instantiates the algorithm and binds the callback.
  A function a header of a C module declares, given by its name to a `std`
  function or template that takes a pointer to a function (`std_set_new_handler(started_here)`),
  is given as that C++ function, as it is to a C module's function: `std::get_new_handler()` gives
  `&started_here` back.

```jac
import from libcxx { std_call_once, std_once_flag, std_sort, std_vector, std_vector_iterator }

glob started: list[int] = [0];

def started_once {
    started[0] += 1;
}

with entry {
    flag: own std_once_flag = std_once_flag();
    std_call_once(flag, started_once);
    std_call_once(flag, started_once);
    v: own std_vector[i32] = std_vector[i32]();
    for n in [5, 1, 4, 2] {
        v.push_back(i32(n));
    }
    std_sort_T0_T0[std_vector_iterator[i32]](v.begin(), v.end());
    print(started[0], [v.at(u64(k)) for k in range(4)]);
}
```

```output
1 [1, 2, 4, 5]
```

- **A `std` enum is an open enum, and a `std` constant of its type one of its values**:
  `std::memory_order` is `std_memory_order`, `std_memory_order_relaxed` is
  `std::memory_order_relaxed`, `std_memory_order.relaxed`, which a member that takes the enum
  takes (`n.fetch_add(i64(3), std_memory_order_relaxed)`); its `.value` is its integer, a `u32`.
- **A parameter whose C++ default is a constant may be left out**, as in C++: `s.find_i8_uword(c)`
  is `s.find(c)`, from position 0, and `s.substr(u64(1))` is the rest of the string from 1, its
  `n = npos` C++'s.
- **A class's static constant of a number is the class's static field**: `static constexpr double
  kNone = -1;` of `Wrap` is `Wrap.kNone`, a `float`, its value the one C++ computes, and so an
  integer's and a `bool`'s (`Wrap.kSlots`, `Wrap.kLoud`).
- **A mutable static number or `bool` stays in C++ storage.** For `static int hits;` on
  `Counter`, `Counter.__neojac_static_hits()` returns a `ptr[i32]` to the same location
  C++ reads and writes. For a `thread_local` member the address belongs to the calling thread.
  This binding excludes volatile members.
- **A static member of a C++ class type keeps its original storage.** For a declaration
  such as `static const Level High;`, `port` reads `Level::High` through
  `Level.__neojac_static_High()`. The handle keeps the same address and selects const
  methods. Initializing a local value from the member copies the object. An expression
  such as `options().current` still evaluates `options()` once.
- **A handle to a const object remains read only through local aliases.** A native method
  that returns `const Level &` lets you call `get() const` on the result. Passing the handle
  to `resetLevel(Level &)` or calling a non-const method on it fails the check. A const
  method returning `Level &` can still give you a mutable handle to another object.
  A translated function returning `const Level &` declares `-> &Level`. The borrow may
  come from a parameter or from a const object with static storage duration. For a
  native getter, Clang must establish that origin on every return path. A thread-local
  object lives only as long as its thread, so it cannot supply a permanent borrow.
- **A class's public number and `bool` fields are properties**, read and, unless `const`, written
  as Jac's: a `std_pair[i32, i32]`'s `p.first` and `p.second`. A bit-field is one too, of its
  type: `bool loud : 1;` is `o.loud`, a `bool`, and `unsigned level : 3;` is `o.level`, a `u32`,
  whose assignment keeps the bits the field has, as C++'s does. **A field that hides a base's
  field of its name** is named by its class too, and the base's keeps the name: with `int mark_`
  in `Under` and `Spot mark_` in `Over`, which derives it, `o.mark__Over` is `Over`'s and
  `o.mark_` is `Under`'s, as C++'s `o.Under::mark_` is. A Jac object has one member of a name,
  whichever class it is read as. **A public field of a class type**
  is read as a getter that gives the field itself, not a copy, so what a program does to it the
  object keeps: `pr.second.op_assign_ptr_i8("three")` of a `std_pair[i32, std_string]` writes the
  pair's string, and `hd.c.bump(i32(2))` the `Counter` a header library's `struct Holder { Counter
  c; }` holds. It has no setter: assign through the field's own `op_assign`. **A field of a C
  record's type** (a record C could declare, such as `struct Mark { int lo; int hi; }`) is read
  and assigned as the value it is: its getter gives the record's copy and its setter takes one, as
  a number's do (`m: Mark = t.mark; m.hi = 5; t.mark = m;`). A member of the copy the getter gave
  is no place: `t.mark.hi = 5` and `t.mark.hi += 1` would change the copy alone, and are
  [E1504](../reference/diagnostics/e15-1.md#e1504), and `addressof(t.mark)` would be the copy's
  address, and is [E1154](../reference/diagnostics/e11-2.md#e1154). **The field's place** is the
  member of its name and `_at`, which gives a `ptr` to the field where the object holds it, for a
  number, a `bool` and a C record (a bit-field starts at no byte and has none):
  `t.mark_at()[0].hi = 5` changes the object's record, and `t.mark_at()` is C's `&t.mark`, what a
  C function that takes a `Mark *` is given. The accessor has the field's visibility.
  If the class already has a member named `mark_at`, that member keeps its name and behavior.
  A translated `&t.mark` uses a separate accessor for the field, including a field declared
  inside an anonymous struct or union. A C library's record is held the same way, in an
  instance of a class template a program makes too: with `U handle_;` in `template <typename W,
  typename U> class Conn`, a `Conn[Pipe, slot_s]`'s `p.handle__at()[0].size += 1` changes the
  `slot_s` the object holds. **A field that is a pointer to a class**
  (`Environment *env_;`) is a handle that does not own, `Environment | None`, read and assigned as
  one: its getter gives the handle of the object the pointer names (`None` for the null pointer)
  and its setter takes one. An object the class owns through such a field is given to it with
  `disown` and taken back with `adopt`
  ([`disown` and `adopt`](pointers-and-native-memory.md#disown-and-adopt)): `slot = new
  Slot(n);` in a member a Jac module defines is `self.slot = disown(Slot.make(n));`, and `delete
  slot;` is `adopt(self.slot);`. **A field that is a pointer to a number or to a C record**
  (`const unsigned char *data_;`, a `std_pair[ptr[u8], u64]`'s `first`) is read and assigned as
  the pointer it is, `ptr[u8]`: `b.data_[at]`, `b.data_ = addressof(buf) + 1`. A `const char *`
  field is a `ptr[i8]`, not a string. A pointer field that is itself `const` (`void *const
  mark_;`) is read and never assigned, as a `const` number is, whatever it points to. An array
  field is not bound. A field of any other type is not bound, and the interface says why.
- A name `std` does not have, or a member of an overload set imported by its own name
  (`std_to_string_i32`), is E1145 of the import. A type argument a template does not take does not
  compile in libcxx: E5200.

A `std_lock_guard[std_mutex]` can synchronize through a shared `&std_mutex`.
The guard releases the mutex when it goes out of scope. C++ requires a non-const
mutex, so passing a `const[std_mutex]` to the guard is an error, including through
a local alias or a closure. A Jac helper that takes `&std_mutex` may lock it,
so it also requires a non-const mutex at the call site.

```jac
import from libcxx { std_lock_guard, std_mutex, std_string, std_vector }

def guarded(mu: &std_mutex) -> int {
    lk: own std_lock_guard[std_mutex] = std_lock_guard[std_mutex].make_std_mutex(mu);
    return 1;
}

def main {
    v: own std_vector[i32] = std_vector[i32].make_();
    v.push_back(i32(42));
    v.push_back(i32(7));
    v.at_at(u64(1))[0] = i32(8);
    names: own std_vector[std_string] = std_vector[std_string]();
    mu: own std_mutex = std_mutex();
    print(v.size(), v.at(u64(1)), names.size(), guarded(&mu), mu.try_lock());
    mu.unlock();
    try {
        v.at(u64(5));
    } except IndexError {
        print("IndexError");
    }
}

with entry {
    main();
}
```

```output
2 8 0 1 True
IndexError
```

```jac
import from libcxx { std_string }

with entry {
    named: own std_string = std_string.make_ptr_i8(ptr[i8]("named"));
    other: own std_string = std_string.make_ptr_i8(ptr[i8]("other"));
    gone: own std_string = std_string.make_ptr_i8(ptr[i8]("gone"));
    named.op_assign_std_string(other);
    print(named.size(), other.size());
    named.op_assign_move(gone);
    print(named.size(), gone.size());
}
```

```output
5 5
4 0
```

```jac
import from libcxx {
    std_max,
    std_memory_order_relaxed,
    std_min,
    std_pair,
    std_string,
    std_to_string,
    std_vector,
    std_vector_reverse_iterator,
}

with entry {
    duos: own std_vector[std_pair[i32, i32]] = std_vector[std_pair[i32, i32]]();
    duos.emplace_back[i32, i32](i32(1), i32(2));
    duos.resize_uword(u64(2));
    duo = duos.op_index(u64(1));
    duo.first = i32(4);
    duo.second = i32(5);
    ups: own std_vector[u32] = std_vector[u32]();
    ups.push_back(u32(7));
    ups.emplace_back[u32](u32(8));
    back: std_vector_reverse_iterator[u32] = ups.rbegin();
    told: own std_string = std_to_string_i32(i32(420));
    other: own std_string = std_string.make_ptr_i8("421");
    print(duo.first + duo.second, duos.op_index(u64(0)).second, back.op_deref(), told.size());
    print(
        told.find_i8_uword(i8(50)),
        told.compare_std_string(other) < 0,
        std_memory_order_relaxed.value,
    );
    tail: own std_string = other.substr(u64(1));
    print(told.c_str(), str(tail.c_str()), tail.data() == tail.c_str());
    print(told == other, other == "421");
    print(std_min_T0_T0[i32](i32(3), i32(7)), std_max_T0_T0[f64](2.5, 0.5));
}
```

```output
9 2 8 3
1 True 0
420 21 True
False True
3 2.5
```

`duo` is the pair the vector holds, so what the program writes to its fields the vector keeps. It
is a reference into the vector, as C++'s `auto &duo = duos[1]` is: a call that makes the vector
reallocate (a `push_back` or `emplace_back` past its capacity) leaves it dangling, as in C++, so
the example takes it after the vector has its size.

- **`emplace_back` and `emplace` are member templates** ([above](#member-function-templates)),
  named with the types of the arguments they forward to the item's constructor:
  `duos.emplace_back[i32, i32](i32(1), i32(2))` makes a `std_pair[i32, i32]` in place, and
  `ups.emplace_back[u32](u32(8))` a number. A string is made in place from a temporary,
  `said.emplace_back[std_string](std_to_string_i32(i32(42)))`, and a pointer from a pointer,
  `words.emplace_back[ptr[i8]](p)`. The instance `emplace_back[std_string]` takes its argument
  as C++'s `std::string &&`, so given a local string it moves the local's value out, as
  `std::move(s)` would, and the local is left empty; `emplace_back[&mut std_string](s)`, the
  instance C++ makes for `v.emplace_back(s)`, copies it, and so does `push_back(s)`. `emplace` of
  a map whose items are `libcxx`'s own (`std_unordered_map[i32, i32]`) is not bound yet: E1030,
  `std_unordered_map[i32, i32] has no field 'emplace'`; over a module's class it is
  ([below](#a-std-class-over-a-modules-class)).
- **`push_back` of a temporary is `push_back_move`**, the overload taking `T&&`, beside
  `push_back`, the one taking `const T&`, which copies.
- **A member's `const char *` result is a `ptr[i8]`**, the pointer into the string: `told.c_str()`
  and `tail.data()` are the same address. `str(p)` copies its text and `print(p)` prints it; the
  string is kept while the pointer is used ([A pointer into an object](#a-pointer-into-an-object)),
  and a member that changes the string may leave the pointer dangling, as in C++.
- **`compare` is an overload set**, so a string is compared with another by the member that takes
  one, `compare_std_string`. The bare `told.compare(other)` is E5133, whose reason lists the
  overloads by their names.
- **C++'s `==` of two strings is C++'s**: `told == other` is the comparison C++ makes of two
  strings, and `other == "421"` the one it makes of a string and a C string (the `str` crosses as
  the `const char *`, as it does to any C++ parameter of that type), each a free function template
  of `std` that the program neither imports nor names. Its `+` is one too,
  `op_add`: `import from libcxx { op_add }` gives each of the set's templates, named by their
  parameters, the string as `std_basic_string` and the character pointer as `ptr_T0`, and called
  with `std::basic_string`'s type arguments.

```jac
import from libcxx { std_random_device, std_string, std_to_string, std_vector }

with entry {
    said: own std_vector[std_string] = std_vector[std_string].make_();
    said.emplace_back[std_string](std_to_string_i32(i32(42)));
    said.push_back_move(std_to_string_i32(i32(7)));
    kept: own std_string = std_to_string_i32(i32(9));
    said.emplace_back[&mut std_string](kept);
    words: own std_vector[ptr[i8]] = std_vector[ptr[i8]]();
    words.emplace_back[ptr[i8]](ptr[i8]("first"));
    words.push_back(ptr[i8]("second"));
    print(str(said.at(u64(0)).c_str()), str(said.at(u64(1)).c_str()), said.size(), kept.size());
    print(str(words.at(u64(1))), words.size());
    rd: own std_random_device = std_random_device.make_();
    drawn = [rd.op_call() for _ in range(4)];
    print(len(set(drawn)) > 1, rd.entropy() >= 0.0);
}
```

```output
42 7 3 1
second 2
True True
```

`std::random_device` is made by its constructor of no arguments, `make_()`, and drawn from by
its `operator()`, `op_call()`.

**A container's iterator is a class the library keeps to itself** (`std::__wrap_iter`,
`std::__hash_map_iterator`), and a program has it under the public name its container gives it:
the container's name, `_`, and the member type, with the container's arguments.
`std::vector<int>::iterator` is `std_vector_iterator[i32]`, `std::vector<int>::const_iterator`
`std_vector_const_iterator[i32]`, `std::vector<int>::reverse_iterator`
`std_vector_reverse_iterator[i32]`, `std::unordered_map<int, int>::iterator`
`std_unordered_map_iterator[i32, i32]`, each imported from `libcxx`. It has that name, and its
comparisons, however a reading reaches it: a header library's member whose result is
`std::pair<std::unordered_map<int, Cell<int>>::iterator, bool>` gives its `.first` as a
`std_unordered_map_iterator[i32, Cell[i32]]`, which `==` and `!=` compare as C++ does. A member a
program calls by its name whose result names such a class is bound whether or not the program
names the class anywhere: `s.insert("ab")` of a `std::unordered_set<std::string>`, whose result
is `std::pair<iterator, bool>`, is `s.insert_move(...)` in a program that never names
`std_unordered_set_iterator[std_string]`.

- **A member that gives an iterator is bound whether or not the program names its type**:
  `m.find(k)`, `m.begin_()` and `m.end_()` of a `std_unordered_map[i32, i32]` give its iterator,
  which `==` and `!=` compare as C++ does, in a program that imports only `std_unordered_map`. A program
  imports the iterator's name (`std_unordered_map_iterator`) where it writes the type, for a
  local's or a parameter's. A header's field, parameter or free function whose type is a
  container's iterator, where nothing the program calls gives that iterator, is refused when the
  program compiles (E5133), and the reason says the type to write.
- **A nested iterator type belongs to its container specialization.** For example, when
  `Cell` is a project class and `Entries` names `std::map<std::string, Cell*>`, the result
  of `entries.find(key)` has the same type as a local declared with `Entries::iterator`.
  In Jac both use `std_map_iterator[std_string, ptr[Cell]]`. A conversion from that
  iterator to `Entries::const_iterator` uses the constructor provided by the same map.
- **An iterator is walked with its own members**, as C++ finds them: `pos != stop` and
  `pos == stop` compare two as C++ does, `op_deref()` reads the item and `op_deref_at()[0] = x`
  stores through it, `op_inc()` steps. A comparison's function is no name a program calls
  (E1654 for `pos.op_ne(stop)`); `a is b` asks whether two are the same object.
- **An iterator copy keeps the original container borrowed.** This includes reverse iterators.
  A loop over an ordered set or map can keep an earlier iterator while erasing a later
  entry. Start at `begin()`, copy the iterator, then advance the copy with `op_inc()` on
  every path to the erase. Assign the iterator that `erase` returns back into the copy.
  For example, port translates C++ `j = items.erase(j);` for a `std::set<int>` to
  `j.op_assign_move(items.erase_std_set_iterator_i32(j));`. The checker needs proof that
  the earlier iterator still points to a different entry. A backward step, an intervening
  call that can change the iterator, or another live copy of the erased position can
  prevent that proof. As in C++, check for the end before advancing or erasing an element.
- **A sequence can consume an iterator at its last use.** For example, the C++ expression
  `s.erase(std::unique(s.begin(), s.end()), s.end())` removes the tail of a string after
  `std::unique` compacts adjacent duplicates. The returned position still borrows `s`,
  even when the tail is empty. The erase call can use both positions before it changes
  the string. A vector erase can invalidate later positions as well as the erased one,
  including copies converted to const iterators. Use the new position that `erase`
  returns and check for the end before reading it. That position in turn borrows the vector.
- **A pointer can supply the new size before a C++ container resizes.**
  For example, in `buf.resize(p - &buf[0])`, the difference is an integer.
  The call evaluates the receiver and its arguments before changing the buffer.
  Taking the address of another element of a standard string or vector keeps
  the existing pointer valid. A pointer comparison or null test also produces
  an independent value. Passing the pointer itself, keeping an alias for
  later or using it after the resize keeps the borrow live across the call.
- **A raw cursor into a C++ array borrows the array’s owner.** For example, a table can
  store its cells in a `std::unique_ptr<Cell[]>` and return a `Cell*` from `begin()`. In
  ported code, both `++it` and `it++` keep the borrow. The latter gives the old position
  while `it` advances. A call that can replace the array conflicts with a later use of
  either position (E1302). A loop can append cells within capacity when the checker can
  verify that the call preserves the allocation and that the owner and cursor stay local
  and unaliased. As in C++, the caller must stay within bounds.
- **A method and its `const` twin share a name** (`begin()` and `begin() const`). Through a
  shared borrow (`v: &std_vector[i32]`) or a `const[T]`, `v.begin()` returns a
  `std_vector_const_iterator[i32]`. Through an owner or a `&mut` it returns a
  `std_vector_iterator[i32]`. In an implementation of a C++ `const` method, `self` and the
  objects it contains by value select the `const` overload too. This applies through nested
  fields such as `self.values.items.begin()`. A `mutable` field keeps mutable access, and a
  reference or pointer field follows the type it refers to. This selection also applies to
  inherited methods and to methods returning references, pointers or scalars. In a chain such
  as `args.values().begin()`, a result of type `const Values &` from `values()` selects the
  `const` overload of `begin()` even when both overloads give the same Jac type.
  When port translates both definitions, it gives each body a separate `impl` target.
  For example, a class declaring `read(int)` followed by `read(int) const` can have
  `impl Table.read` and `impl Table.__neojac_twin_read`. Callers still write `table.read(i)`
  and the receiver selects the overload.
- **An overload set is named as any member's**: `std::unordered_map`'s `begin()` and `end()` have
  a bucket's overload beside them, so the container's are `begin_()` and `end_()`.
- **`std::atomic<T>` is `std_atomic[T]`**, its members C++'s: `store`, `load`, `fetch_add` and the
  rest. The memory order may be left out, as in C++ (`memory_order_seq_cst`), or given as a
  value of `std_memory_order`: `std_memory_order_relaxed`, or `std_memory_order(5)`, which is
  `memory_order_seq_cst`.

```jac
import from libcxx {
    std_atomic,
    std_memory_order,
    std_memory_order_relaxed,
    std_unordered_map,
    std_unordered_map_iterator,
    std_vector,
    std_vector_const_iterator,
    std_vector_iterator,
}

def summed(v: &std_vector[i32]) -> int {
    total = 0;
    pos: std_vector_const_iterator[i32] = v.cbegin();
    while pos != v.cend() {
        total += int(pos.op_deref());
        pos.op_inc();
    }
    return total;
}

def main {
    v: own std_vector[i32] = std_vector[i32]();
    for n in [3, 4, 5] {
        v.push_back(i32(n));
    }
    pos: std_vector_iterator[i32] = v.begin();
    stop: std_vector_iterator[i32] = v.end();
    while pos != stop {
        pos.op_deref_at()[0] = pos.op_deref() * i32(10);
        pos.op_inc();
    }
    print(summed(v), pos == stop);
    ages: own std_unordered_map[i32, i32] = std_unordered_map[i32, i32]();
    ages.op_index_at(i32(7))[0] = i32(70);
    found: std_unordered_map_iterator[i32, i32] = ages.find(i32(7));
    print(found != ages.end_(), ages.find(i32(8)) == ages.end_());
    hits: own std_atomic[i64] = std_atomic[i64]();
    seq_cst = std_memory_order(5);
    hits.store(i64(1), seq_cst);
    print(hits.fetch_add(i64(2), std_memory_order_relaxed), hits.load(seq_cst));
}

with entry {
    main();
}
```

```output
120 True
True True
1 3
```

**A class the library keeps to itself that a class of `std` names by a public member type** is
that name, `std_` and the class's and the member's names: libc++'s `std::__thread_id` is
`std::thread::id`, `std_thread_id`, however it is reached (`std::this_thread::get_id()`, which
`std_this_thread_get_id` is, gives one). Its comparisons are the operators, as an iterator's are:
`a == b` and `a != b` are C++'s. A function of a namespace inside
`std` is named by its path, each `::` as `_`.

```jac
import from libcxx { std_thread_id, std_this_thread_get_id }

with entry {
    me: own std_thread_id = std_this_thread_get_id();
    none: own std_thread_id = std_thread_id();
    print(me == std_this_thread_get_id(), me != none, none == std_thread_id());
    kept: own std_thread_id = std_thread_id();
    kept.op_assign(me);
    print(kept == me);
}
```

```output
True True True
True
```

The replaceable C++ allocation functions are available from `libcxx`. `op_new(n)` calls
`::operator new` and `op_new_array(n)` calls `::operator new[]`. Both take a `u64` byte
count and return a `ptr`. Their matching deallocators are `op_delete(p)` and
`op_delete_array(p)`. A C++ `std::bad_alloc` raises `MemoryError` in Jac.

For [C++ arrays of numbers and pointers](port-cxx.md), `neojac port` uses
`op_new_array_items(count, width, clear)`. This checks the element count and byte width
against the target's object size limit before multiplying. An overflow raises `MemoryError`.
An empty C++ initializer (`new int[n]()` or `new int[n]{}`) sets `clear` to `True` so the
elements start at zero. Without an initializer, it passes `False` and leaves the storage
uninitialized.

```jac
import from jaclang.comptime { sizeof }
import from libcxx { op_new_array_items, op_delete_array }

with entry {
    xs = ptr[i32](op_new_array_items(u64(4), u64(sizeof(i32)), True));
    for i in range(4) {
        xs[i] = i32(i * 10);
    }
    print(xs[3]);
    op_delete_array(ptr(xs));
    try {
        op_new_array_items(u64(1) << u64(62), u64(4), False);
    } except MemoryError {
        print("MemoryError");
    }
}
```

```output
30
MemoryError
```

For an array constructed in existing storage with the standard placement operator,
`new (at) int[n]()` evaluates `n` before `at` and calls
`op_place_array_i32(count, destination, True)`. The C++ helper starts the lifetimes of
the elements at that address. A `True` argument zeroes them. With a retained class,
`::new (at) Box[n]` calls `Box.__neojac_place_new_array(count, destination)`. If a
constructor throws, C++ destroys the completed elements in reverse order. The caller
must provide enough aligned storage, end any live objects and release the storage
through its original allocator.

#### A `std` class over a module's class

An instance of a `std` class template whose template arguments name, at any depth, a class of a
header of a C++ module with sources (`std::list<duo::Rec>`, `std::set<node_module *>`, a class
nested in another instance), or of another module than the
reading's own, is the program's, as any instance of a template over another module's type is
([Class templates](#class-templates)): one module for it, keyed by its C++ spelling, read
through a unit that reaches the template and every argument's definition, its C++ compiled under
that unit's flags; every reading that reaches it binds it from there, and none declares it for
itself or asks `libcxx` for it, so the instance has one home as every `std` class has. One a
header library's own headers reach over its own classes is the library's, declared by its
reading, which is the same for every program: `std::unordered_map<int, tally::Box<int>>` is
tally's. Another module's header that names the same instance (`std::unique_ptr<tally::Counter>
release(int v);` in a header of a module that includes tally's, where tally's own
`owned_counter` gives one) binds the library's: what the one gives the other takes. A program
writes either with `libcxx`'s name, imported from `libcxx`:
`std_unordered_map[i32, Box[i32]]`, its members those the instance's reading gives, a
constructor template no call deduces (`std::unique_ptr`'s from a pointer, `make_Ag`) among them.

A C record is no other module's type: every reading that reaches its header declares it whole,
one type by its header. So an instance over a C record held by value (`std::vector<crec_t>`,
`crec_t` an `extern "C"` struct of a header of the module) is read by the reading that declares
the record, with the record's fields; a member that
gives the record by reference binds its address beside the read (`v.op_index_at(2)[0].len = 5`).
A C module's record is read so by a C++ reading of the C module's headers, and a record only a
Jac `import from c` block declares by `libcxx`'s, given its fields. An instance of a module's own
class template over C records alone (`Req[slot_s]`, for `template <typename T> class Req` and a C
library's `slot_t`) is the template's module's for the same reason, whichever module names it,
a ported source that alone writes `Req<slot_t>` among them: the template's reading makes it, and
reads the record's header with its own where its own headers do not include it.

An instance binds whether the module's own C++ reaches it (one a function of its headers gives
or takes) or only the program names it (`std_unordered_map[i32, Box[i16]]`), which its reading
then makes. The program makes it, copies it and calls its members, its member templates
and its iterators among them. With the header library `kit/kit.h` holding `Box<T>` and
`std::unordered_map<int, Box<int>> boxes()`, which gives a map of one item, `{1: Box(10)}`:

<!-- example: not checked: needs the C++ header library kit whose boxes() gives an unordered_map of Box<int> -->
```jac
import from libcxx { std_unordered_map, std_unordered_map_iterator }

with entry {
    m: own std_unordered_map[i32, Box[i32]] = boxes();
    fresh: own std_unordered_map[i32, Box[i32]] = std_unordered_map[i32, Box[i32]]();
    fresh.op_assign(m);
    key: i32 = i32(3);
    m.emplace[i32, Box[i32]](i32(2), Box[i32].make(i32(20)));
    m.emplace[&mut i32, Box[i32]](addressof(key), Box[i32].make(i32(30)));
    found: std_unordered_map_iterator[i32, Box[i32]] = m.find(i32(3));
    print(m.size(), fresh.size(), found != m.end_(), found.op_deref().second.get());
    small: own std_unordered_map[i32, Box[i16]] = std_unordered_map[i32, Box[i16]]();
    small.emplace[i32, Box[i16]](i32(1), Box[i16].make(i16(5)));
    print(small.size(), small.at(i32(1)).get());
}
```

```text
3 1 True 30
1 5
```

- **`emplace` and `emplace_back` over the module's class are member templates** of the instance,
  named by the types they forward ([Member function templates](#member-function-templates)):
  `m.emplace[i32, Box[i32]](...)` takes the key by value, and
  `m.emplace[&mut i32, Box[i32]](key, ...)` takes it as a place, the instance C++ makes for
  `m.emplace(key, ...)` of an `int` local.
- **A `std` member template's instance whose argument is a header library's class is that
  library's**, though the container is `libcxx`'s own: with `kit.h` giving
  `std::vector<kit_handle> handles()` and a class `Peg` that C++ converts to a `kit_handle`,
  `rows.emplace_back[Peg](Peg.make(i32(2)))` of a `std_vector[ptr[kit_slot]]` is made in kit's
  reading, which converts the `Peg` as C++ does.
- **A container over a class that cannot be copied has no copy.** Of a `std_vector[Lone]`,
  where `Lone`'s copy constructor and copy assignment are deleted, `ls.__copy__()` is E1030,
  `std_vector[Lone] has no method '__copy__'`. With no copy assignment, its move assignment is
  `op_assign`: `ls.op_assign(other)` moves, and leaves `other` empty.

### A member of a C++ class a Jac module defines

A Jac module of a C++ module's `jac` list may define members of a class of one of the module's
headers, which the module's C++ declares and calls, as a source of the module defined them
before it was Jac: an `impl` of the class the header's module gives
([Impl blocks](../language/impl.md)), with `self` the object C++ calls the member on, a handle
that does not own it ([above](#what-jac-uses-of-c)).

```c++
class Stock {
  public:
    int total() const;
    void add(int n);
    int doubled() const;
    void bump(int n);
    static int scaled(int k);
};
```

<!-- example: not checked: needs the C module duo, whose four.jac this is the annex of -->
```jac
impl Stock.doubled -> i32 {
    return self.total() * 2;
}

impl Stock.bump(n: i32) {
    self.add(n);
}

impl Stock.scaled(k: i32) -> i32 {
    return k * 3;
}
```

- **The module's shim defines the member for C++** (`int duo::Stock::doubled() const { ... }`),
  from the member's own declaration, as a call of an entry of the interface's that takes the
  object, makes its handle and calls the `impl`. The member's symbol, its calling convention and
  the rest are C++'s compiler's to make, for each target. Which members those are is read from
  the `impl`s of the Jac modules of the table, and nothing lists them; a member the header
  defines already is no member an `impl` defines (E2016). Where
  [`neojac port`](port-cxx.md) ports a source that defines members of such a class, it tells the
  reading which members the source defines before the Jac is written, so the interface it reads
  declares each as the module it writes will see it, and the `impl` it writes takes its head from
  that declaration.
- **A Jac call of the member is the interface's call, through C++**, whichever side defines
  it, the `impl`'s own calls of it among them: `self.doubled()` runs C++'s `Stock::doubled`,
  which the shim defines as the call of the `impl`.
- **The class's private and protected members are the `impl`'s, as they are any member's of the
  class.** The interface of a header of a C++ module with sources (a table that says
  `language = "c++"` and lists sources or Jac modules) gives its classes' private and protected
  fields, member functions (static ones among them) and the types they name as it gives public
  ones, marked [`:priv` and `:prot`](../language/access.md): `has:priv held: i32`,
  `def:priv bonus(n: i32) -> i32`, so `impl Stock.refill(n: i32) { self.held = self.held +
  self.bonus(n); }` is C++'s `void Stock::refill(int n) { held = held + bonus(n); }`. The module's
  shim, which holds the members' definitions and which only neojac's Clang compiles, is compiled
  with access checks off (`-fno-access-control`). Jac checks those marks as it checks any, which
  within a program is not at all ([Inside one program](../language/access.md#inside-one-program)).
  A header library's private and protected members stay unbound: a program is no member of a
  library's class. Within a C++ module with sources, an implementation of the class or of
  a class it explicitly names as a friend in the same binding may call its private or
  protected destructor. In those members, `adopt(r)` performs the work of `delete r;`.
  Other callers still get [E1336](../reference/diagnostics/e13-2.md#e1336).
- A member with a single unconditional final `delete p;` takes `p` as `own` and uses `del p;`.
  When a retained class pointer is deleted on only some paths, the member takes a raw handle
  and uses `adopt(p);` where C++ deletes the object. On an early return the caller can still
  hold the same handle. Jac callers must pass a raw handle and account for any paths that
  leave the object live ([E1334](../reference/diagnostics/e13-2.md#e1334)).
- **A virtual or overriding member is the same**: C++ calls it through its class's table of
  virtual members, a call through a base's pointer or reference among them, and so does a Jac
  call of it on a handle whose object is of a class deriving it. A class's key function (its
  first virtual member that is not inline and not pure) defined so has its table emitted where
  the shim defines it, as C++ emits it where any source defines it.
- **An operator the header declares is an `impl` under the name the interface gives it**
  ([above](#what-jac-uses-of-c)): `int operator()(int k) const;` is
  `impl Stock.op_call(k: i32) -> i32 { ... }`, `bool operator==(const Stock &o) const;`
  `impl Stock.op_eq(o: &Stock) -> bool { ... }`, and the shim defines `Stock::operator()` and
  `Stock::operator==` as their calls. A Jac call of one is by that name (`s.op_call(i32(3))`),
  as of any operator of a C++ class.
- **A destructor the header declares is `impl Bin.destroy { ... }`**, its body: the shim
  defines `Bin::~Bin()` as the call of the `impl`, and C++ ends the object's members and its
  bases after it, as after any destructor's body, wherever the object ends.
- **A constructor the header declares is `impl Bin.init(k: i32) { ... }`**, named as `make`'s
  overloads are, with `init` for `make` (`init_i32` beside `init_i32_i32`), as a class deriving
  a C++ class names them ([above](#a-jac-class-deriving-a-c-class)). **Its opening statements
  are the constructor's initialisers**: `super.init(args)` first, for C++'s `: Base(args)`, named
  as a class deriving the base names its constructors (`super.init_i32(k * 10)`), then
  `self.f = value` for the members it initialises, in the order the class declares them. **A
  class of several bases gives each its arguments in the order it lists them**: `super.init` is
  the first base's, and any other base's constructor is run on the object through its class,
  `Base.init(self, args)`, as Jac runs one class's version of a method
  ([Methods](../language/methods.md)): `Both::Both(int id, int w) : Wrap(id + 1), Rail(w * 2),
  seen_(id) {}` is `impl Both.init(id: i32, w: i32) { super.init(id + 1); Rail.init(self, w * 2);
  self.seen_ = id; }`, and a constructor that gives only its second base arguments opens with
  `Rail.init(self, w * 2);`, C++ making the first with its constructor that takes none. A
  member of a class given arguments is `self.f = T.make_<types>(args)` (`self.a =
  Tick.make_i32(k)`), or `self.f = T()` for its default constructor; any other value is the
  member's (a member of a class given an object of its own class copies it). The shim writes them
  after the constructor's colon, each argument computed by a Jac entry given the constructor's
  parameters and the object as far as it is made (`self.b = Tick.make_i32_i32(k, self.a.v + 2)`
  reads `a`, made before `b`), so C++ makes the base and each member once, in place and in its own
  order, as it makes them for a constructor of C++'s; it then calls the rest of the `impl`. The
  first statement that is neither, or that names a base or a member out of the class's order or
  a second time, begins the rest, where `self.f = value` assigns and a base's construction is an
  [E2391](../reference/diagnostics/e23.md#e2391). C++ has made the base by then. A `const` member and a reference member
  of a class (`has r: Tick`, a field with no setter, as any member of a class is) are given their
  value there and nowhere else: an assignment to either in the rest is
  [E1005](../reference/diagnostics/e10-1.md#e1005). An argument the crossing cannot carry is E5133
  where the `impl` stands, saying which initialiser. A virtual base given arguments is refused. A constructor of an abstract class is defined the same way, by the
  name a Jac class deriving it calls it (`init`, or `init_<types>` beside another): C++'s derived
  constructors run it, and nothing makes an object of the class alone.
- **A constructor that delegates to another of its class opens with `self.init_X(args)`**, the
  class's own constructor by the name its `impl` has, as `super.init_X(args)` is a base's:
  `Pack::Pack(double scale) : Pack(static_cast<int>(scale * 3), 7) { w += 1; }` is
  `impl Pack.init_f64(scale: float) { self.init_i32_i32(i32(scale * 3.0), 7); self.w += 1; }`.
  The shim writes it after the constructor's colon as the delegation, each argument computed by
  a Jac entry given the constructor's parameters (no member is made yet); the rest of the `impl`
  is the body, run after the constructor it delegates to has run whole. It stands alone, as in
  C++: nothing after it is an initialiser (`self.f = value` there assigns), and an `impl` that
  gives a base or a member its initialiser before it is E5133 where the `impl` stands; a
  `super.init` after it is the error a second `super.init` is.
- **Its parameters and its result cross as they do into a Jac method that overrides a C++
  virtual method** ([above](#a-jac-class-deriving-a-c-class)): numbers, pointers, C strings,
  enums, C records by value and classes in, nothing, a number, a pointer, an enum, a C record by
  value (`super.init_i32_duo__Span(3, h.span)` gives the base the record `h.span` is, as an
  initialiser's argument), a class by value, or a pointer or
  a reference to a class out. A pointer or a reference to a class is, in Jac, what the interface
  gives such a result of a member C++ defines, a handle that does not own its object
  (`impl Stock.spare_lot -> Lot | None { return self.spare; }` for `Lot *spare_lot();`,
  `impl Stock.again -> Stock { return self; }` for `Stock &again();`): C++ is given the address
  of the handle's object, and `None` is the null pointer. It owns nothing, as in the C++.
  An enum, scoped or not, of the module's headers or of a library's, is its integer made the
  open enum (`impl Stock.regrade(g: Grade) -> Grade` is C++'s
  `Grade Stock::regrade(Grade g) const`). A class by value that C++ copies and ends as plain
  bytes is moved into C++'s result once and the Jac side's object then ends. Any other, a class
  whose copy, move or end the program defines, is made in the place C++'s caller gives, as C++
  makes it, with no move and no second end: each `return` gives an object made there, by a
  constructor (`impl Stock.lotted(l: &Lot) -> own Lot { return Lot.make(self.total() + l.n); }`
  makes one `Lot`, in C++'s result) or by a call that gives the class by value, including a
  virtual call, or by a conditional whose two arms are each one (`return Lot.make(1) if ok
  else Lot.make(2);`, the arm taken made there), or it gives an owned local, which the class's
  move constructor moves there; every local of the member, the one moved from among them, then
  ends as C++ ends them, in the reverse of the order they were declared in. A `return` of
  anything else is
  [E5281](../reference/diagnostics/e51-2.md#e5281) where it stands. For a module function
  that other Jac code calls directly, use
  [`@cxx_placed`](../language/decorators.md) with `-> own T` to forward the caller's result
  storage through that function. A call without a destination gets an owned object.
  The interface declares a member that gives back a class by value `-> own T`, whichever side
  defines it, since a Jac caller cannot tell which, and the `impl` restates it (W3010
  otherwise), as a Jac override of such a virtual member does
  ([E2199](../reference/diagnostics/e21-2.md#e2199) otherwise): it gives an owner what it made, and a `return` of a place it does not make
  (`self`, a field, a parameter) is [E1637](../reference/diagnostics/e16.md#e1637) where the
  `return` stands. No copy is added: C++'s `return *this;` is `return self.__copy__();`. A class
  taken by value is a mutable borrow of C++'s parameter object for the call, `&mut T`, in the
  declaration and in the `impl` (`impl Tag.tilt(s: &mut Stock) -> i32` is C++'s
  `int Tag::tilt(Stock s)`): C++ made that object from the caller's argument and ends it, so it
  is the member's own for the call, and the body may change it as a C++ body may, the caller's
  object untouched. A `T&&` parameter is lent the same way, `&mut T`
  (`Span2::Span2(Span2 &&o) noexcept` is `impl Span2.init_move(o: &mut Span2)`): the body may
  change it, and what is left of it is the caller's to end. A member with any other type, or whose result is a class that can be neither
  moved nor copied, is E5133 where its `impl` stands, saying the type.
- **A `const char *` parameter is `ptr[i8]`**, in the member's declaration and in its `impl`:
  the pointer C++ passed, alive as long as C++ keeps it so. Nothing is copied on the way in, so
  a `std::string_view` the `impl` makes of it and keeps names C++'s characters, as in the C++
  (`void Tag::relabel(const char *name) { label = std::string_view(name); }` is `impl
  Tag.relabel(name: ptr[i8]) { ... }`). A Jac caller of the member gives a `ptr[i8]`
  (`t.relabel(ptr[i8]("named"))`); the conversions from `str` and `bytes` are a member's that C++
  defines, where the shim makes the bytes for the call.
  A function a header declares that a Jac module defines takes it the same way: `int
  family_of(int family, const char *address)` is `impl family_of(family: i32, address: ptr[i8])
  -> i32`, given the pointer its C++ caller passed, the null one too.
- **A pointer parameter whose object the `impl` ends is `own`**: `void Disposer::operator()(Gadget
  *g) const;`, a `std::unique_ptr`'s deleter, is `impl Disposer.op_call(g: own Gadget | None) {
  ...; del g; }`. C++'s pointer is given to the `impl` as an owner, and `del` (or the owner's
  end) runs the class's destructor and frees it as C++'s `delete` does. The member's declaration
  carries the `own`, so a Jac caller of it hands an owner over. [`neojac port`](port-cxx.md)
  writes it where the body deletes the parameter in a statement of the body itself, as its last
  use of it, with no `return`, `goto` or `throw` in the body, and refuses a `delete` of a
  parameter that does not end it on every path.
- **The standard library's smart pointers take and give their object as their contract says.**
  The standard library has no table of its own, so its contract is stated once, where neojac
  makes its interface: a `std::unique_ptr`'s and a `std::shared_ptr`'s constructor from a
  pointer and their `reset(pointer)` take the object they are given, and `std::unique_ptr`'s
  `release()` gives it up. The interface writes the pointer parameter `own`
  (`std_unique_ptr[Agent, Deleter].make_Agent(__p: own Agent | None)`), so a Jac caller hands its
  owner over and C++ ends the object, by the class's deleter; and `release()` is
  `-> own T | None`, an owner of what C++ let go. A `new` of a class that stays C++'s is such an
  owner in what [`neojac port`](port-cxx.md) writes (`agent: own Legacy = Legacy.make();`).
- **A header and a source of one stem, in one directory of the module, are one module**,
  `duo.tag` for `tag.h` and `tag.cpp`, before the source is ported and after. Ported, the module
  is the header's classes, enums and class templates, which stay C++'s while a source that is
  still C++ includes the header, and `tag.jac`'s own declarations: the `impl`s of the header's
  classes' members stand in `tag.jac`'s annex (`impl Tag.grade -> Grade { return self.g; }`) and
  match the header's declarations as an `impl` matches a declaration of its own module, with no
  wire, and a consumer's wire from `duo.tag` is as it was (`duo.tag --> duo.one { Tag }` for a
  source that stays C++). A name the header holds that `tag.jac` declares again is
  [E2036](../reference/diagnostics/e20-1.md#e2036). A header no other source includes is the
  source's own, and its classes are the source's.
- **The kept header, `<stem>.kept.h` beside `<stem>.jac`, is a header of that module too**, as
  its stem header is: [`neojac port`](port-cxx.md) writes it when a source defines a class it
  does not write as a Jac class (more than one base, a base that is a class template's instance,
  a member template), and keeps the class C++'s there. Only the module's shim includes it; no
  other source does, so its classes stay private to the module as they were to the source. It
  holds the source's own text, cut: the source's preprocessor lines, the namespaces around what
  is kept, its `using` declarations, each class that stays with what it names of the file (an
  enum, an alias, a constant, a class it needs complete, a class it names by pointer declared
  ahead), and each member function's body cut to a `;`, which the module's `impl` defines as for
  any class a header of the module declares. A template, a member a macro writes, and a
  `constexpr`, `= default` or `= delete` member stay whole, in C++. A constant of a number at a
  namespace's scope in a header of the module (`const int kBase = 2;`) is a global of its value
  in the header's interface, as a C header's `static const` is, and the module binds it with
  the header's classes.
  When `use.cpp` includes `local.h` and both files port, `use.kept.h` can include
  `local.kept.h` where the original include stood. This lets the retained declarations use
  macros, names and types from the header. An inline function translated to Jac has one
  implementation. The generated C++ shim calls it without including the original body.
  Sources still compiled as C++ can continue to include `local.h`.
  If a retained member template calls a file-local helper, port keeps the helper and the
  file-local numeric storage it uses in this header. For example, a retained function that
  increments `static int count;` and a Jac caller that reads the counter use one address
  supplied by the source's shim. A second source that declares its own counter has separate
  storage.
  A class the source declared in a namespace with no name stays in one there, and the module
  names it by the scope around it (`duo::Watch`), which is how C++ names it in the one unit that
  includes the kept header: an instance of a header's template over it
  (`Holder<Dial, Watch>`), a pointer to its member a template is made with
  (`holder_of[Watch.dial_](d)`) and a function type that names it are spelled so, and made as
  for any class of the module.
- **A function a header declares is defined in Jac by a `def` that a wire names**: a `def` of a
  Jac module of the C module's `jac` list that the archwire wires into the header's module, naming
  the function (`duo.five --> duo.stock { fived }`: `five.jac`'s `def fived(n: i32) -> i32` is
  `stock.h`'s `int fived(int n);`, while the wire into a source that calls it stays
  `duo.stock --> duo.one { ..., fived, ... }`). The Jac module of the header's own stem
  (`stock.jac` beside `stock.h`) is one module with it and needs no wire, for that header's own
  declarations alone. A `def` of another module with no such wire defines nothing of the
  header's, whatever its name; and a wire from a Jac module none of whose files defines the name
  it gives binds nothing and is unused, as any other wire whose name the module does not use
  (E1147). A function that only a source staying C++ declares, for itself (`namespace duo { int
  sixfold(int n); }` in `one.cpp`), is defined the same way, by the wire into that source's
  module (`duo.six --> duo.one { sixfold }`): the C module's shim writes the source's
  declaration, in its namespaces, after the headers the source includes, and defines the
  function for C++ as the call of that `def`. `neojac port` writes the wire when it ports a
  source that defines a function a header of another stem, or a source that stays C++,
  declares; `neojac fmt --fix` does not add one. The
  module's shim defines the function
  for C++ from the header's declaration (`int duo::fived(int a0) { ... }`), as the call of the Jac
  function through an entry of the interface's, as for a member: its namespace, its overloads
  (each defined by the `def` of its interface name, `twice_i32`), its default arguments and its
  linkage are C++'s. A Jac call of it calls the `def`. A function template, and a `static` or
  `inline` function a header defines, are the header's own and not defined so.
- **A library's class, enum or class template is one Jac type whichever unit of the module
  reads it**: a header of the module that names one (`Notch notched(Notch k) const;` of a header
  library `meter`'s `Notch`, `meter::Pitch toned(Tone t) const;` of its enums) binds it from the
  library's module, as a Jac module wired from the library does, and declares none of its own, so
  `impl Stock.notched(k: &Notch) -> own Notch { ... }` and a ported caller's
  `s.toned(Tone.Low)` take and give the types every module of the program has. A unit that reads
  such a type otherwise than the library's own reading does (a define of its source changes its
  members) is [E5133](../reference/diagnostics/e51.md#e5133) where the type is wired, naming the
  two. Two readings are compared on what both bind: the class itself, its bases, its fields and
  each member function by its symbol. A member one of them binds and the other does not (an
  overload taking a template's instance only one of them reaches, `made(Tray<int> *)` beside
  `made(int)`) is no difference.
- **A class a unit declares and does not define** (`class Stock;` in a header a source includes
  without `stock.h`) is, by pointer or by reference, the class the module's header that defines it
  holds, one Jac type with it: `Stock * held() const` is `def held -> Stock | None`, the handle
  of `duo.stock`'s `Stock`. Nothing that needs its size or its members is read where it is only
  declared: a function that takes or gives it by value there is left out. A header's module is
  read through a unit whose own headers reach the header, never through a source another
  source's unit compiles beside them.
- **A C unit can complete a header's forward declaration in Jac.** When a header only
  declares `struct discount_s`, a top-level `struct discount_s` in that unit's Jac module
  gives the type of a header field such as `const struct discount_s *rate`. Jac reads
  `rate[0]` using the fields of that struct. A union can complete a union tag in the same
  way. A caller can still pass a record containing that pointer when only the callee
  defines the tag. The caller sees an opaque pointer. If different units give the tag
  distinct Jac definitions, their enclosing records stay distinct. When a Jac module
  provides the record, a consumer sees its own completion on field reads and writes
  only where Clang finds the declaration in that provider's header for the consumer's
  translation unit. Changing the headers the unit reads also changes the types it sees.
  A tag without a definition stays opaque. A record with a definition whose layout
  Clang cannot expose remains opaque too.
- **A record a C header of the module only names is that class too**, in the header's C
  declarations as in its C++ ones: with `typedef struct env__ *env;` in a C header and
  `struct env__` a class another header of the module defines, `env made(int v);` is
  `def made(v: i32) -> env__ | None`, the handle of that class, whose members are called through
  it, and the unit declares no opaque record `env__` of its own beside it. In a C record's field
  or a C function pointer's signature such a pointer is the class's address and no more, `ptr`,
  as a pointer to any C++ class is there: `int (*cb)(env e, int x);` is
  `cb: Callable[[ptr, i32], i32] | None`. A record no header of the module defines stays C's
  opaque record, `ptr[seal__]`, as Node-API's records are to an addon.
- **[`neojac port`](port-cxx.md) writes these `impl`s** from a source of the module that defines
  members of a class of one of its headers, and lists the Jac module in the table's `jac`.
- **A member an `impl` and a source of the module that stays C++ both define**, or a function a
  `def` and such a source both define, is [E2384](../reference/diagnostics/e23.md#e2384) where
  the Jac defines it, naming the source: the uses' reading of each source records the members it
  defines outside their class and the functions it defines.

## Wiring C modules

In a project with an `archwire.jac`, wires connect C modules as they connect Jac modules (see
[Import wiring](../language/modules-wiring.md), `neojac docs graph import`).

A C module of the project's own is wired by its files:

- **A C file to Jac** (`shapes.shapes ++> main { point, point_add }`): binds those names in the
  Jac module, as `import from` does. The provider is the file that gives the name: the source that
  defines a function or a variable, whichever header declares it, and the file that holds a type,
  an enumerator or a macro. A name another file gives is E1145. An include wire
  (`include shapes.shapes ++> parts { point_add }`) binds them as the wire does, and the Jac
  module gives them on to the modules it is wired to, as an include of a Jac module's names
  does. A C file is wired by name: a wire of one whole (`include shapes.shapes ++> parts;`) is
  E5090.
- **A C file to a C file** (`shapes.shapes --> geom.geom { shape }`): declares what `geom.c` uses of
  `shapes.h`, which Clang holds to the sources ([A C module's files](#a-c-modules-files)). The
  other module is in every program the one that holds `geom.c` is in. No wire gives a module of
  the project an include path: its table's `include` names every directory its sources read
  headers from, outside its own directory too (`include = ["../Include"]`).
- A wire from the module itself (`shapes ++> main { point }`, `shapes ++> geom;`) is E1576, whose
  message gives the wires to write in its place.

A library of headers alone, a table with no `sources` (a header-only library, or headers over
archives built elsewhere), is found the same wherever its table stands: a table of `jac.toml` or a
`cmodule.toml` of its own in the project's tree. Its headers are modules either way, and a wire
names the header that gives a name, quoted where a part of its path is no Jac name
(`"kit/kit-c/plain" ++> app.use { plain_thrice }`). Where its table lists its headers, those
alone are its modules: what a header it does not list declares or defines is the listed
header's that brings that header in first, for a C file's wires as for port
(`napi-inl.h`'s functions are `napi.h`'s, [above](#what-jac-uses-of-c)). A header under its
directory that it does not list and that no listed header includes is a module of its own,
its header's: a wire names what it declares from it (`"meter/meter-lone" ++> duo.one { Lone }`,
`tally.extra ++> app.use { extra_twice }`), nothing it declares is asked of the library's
module, and a translation unit that includes it declares its classes as it would a header of
no library's.

A C module with sources whose table is a `cmodule.toml` of its own that `jac.toml` does not hold,
nested under another module's directory (a library vendored with its sources, as Node's
`deps/uv`), has its headers as modules too, each named by its path, dotted where every part of
it is a Jac name and quoted where one is not, whether its table lists headers or not. A wire from
one of them (`node.deps.uv.include.uv --> node.src.tcp_wrap { uv_tcp_t }`) declares what a source
of the enclosing module uses of it, binds the names into a Jac module as `++>`, and puts the
library in every program the consumer is in, as a wire from any C file of a module does.

A dependency is wired whole, and so is a crate:

- **C to Jac** (`zlib ++> main { crc32 }`): binds those names in the Jac module.
- **C to C** (`zlib ++> png;`): `png`'s sources may include `zlib`'s headers, `zlib` is built into
  every program `png` is in, and `png`'s interface uses `zlib`'s records rather than declaring its
  own.
- **Rust to C** (`tally ++> geom;`): links the crate into every program the C module is in, where
  the C module's code calls its `extern "C"` functions by name. See
  [Rust modules](rust-modules.md).

A C module takes another C module's interface and a Rust module whole, and a Jac module's
functions by name ([Calling Jac from C](#calling-jac-from-c)): a wire of a whole Jac module into
it, or one naming items of a Rust module, is E5136. A Jac module importing a C module of its
own top-level package must use a wire (E1144); across top-level packages, an import is governed by
the edge rules as any other.

## Calling Jac from C

A C module calls a Jac function as it calls any C function, once a wire gives it the function:

- **into a C module of the project's own**, by its file, declared as the C file's own use
  (`jhelp --> shapes.shapes { jhelp_calls, jhelp_scale }`), since the C source writes the calls;
- **into a dependency C module**, whole (`helper ++> c { helper_value }`).

<!-- example: not checked: needs the C module shapes and the archwire.jac that wires jhelp into it -->
```jac
"""The Jac functions the C module shapes calls: a scaling, and the count of its calls."""

glob calls: list[int] = [0];

def:pub jhelp_scale(x: float, times: i32, seen: ptr[int]) -> float {
    calls[0] += 1;
    seen[0] = 10;
    return x * float(times);
}

def:pub jhelp_calls -> int {
    return calls[0];
}
```

neojac writes the header `jac/jhelp.h`, which declares exactly the functions the wires give that
C module, before Clang reads any of its files (for a Jac module a C module's table lists, those
no header of its C module declares, below):

```c
int64_t jhelp_calls(void);
double jhelp_scale(double, int32_t, int64_t *);
```

and `shapes.c` includes it:

```c
#include "jac/jhelp.h"

double shapes_jac_scaled(double x, int32_t *calls) {
    int64_t seen = 0;
    double out = jhelp_scale(x, 3, &seen);
    *calls = (int32_t)(seen + jhelp_calls());
    return out;
}
```

- **The named functions are C functions of the program** of those names, as a wire into a crate
  makes them. A C file's use of one is held to its wires as any import of C is (E1575, E1147).
- **A function C calls takes and gives** `int`, `i8` to `u64`, `isize`, `usize`, `i128`, `u128`, `float`, `f32`
  and `ptr[...]`, a tagged C record or union by value, and the plain numeric structs below.
  A pointer to anything except a number or one of these structs is `void *` in the header. The header spells `isize` as `intptr_t` and `usize` as `uintptr_t`,
  each the width of a pointer on the target. A C caller with a header that describes a ported Jac struct
  passes and receives the struct by value, including arrays of plain structs in its fields.
  The target's C calling convention applies (`def:pub moved(p: point, step: float) -> point` is
  `struct point moved(struct point, double);`), and is neither generic nor
  `async` (E1249). It also takes a `Callable[[P, ...], R]` of those types, a function pointer:
  `def:pub twice_with(f: Callable[[int], int], x: int) -> int` is
  `int64_t twice_with(int64_t (*)(int64_t), int64_t);` in the header, and calls what C passed
  as C's function, `f(f(x))`. `ptr(f)` is the address C passed (see
  [Callbacks](c-libraries.md#callbacks)). An `i128` or a `u128` is `__int128` or
  `unsigned __int128` in the header, passed whole as the target's C calling convention passes it
  (`def:pub tripled(x: u128) -> u128` is `unsigned __int128 tripled(unsigned __int128);`).
  On `windows-x86_64`, the caller passes a pointer to a 16-byte-aligned copy and the result
  comes back in a vector register. A wire cannot expose a 128-bit Jac global as C data
  (E1237) because Jac stores the integer in a separate cell.
- **A plain numeric Jac struct** declared alongside a function can cross by value or by
  address. For `struct Pair { has tag: u8, amount: float; }` and a function `adjust` that
  takes and returns `Pair`, the generated header defines `struct Pair` with fields
  `uint8_t tag;` and `double amount;`. A C file using both names from the header declares both
  on its wire, for example `words --> m.s { Pair, adjust }`. A caller declaring its own
  `struct Pair` and prototype takes only `adjust` from the Jac module. neojac checks the
  prototype Clang read for the target, including field types, offsets, size, alignment and the
  calling convention (E1249). Use named, naturally aligned fields of integers up to 64 bits,
  `f32` or `float`. Generic structs, bitfields and custom packing or alignment are excluded.
- **The header of a Jac module that replaces a C source** (one a C module's table lists under
  `jac`) declares only what no header of its C module declares, whether or not the source
  included that header: those headers are what the module's C goes on including, and they
  already declare what the source defined, which the header repeating could only disagree with. A record what is left takes or gives is
  spelled as its header spells it, `struct <tag>`, or the typedef that alone names a record with
  no tag (`PyStatus`, `span`), and that header is included: `int32_t span_width(span);` after
  `#include "scale.h"`. A record no name of C spells is E1237 or E1249.
- **An exception a named function raises** cannot reach C. The function returns 0 (a float
  function 0.0) and the exception's traceback is printed on standard error. Called while a
  callback's exception waits for C to return, it runs as at any other time, and leaves that
  exception to be raised ([A callback that raises](c-libraries.md#a-callback-that-raises)).
- **A header beside a Jac module of its stem** (`cpu.h` beside `cpu.jac`) is that module's face to
  C: a C use of a name it declares is a use of the Jac module. This is how a C file that
  [`neojac port`](../toolchain/port.md#in-a-project) made Jac is still called by the C of its
  module that stays; port moves the header to `replaced-by-neojac/` with its source once no C
  that stays reads it. What the header declares and the Jac module does not define (a
  `static inline` function, a function another source of the C module defines, a record of its
  own) the Jac module names as its own, with no wire.
- **A C module built into a shared library** cannot call the program's Jac (E5183): a C module
  that calls Jac is linked into the program.
- **The face header may give C macros of its own**: a wire from the Jac module into a C file
  names them beside the module's functions (`native.count --> native.unity { TWICE_BY, twice }`
  where `count.h` beside `count.jac` defines `TWICE_BY`). Port checks the remaining C files
  with their new includes. A macro a header saw only through the translated source's includes
  can now come from the Jac unit's header prelude. Port drops that name from the wire when
  Clang confirms that no remaining file takes it there. A name neither the module nor its
  face gives is E1145.

### C data a Jac module gives C

A `glob` a Jac module declares in `import from c` is C data of the program, and a wire gives it to
C as it gives a function: `jac/<module>.h` declares it `extern`, and the C files read and assign
the one variable the Jac module does. It is declared there whichever header of a C module declares
it `extern` too (`import from c { glob ninefold: i32 = 9; }` for `duo/stock.h`'s
`extern int ninefold;`, with the wire `duo.other --> duo.stock { ninefold }`): a `glob` with a
value in an import from any other module is
[E2387](../reference/diagnostics/e23.md#e2387), since an import takes a name its module defines.

<!-- example: not checked: needs the C module calc and the archwire.jac that wires knobs into it -->
```jac
"""The bias and the scale the C module calc reads of Jac."""

import from c {
    glob bias: float = 0.25;
}

def:pub scale(x: float) -> float {
    return x * 2.0;
}
```

with `knobs --> calc.calc { bias, scale }` in `archwire.jac`, `jac/knobs.h` holds

```c
extern double bias;
double scale(double);
```

and `calc.c`'s `return scale(x) + bias;` gives `2.25` for `1.0`. C data a wire gives C is of
`int`, `i8` to `u64`, `float`, `f32`, `ptr[...]` or a C record or union with a tag, which the
header declares by its tag (E1237). One that is `@thread_local` is `extern _Thread_local` there.
The header is written before the program is checked, from the declarations as written, so the
facts of `jaclang.comptime` that a header states stand on a declaration a wire gives C as
themselves: a decorator of the program's own there is E2347.

A `glob` of C plain data whose value is made of constants, of `addressof` of other globs and of
named functions given to a C record's function pointer fields is **static data**: it has its
value before any code runs, at the symbol C names, as a C static initializer has. So a ported
CPython type object, `glob PyBool_Type: _typeobject = _typeobject(...)`, is there for the C
that takes its address, whenever that C runs.

An extension module of Python whose C calls Jac is built the same way: with
`counted --> csrc.spam { counted_words }` in `archwire.jac`, `csrc/spam.c` keeps its
`PyInit__spam` and calls `counted_words`, and `neojac build pyproject.toml` builds the extension
with the Jac and the runtime linked in ([Python](python.md#a-python-project-of-the-repository)).

## A C module's files

A C module of the project's own is what its table builds, and its files are modules of the project
besides: `geom/geom.c` with `geom/geom.h`, the header of its name, is `geom.geom`, and
`shapes/private/circle.h`, a header no source has the name of, is `shapes.private.circle`. Where
one file uses what another declares, a `-->` wire says so, as for a file in any other language
([Declared wires](../language/modules-wiring.md#declared-wires---)):

<!-- example: not checked: a graph import block is valid only in a file named archwire.jac, beside the modules it wires -->
```jac
graph import {
    shapes.shapes --> geom.geom { SHAPE_SQUARE, shape }
    shapes.private.circle --> shapes.shapes { SHAPES_CIRCLE_FACTOR }
}
```

`geom.c` uses the type `shape` and the enumerator `SHAPE_SQUARE` that `shapes.h` declares, and
`shapes.c` the macro `SHAPES_CIRCLE_FACTOR` of `private/circle.h`.

- Clang reads each of the module's sources as it compiles it, for every platform neojac builds C
  for, since each compiles code the others do not. An import is a use Clang resolved: of a
  function, a variable, a type (a `struct`, a `union`, an `enum`, a `typedef`), an enumerator or
  a macro. An `#include` is not one: it names a header, and says nothing of which file the code
  comes from.
- A function or a variable belongs to the file that defines it, whichever header declares it. A
  type, an enumerator and a macro belong to the file that holds them.
  When you add a C caller after porting a source, run `neojac fmt --fix archwire.jac`.
  For each target, the compiler looks up the function or data symbol among the C sources
  and the Jac replacements listed for that target. For example, if `api.h` declares
  `int advance(int);` and `part.jac` defines it, the call in `driver.c` needs
  `m.part --> m.driver { advance }`. A file-local C function becomes a private definition
  in the Jac replacement. The lookup skips private definitions and requires a unique
  Jac provider to infer a wire.
- An include inside a C function contributes statements to each function that includes it.
  A block-local `static` variable keeps its value across calls. When two sources include
  the same fragment, port keeps the file available to the remaining C source. Porting both
  sources together moves the fragment once when no reader needs it.
- **A header under the include path of a C module wired whole into the module is that
  module's**: a directory of its own, or one its table's `include` names (through `{lib}` too).
  What a ported source uses of such a header, a record, a function, a `static inline` function,
  a global, a `static const` datum or a macro's value, is named from that module by the wire
  (`capi ++> native.probe { Runtime, runtime_main }`) and bound from the Jac module's translation
  unit, its files table's `headers`; port lays none of it out again. A header is asked three
  questions, in this order: whether it is the project's own, whether a module wired whole into
  the file's gives it, and only then it is a system's, whose records alone port lays out.
- **`headers` and a files table's `headers` are two things.** A table's `headers` is the module's
  interface, what a Jac program may import of it by name; a module that lists none (one that is
  only an interpreter's archives and include directories) still gives its headers to a C file it
  is wired into, and to the Jac ported from that file. A files table's `headers` is one
  translation unit's prelude: what a source included, in order, under what it defined first
  (`defines = ["Py_BUILD_CORE"]`), since what a header declares depends on that.
- When port moves a C++ header into Jac, the file's `functions` list preserves the qualified
  names and symbols of its free functions. Suppose two headers declare `duo::counted` and
  `other::counted`. Porting the second header keeps the first function available under
  `duo_counted` to callers translated earlier. Declarations with the same symbol count once.
  The file's target tables carry declarations specific to each platform.
- A C++ Jac file can supply storage for a constant that its header initializes in the class.
  For example, when a file defines `const int kit::Limits::count;` and the header declares
  `static const int count = 73;`, port records `static_members = ["kit::Limits::count"]`
  under that file's `[files]` entry. The C++ compiler reads its `headers` and compiles one
  definition with the member's declared type. A C++ consumer can take its address. An inline
  member, including a `constexpr` member in C++17 or later, already has a definition in the
  header and needs no entry.
- A name each platform defines in a file of its own, `heap_info` in `arch/linux/heap.c` and in
  `arch/osx/heap.c`, is wired from each: a use belongs to the file that defines the name for
  the platform the use was read for. Where a platform has no file that defines it, the use is
  of the header that declares it. A Jac module that replaces a source defines a name on the
  platforms whose table lists it under `jac`, in the variant that platform builds
  (`linux.linux.aarch64.jac` beside `linux.jac`), and nowhere else.
- A Jac module that replaces a source is read as the translation unit its source was: its
  `headers`, in their order, each macro where it stood, under its flags. What those headers
  use of each other there is the module's still, so porting a source leaves the wires between
  the files that stay as they were.
- A platform's sources that this machine cannot read are not read: macOS's that use a framework
  the toolchain carries no headers of (IOKit), on a machine without the macOS SDK. What such a
  file gives is then not known there, so wires written on one system may not hold on another
  for those files.
- A C module is the project's own where `jac.toml` holds its table (`[c."geom"]`). One with a
  `cmodule.toml` that `jac.toml` does not hold is a dependency, one module whole, and so are a
  system's and a library's headers.
- These wires are checked by every command ([What a command judges](../language/modules-wiring.md#what-a-command-judges)), whether the program at hand uses the module or not, and mended by `neojac fmt --fix`.

## Declaring a C module's functions yourself

A module of another top-level package, or one that no `archwire.jac` governs (of no project, or of a project of fixtures), may also bind a C
module's functions by declaring them, in the form that binds a [C library](c-libraries.md). The
dotted name names the C module, which the program then builds. Under an `archwire.jac` this is a
dependency's form alone: for a C module of the project's own it is E1144, since a wire from the
file that defines a function brings it, declared in a header or not.

<!-- example: not checked: needs the C module ext/plain beside the program -->
```jac
import from ext.plain {
    def plain_twice(x: i32) -> i32;
    def plain_offset(x: int) -> int;
}

with entry {
    print(plain_twice(i32(21)), plain_offset(24));
}
```

- Where the headers declare the function, the declaration must agree with theirs: the same
  parameters, each of the same type and passed the same way, the same result, and variadic only
  if theirs is (E5145, whose message gives the headers' signature). A `const char *` parameter
  may be declared as any one of `str`, `bytes` and `bytearray`.
- A function no header declares, such as one only a source defines, is the declaration's alone
  to describe.
- A record the declarations name is their own, never the headers' record of that name; bind a
  function that takes or returns a record through a wire or an import of the module instead.
- A dotted name that names a C module binds it even where a [project library](c-libraries-linking.md#a-library-the-project-provides)
  of that name exists too.

## In a bare program

A [bare program](../apps/bare.md) has no C library and no runtime, and its C modules are
freestanding C, compiled into it:

- **The C is compiled for the program's target with the compiler's own headers and no C
  library's.** `<stdint.h>`, `<stddef.h>`, `<stdarg.h>` and the processor's intrinsics are there
  to include; `<stdio.h>` and `<stdlib.h>` are not.
- **It is linked into the program with nothing else.** What a C file calls is in the module's
  own files or in the program. A name that nothing defines is E5276, said of the file that needs
  it before the link is tried: `printf`, `malloc`, `strlen`. The program defines `memset`,
  `memcpy`, `memmove` and `memcmp`, which a C compiler may call for what C itself says.
- **Jac calls a function that takes and gives numbers, pointers and vectors**, by the
  platform's C convention. One that takes C's `...` is not called (E5090). A `str`, which is
  what a `const char *` result is and what a string literal is, and a record by value, are
  counted references, which a bare program has not (E1540): a bare program reads a C record's
  fields through a [struct](../language/structs.md) of its own that is laid out the same, by a
  pointer to it.
- **C calls the functions of Jac `archwire.jac` gives it** ([below](#calling-jac-from-c)), each
  a C function of the program by its name.
- **An inline module's code is the program's.** Its bitcode is linked into the program before
  it is optimized, so a call of a vendor's intrinsic is the instruction in a bare program too.
- **The module is its sources.** One that is C++, builds a shared library, or links libraries,
  archives or crates is refused (E5090).

## Building

- Each source compiles with the Clang in neojac to an object the link takes, as a C build compiles
  it, for the program's target.
- Clang's output is kept in the [store](../toolchain/store.md) under a key of what alone decides it: the Clang version, the command
  line and the content of every file the compilation read. The toolchain's and the project's
  directories enter the key as what they are, not where they are. So an unchanged file compiles
  once, for every neojac with the same Clang, every install of the toolchain and every copy of the
  project; a new neojac with the same Clang compiles no C again.
- C modules build for every target [`neojac cc`](c-and-cpp.md) builds for. In a build for
  `wasm32-wasi` (a [wasm space](../apps/hosts.md#wasm)) a module's C is compiled into the
  WebAssembly module and its archives are linked into it; what they leave undefined the page
  that hosts the module gives, by name. Two things of a module are refused there (E5090): C++,
  since no C++ runtime is built for the target, and `shared`, `prebuilt_shared` or `host`, since a
  WebAssembly module loads no library.
- **A C module's program builds for another platform** as a Jac program does:
  `neojac build <directory> -o <out> --target <platform>` compiles the module's sources with the
  Clang in neojac for that platform and links them with the platform's C runtime and start
  files, which every neojac carries ([build](../toolchain/build.md#--target-building-for-another-platform)).
  `{platform}` in its paths is that platform, so another platform's C libraries are found as a
  Jac program finds them, and the target tables read are that platform's; for Windows `.exe` is
  added to `<out>`. One table so builds a tool for each platform, from any:

  ```toml
  [c.launcher]
  sources = ["launcher.c"]

  [c.launcher.target.linux]
  ldflags = ["-s"]

  [c.launcher.target.windows]
  ldflags = ["-s"]
  ```

  ```sh
  neojac build launcher -o out/launcher                           # for this machine
  neojac build launcher -o out/launcher --target windows-x86_64   # out/launcher.exe, stripped
  ```

  An extension module built from a C module is built for this system alone (E5090).
- `neojac build --c-archive` writes a program's C modules as one static library for another build
  system to link; see [Building programs](../toolchain/build.md) (`neojac docs build`).

## What goes wrong

| Code | Cause |
|---|---|
| E5132 | The manifest has a key neojac does not know, a value of the wrong kind, a place other than `{lib}` and `{platform}` in a path, a files table's `include` that is no directory, `frameworks` outside `[target.darwin]` in a build for another operating system, a `platforms` that names no platform, or an `object` with a key that is a program's or a library's, or with no sources |
| E5134 | The interface headers do not compile; Clang's errors are printed first |
| E5135 | A source does not compile; Clang's errors are printed first |
| E5133 | The name is something the interface cannot express, and the message says what |
| E1145 | The headers declare no such name |
| E5145 | A declaration that disagrees with the headers |
| E2355 | A function that needs a feature of the processor, or a register for its vectors, that the processor the program is built for does not have |
| E5136 | A wire of a whole Jac module into a C module, or one naming items of a Rust module |
| E1249 | A Jac function a wire gives C takes or gives a type C cannot pass, or is generic or `async` |
| E5183 | A C module built into a shared library is given a Jac function by a wire |
| E5200 | The C++ instances of class templates Jac classes derive do not compile |
| E1144 | A Jac module imports its own package's C module instead of taking a wire, or declares the functions of a C module of the project's own |
| E1576 | A wire from a C module of the project's own, where its files are its modules |
| E5158 | A key of a C module's table in `jac.toml` of the wrong kind |
| E1001 | A C record given where another module's record of its tag, with other fields, is expected |
| E1237 | C data a Jac module gives C of a type C cannot read |
| E2347 | A decorator of the program's own on a declaration a wire gives C, where the header needs the facts as themselves |
| E2387 | A `glob` with a value in an import from a module other than `c`: a global a Jac module defines for C is declared in `import from c` |
| E1637 | A C++ value whose destructor runs code, taken from a managed place into an `own` binding |
| E1639 | A C++ function pointer received a bound method, a lambda with captures, or a function or explicit C pointer of another signature |
| E1335 | `held[D](b)` of a handle of a class `D` does not derive |
| E5090 | In a build for `wasm32-wasi`: a C++ module, or a C module's `shared`, `prebuilt_shared` or `host` library. In a bare program: those, a module that links libraries, archives or crates, and a call of a function that takes C's `...`. On macOS or Windows, an `object` of several sources |
| E5276 | In a bare program: a C file that calls what no file of the program defines |

`neojac docs E5133` prints any of these with its message.

## Differences from Python and from the reference design

- In Python, C code reaches a program as an extension module written against CPython's C API, or
  through `ctypes` or `cffi`. Here plain C is compiled into the program and called directly, with
  its types read from its headers.
- The reference design has no C modules.
