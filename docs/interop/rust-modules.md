---
description: Rust crates as modules of a Jac program - what a crate's interface gives Jac, Rust's own API used natively (std's types, a crate's items, generics, enums, traits a Jac struct conforms to, closures, panics, drops), calling back into Jac and C, how crates are compiled, kept in the store and linked into the one binary, and what goes wrong.
keywords: Rust module, crate, Cargo.toml, cargo_env, option_env!, extern "C", no_mangle, repr(C), native Rust import, std.collections, RustPanic, slice_bytes, slice_str, Slice, Rust slice, Rust iterator, rust.Result, Rust trait, Rust enum, Rust closure, Sized, PathBuf, io::ErrorKind, .cargo/config.toml, CARGO_INCREMENTAL, RUSTFLAGS, CARGO_ENCODED_RUSTFLAGS
---
# Rust modules

A directory holding a `Cargo.toml` is a Rust module: a crate that a program compiles with it and
imports as it imports a [C module](c-modules.md). In a project (a directory with a `jac.toml`) the
manifest is a table of `jac.toml`, `[cargo."<directory>"]`, which neojac writes as that file:
`neojac absorb <directory>` takes an existing one in ([Packages](../toolchain/packages.md#rust-crates-c-modules-and-python-projects)). `neojac build` compiles the crate, with its
dependencies, build scripts and procedural macros, and links it all into the one binary.

## The shortest example

`adder/Cargo.toml`:

```toml
[package]
name = "adder"
version = "0.1.0"
edition = "2024"
```

`adder/src/lib.rs`:

```rust
#[unsafe(no_mangle)]
pub extern "C" fn add(a: i64, b: i64) -> i64 {
    a + b
}
```

`main.jac`, beside `adder/`:

<!-- example: not checked: needs the Rust crate adder beside the program -->
```jac
import from adder { add }

with entry {
    print(add(2, 3));
}
```

```sh
neojac build main.jac -o main && ./main      # prints 5
```

No Rust needs installing: the toolchain carries cargo and rustc (see [Rust](rust.md),
`neojac docs Rust`). A crate in a subdirectory is named by its dotted path (`ws.ffi` for
`ws/ffi/Cargo.toml`), as any module is.

## What a crate gives Jac

A crate's interface is what rustdoc reads of it, in the types a [C library](c-libraries.md#types-in-a-declaration)
declaration takes:

| Rust | Jac |
|---|---|
| `#[unsafe(no_mangle)] pub extern "C" fn` | A function. `i64` is `int`, `u64` is `u64`, `i32` is `i32`, `f64` is `float`, `*const c_char` is `str`, another `*mut T` is `ptr[T]` (which also takes `&mut x`, and `None`) and another `*const T` is `ptr[T] \| &T` (which takes `&x` as well), an `extern "C" fn` pointer a `Callable` |
| `#[unsafe(no_mangle)] pub static` (or `static mut`) | A global, read in place |
| A naturally aligned `#[repr(C)] pub struct` with named C fields | A record, constructed by keyword and passed by value. A fixed field such as `[f64; 2]` is an inline `array[float, 2]`. |
| A `pub struct` that an `extern "C"` item names by pointer | An opaque record, held as `ptr[T]` |
| `pub const` of an integer type | An `int` constant |
| A `#[repr(i32)]` (or other integer) `enum`'s variants | `int` constants named as the variants |

A field with no C representation, a zero-length array, custom packing or explicit alignment
makes the record opaque. Jac can pass a pointer to such a record. Access its fields through
functions provided by the crate.

When [port](port-rust.md) translates a crate used from both C and Jac, C calls the translated
function with raw pointers. Jac keeps its local name for the function, including any alias in
the wire. A typed binding converts text and opaque handles at the Jac call. A null text result
becomes `None`. Rust's `*const i8` stays a byte pointer even on targets where `c_char` is signed.

```rust
use std::ffi::CStr;
use std::os::raw::c_char;

pub const ADDER_LIMIT: i32 = 41;

#[repr(i32)]
pub enum Color {
    Red = 1,
    Blue = 2,
}

#[repr(C)]
pub struct Pair {
    pub left: i64,
    pub right: f64,
}

pub struct Tally {
    seen: Vec<i64>,
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn text_length(s: *const c_char) -> usize {
    unsafe { CStr::from_ptr(s) }.to_bytes().len()
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn pair_sum(p: Pair, q: *const Pair) -> f64 {
    p.left as f64 + p.right + unsafe { (*q).right }
}

#[unsafe(no_mangle)]
pub extern "C" fn apply(f: extern "C" fn(i64) -> i64, x: i64) -> i64 {
    f(x) + 1
}

#[unsafe(no_mangle)]
pub extern "C" fn tally_new() -> *mut Tally {
    Box::into_raw(Box::new(Tally { seen: Vec::new() }))
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn tally_add(t: *mut Tally, x: i64) {
    unsafe { &mut *t }.seen.push(x);
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn tally_sum(t: *const Tally) -> i64 {
    unsafe { &*t }.seen.iter().sum()
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn tally_free(t: *mut Tally) {
    drop(unsafe { Box::from_raw(t) });
}

#[unsafe(no_mangle)]
pub static mut ADDER_COUNTER: i32 = 7;
```

<!-- example: not checked: needs the Rust crate adder beside the program -->
```jac
import from adder {
    ADDER_COUNTER,
    ADDER_LIMIT,
    Blue,
    Pair,
    apply,
    pair_sum,
    tally_add,
    tally_free,
    tally_new,
    tally_sum,
    text_length,
}

def tripled(x: int) -> int {
    return x * 3;
}

with entry {
    print(ADDER_LIMIT, Blue, ADDER_COUNTER);
    print(text_length("héllo"), apply(tripled, 4));
    p = Pair(left=1, right=0.5);
    print(pair_sum(p, &p));
    t = tally_new();
    tally_add(t, 4);
    tally_add(t, 38);
    print(tally_sum(t));
    tally_free(t);
}
```

```text
41 2 7
6 13
2.0
42
```

A public item the interface cannot express is left out, and importing it says why (E5138): a
`pub fn` that isn't `extern "C"` (`it isn't extern "C"`), one without a fixed name, one whose
types C cannot pass. Through `extern "C"`, Rust's own types (`String`, `Vec`, generics, methods) do not cross; use
them natively ([below](#rusts-own-api-natively)), or keep them behind an opaque handle as `Tally`
is above.

A struct is one type in a program, however a module comes to it: a struct the crate's
`extern "C"` functions, statics or records name is the interface's record, and any other
`pub struct` is a Rust item, read natively. So `Tally`, imported by its name, is the type
`tally_new` returns, and a Jac object may hold one and a function take one:

<!-- example: not checked: needs the Rust crate adder beside the program -->
```jac
import from adder { Tally, tally_add, tally_free, tally_new, tally_sum }

obj Kept {
    has t: ptr[Tally];
}

def total(t: ptr[Tally]) -> int {
    return tally_sum(t);
}

with entry {
    k = Kept(t=tally_new());
    tally_add(k.t, 42);
    print(total(k.t));
    tally_free(k.t);
}
```

Its Rust methods are not the program's, nor is a Rust function that takes or returns one:
`Tally.new()`, where the crate has `impl Tally { pub fn new() -> Tally }`, is E5138, saying
the crate's `extern "C"` items name `Tally`.

## Rust's own API, natively

A program also uses Rust as Rust declares it, with no `extern "C"`: rustc reads the items, and
each call goes through a shim it compiles.

- **`import from std.collections { BinaryHeap }`** names a Rust item by its path, for `std`,
  `core` (written through `std`) and `alloc`, anywhere. A module of the program of that name
  wins over the crate.
- **A crate's ordinary public items** (functions, structs and their methods, enums) are imported
  through a wire from the crate, or an import where the project has no `archwire.jac`. A Jac
  file inside a crate names the crate's dependencies by their Rust paths
  (`import from adder { Bag }`), and a file outside it does not. A dependency has the name
  cargo gives it in the crate's Rust: its library's name, or the name the manifest renames it
  to, whichever table of the manifest declares it. When Jac also finds a sibling module
  with that name, the import succeeds if it resolves to the same `Cargo.toml` that Cargo
  selected for the dependency. A different module with that name gives E2270.
  To select the dependency explicitly, use `import from "cargo:adder" { Bag }` or, for an item
  inside it, `import from "cargo:adder.tools" { size as bag_size }`. The name after `cargo:`
  must be a dependency of the enclosing package, using its name in that package. An unknown
  dependency gives E5190. `neojac port` uses this spelling for Cargo dependencies so that a
  module with the same name can coexist with them.
  In a package with only binary targets,
  Jac uses the dependencies Cargo resolves for the binaries. The binaries must agree on
  those bindings. Importing the package itself still requires a library target.
  A module's test annex
  (`count.test.jac`, [Tests](../language/tests.md)) also names the crate's dev-dependencies,
  which are part of a build made for its tests, as they are of `cargo test`'s, and of no other
  build: the module itself does not name them (W1100).
- **An item the crate gives as its own** (`pub use dep::{el, Element}`) is one of its items, and
  is the dependency's: `Element` is one class whichever crate it is imported from. A value of
  a type one of the crate's dependencies defines (`pub fn color() -> dep::Color`) is that type's,
  with its methods, though the program names the crate alone. Two crates of one name (two
  versions of one package) give two types. Such a type is reached by the path its crate gives
  it publicly, wherever it is defined: an enum `dep` defines in a private module and gives at
  its root (`mod shade; pub use shade::Shade;`) is `dep::Shade`. A type no crate gives a
  public path (a public type of a private module that nothing re-exports) is one no code
  outside its crate can name: what takes or gives it is left out, and a call of it says so
  (E5138).
- **A function or a method of a crate keeps the names Rust gives its parameters**, so a program
  may call it by keyword: `pub fn tagged(id: &Def) -> Tag<'_>` is `tagged(id=d)`. A method of an
  impl that conforms to an interface the import gives (a trait, on a class or a builtin) names
  its parameters as the interface does, Rust's names too: `d.put(len="ab", id=u32(3))` of
  `fn put(&self, len: &str, id: u32)`. `Index` and `IndexMut` name theirs `index` and `value`.
- **Rust's CPU feature detectors** take a string literal between brackets. On x86 or
  x86-64, use `import from std.arch { is_x86_feature_detected }` and call
  `is_x86_feature_detected["avx2"]()`. On AArch64, import `is_aarch64_feature_detected`
  and call `is_aarch64_feature_detected["neon"]()`. The selected target's Rust macro
  defines the valid names. It can return true for a feature enabled at compile time
  or check the processor at runtime. An unknown name gives
  [E1625](../reference/diagnostics/e16.md#e1625).
- **A generic is instantiated by its arguments**: `Vec[u32].new()`, `Stack[u32]`,
  `Option[Ordering].Some(o)`. An argument is a Rust type, a number type, a tuple of numbers and
  `bool`s (`Vec[tuple[u64, u32]]`, `HashMap[u32, tuple[bool, u32]]`, which crosses as a Jac
  tuple), a tuple of numbers, `bool`s and values of Rust types by value
  (`Option[tuple[Clause, u32]]`, `HashMap[DefId, tuple[DefId, String]]`, which crosses as a Jac
  tuple whose Rust values are owned objects: given as a parameter, each is moved into Rust, or
  copied where its type is `Copy`, as a parameter of one is), a struct of the program whose
  fields are all numbers, which Rust sees as a `#[repr(C)]` copy of it, or `None`, Rust's `()`:
  `HashMap[u32, None]` is a set of `u32`, whose `insert(u32(4), None)` gives an `Option[None]`,
  and a `()` crosses as nothing. A reference to a tuple of numbers, `bool`s and Rust values (what
  `get` of a `HashMap[u32, tuple[String, bool]]` holds) is read as a row of what it holds,
  `tuple[&String, bool]`: each Rust value lent, each number and `bool` copied, the row borrowing
  what it was read from.
- **A method's type arguments belong to its receiver.** For a Rust type `Meter<T>`
  with `fn width<U>()`, the calls `Meter[i32].width[f32]()` and
  `Meter[i64].width[float]()` request two instantiations. This matters when a
  compile-time check in `width` requires `T` and `U` to have the same size.
  The import follows aliases, typed parameters, single assignments and concrete
  Rust call results. When it cannot identify a receiver during import, it keeps
  all candidate methods available for type checking. Jac then requests the
  implementation for the receiver and type arguments the checker selected.
  Dynamic calls keep the candidates matching the method name. Editing a call
  updates the required implementations even when the Rust crate stays the same.
- **A Rust generic can borrow a Jac struct in place** when the struct has only numeric
  fields supported by the Rust import. For `fn replace<T>(out: &mut T, value: T)`,
  call `replace[Point](&mut p, next)`. The reference points to `p` itself. Changes
  made before a panic remain visible. A shared `&Point` keeps the same address too.
  The import checks that the function cannot retain the borrow. A mutable reference
  requires an independent lifetime for that parameter. If two modules declare
  structs with the same name, import them under separate aliases. Each type gets
  its own generic instance.
- **Default type arguments** come from Rust. For `enum Outcome<T = bool>`, the
  annotation `Outcome` and the constructor `Outcome.Value(n)` select the same type as
  `Outcome[bool]`. In a pattern like `case Outcome.Other(x):`, the subject still
  determines the type argument, including when it differs from the default.
- **A Rust array type argument** uses `array[T, N]`, with an integer literal for the length.
  For a function that takes this array by value, give it a Rust `Vec[T]` with exactly
  `N` elements. For example, `counted[array[Item, 2]](items)` calls Rust with
  `[Item; 2]`. The adapter checks the length before moving the vector into an array.
  A mismatch raises `RustPanic` and leaves the vector intact. Rust also accepts
  `[Item; 0]`, spelled `array[Item, 0]` in an import's type argument.
- **Rust’s never type `!` as a type argument** is `Never` from `rust`. For example,
  `Outcome[Never]` names `Outcome<!>` and `Outcome[None]` names `Outcome<()>`.
  Only the latter has a value for its type argument. The generated adapter
  uses the pinned Rust compiler's `never_type` feature to name `!`.
- **Rust's `usize` and `isize` are Jac's [pointer-sized integers](../language/numbers.md)**.
  Use the same type for a value and a type argument. For example, `io::Result<usize>` is
  `Result[usize, Error]`, and `Result[usize, Error].Ok(usize(3)).unwrap()` gives a `usize`.
  A `Vec[tuple[usize, u32]]` holds pairs such as `(usize(1), u32(2))`. A `Vec[usize]` and
  a `Vec[u64]` stay distinct on 64-bit targets too.
- **`char`'s own methods are Rust's, through `import from std.primitive { char }`**: a class of
  static functions, one for each inherent method of `char` the program calls, whose `char` is a
  text of one character (`char.to_ascii_uppercase("q")` is `"Q"`; `char.to_digit("f", u32(16))`
  is an `Option[u32]`; `char.is_alphanumeric(c)` answers as Rust does, which is not always as
  Python's `isalnum` does). A text of another length raises `ValueError`. A method that changes
  its `char` in place (`make_ascii_uppercase`) is not given: a text is not changed.
  Use the imported type as a generic argument, too. With
  `import from std.primitive { char as Letter }`, `Vec[Letter].new()` makes a Rust
  `Vec<char>`. Calling `letters.push("λ")` adds a character and `letters.push("ab")`
  raises `ValueError`. Reading a Rust `char` field or constant gives a one-character text.
  A function or method accepting `&char` takes the same one-character text
  when Rust's signature permits a call-scoped borrow. Rust borrows a temporary
  character created from the text. If the call could keep that reference or
  return it inside another value, the import reports E5138.
- **Rust's `str` requires an alias** such as `import from std.primitive { str as rust_str }`.
  Call methods on the alias with the text as the first argument. For example,
  `rust_str.len("é")` counts two UTF-8 bytes and Jac's `len("é")` counts one character.
  `rust_str.parse[u64]("42")` gives Rust's `Result<u64, ParseIntError>`, including
  Rust's own error for an out-of-range value. An iterator such as `rust_str.chars(text)`
  keeps its UTF-8 buffer alive. A raw pointer to that temporary storage would outlive it,
  so `rust_str.as_ptr(text)` is refused. Mutable methods cannot change Jac text.
- **Import Rust's numeric and boolean primitives with an alias** to call their
  inherent functions while keeping Jac's types available. For example,
  `import from std.primitive { u32 as rust_u32 }` lets you call
  `rust_u32.from_str_radix("ff", u32(16)).unwrap()` to get `255`. For a method that
  reads a value, pass the receiver first. With `import from std.primitive { u8 as byte }`,
  `byte.is_ascii_digit(u8(49))` returns `True`. The receiver crosses by value, so
  methods requiring a mutable reference are refused. Importing any of these types
  or Rust's `str` under its own name reports E5138.
- **Rust's `u128` and `i128` cross as Jac's `u128` and `i128`** on every supported target.
  Functions and methods can take and return either type. On `windows-x86_64`, the
  [C calling convention](c-libraries.md) passes a value through a pointer to a copy and
  returns the result in a vector register. The Jac signature still uses the integer type.
- **What crosses**: numbers and `bool` as they are; a `char` as a `str` of one code point (a
  surrogate given where Rust takes one is a panic, `RustPanic`). A function returning
  `Option<char>` or `Option<&char>` gives a Rust option, with the character copied in the
  borrowed case. Call `.is_none()` to test for absence or `.unwrap()` to read the character.
  Tuples of numbers and booleans can nest in arguments and results. For example,
  `Vec[tuple[usize, tuple[bool, i32]]]` takes and returns each element with its
  original grouping. The interface passes scalar fields in order and reconstructs
  the tuple on the receiving side. A tuple result may hold chars and `Option`s of numbers and chars (`(Option<char>, usize)` is
  `tuple[str | None, usize]`), and values of Rust types by value, each an owned object; `&str` as a `str`, whole, a NUL in it included (a `&str` a
  function returns that holds `"a\0b"` is `'a\x00b'`, of length 3), `&[u8]` as `bytes`; Rust's
  own values (`String`, `Vec`, a crate's struct) as owned Jac objects, which Rust drops when Jac
  lets them go. A parameter Rust takes by value moves the object, and leaves the Jac object
  empty. A union is given where such a class is taken only where one of its members other than
  `None` is the class: an `Option[u8]` field given a `u8 | None`, as given a `u8`, is E1053.
  `v[i]` reads and writes through `Index<usize>` and `IndexMut<usize>`, the conformances the
  import gives ([below](#keys-references-to-numbers-and-ranges)); a field of an element is not a place
  (E1504), so `e = v[i]; e.x = 1; v[i] = e;`.
- **A type that implements `Default`** has `default()`, its static: `String.default()`,
  `HashMap[K, V, S].default()` for a map with a hasher of its own, which has no `new`.
- **A type whose `Deref` gives a struct, an enum or a union** has `deref()`, which lends what
  it derefs to from the value: `adt.deref().adt_def` reads the field of the `AdtExpr` a
  `Box<AdtExpr>` holds, and `size(thir.deref())` gives a function that takes the `&Thir` what
  Rust's own coercion gives it.
- **A struct's public fields** are attributes of their names (`at.x`, `at.label`). A tuple
  struct's fields are read by position with a literal index, as a tuple's (`pinned[0]`).
  An index past its fields is E1174 and one unknown at compile time is E0033.
  Reading a number, a `bool`, a `&str`, an array of numbers (an `array[u64, 2]`) or a
  `Copy` value copies it through a shim. Reading another type the import gives a class of
  borrows it, as in `&Vec[u32]`, with the same lifetime as a method's `&` result.
  The import omits private fields and fields whose read would move a value of a type
  the import gives no class of. A field holding a shared reference such as
  `sess: &'a Session` gives a `&Session` that lives as long as what the struct borrows.
  A class whose Rust type implements `Deref` to a struct also gives read access to that
  struct's public fields where the class has no field of the same name.
- **A range bound can borrow its index.** Import `RangeBounds` and `Bound`
  from `std.ops`. For `R: RangeBounds[usize]` and `r: R`, the calls
  `r.start_bound()` and `r.end_bound()` return `Bound[&usize]`. You can
  match the result with `case Bound.Included(i):`, `case Bound.Excluded(i):`
  and `case Bound.Unbounded:`. The first two cases give you a copy of the
  index. Keeping the enum itself keeps a shared borrow of the range until
  the enum's last use. A write to the range during that borrow gives E1302.
  When a Rust call passes a pair such as `(Bound::Included(5), Bound::Unbounded)`
  to a generic `RangeBounds<usize>` parameter by value, port emits a private
  wrapper for the tuple. Its methods use `as_ref()` to lend each endpoint.
  This also works with the other integer index types.
- **Assigning a named numeric or boolean field** updates the Rust struct in place.
  For example, `r.start = usize(4);` updates a `Range[usize]`. The setter requires
  exclusive access to the receiver, just like a method taking `&mut self`. A shared
  borrow prevents the write until its last use. Fields reached through `Deref`
  (such as `r.start` on an `Rc<Range<u32>>`) remain read-only. Tuple fields also
  remain read-only, so `pinned[0] = v` is E1191.
- **A struct every field of which is public, and that is not `#[non_exhaustive]`, is made by
  calling its class with its fields**, by name, or a tuple struct's by position, as a crate
  outside it writes a literal of it: `Placed(at=Pins(u16(5), i64(6)), weight=u32(30),
  heavy=True)` is Rust's `Placed { at: Pins(5, 6), weight: 30, heavy: true }`, each field given
  as a parameter of its type is, and one Rust takes by value moved into the struct, which leaves
  the Jac object empty. Any other class the import gives is made by Rust alone, and a call of it
  is E5138, saying why: `Spot(x=u32(1), span=[u64(1), u64(2)], label="a")` of a `Spot` with a
  private field is `'Spot' of the Rust module 'ffi' cannot be bound: its field kept is not
  public, so that Rust makes it in its own crate alone`.
- **A Rust handle owns or borrows its storage as Rust specifies.** Jac code
  can use the public fields and methods of the Rust type. Constructing a
  handle from a raw pointer, accessing its backing fields, calling its
  destructor, or using the handle class as a Jac base gives E5138.
  Dynamic access keeps that storage private too. Python-style `copy.copy`
  and `copy.deepcopy` raise `TypeError` on the handle. To obtain a separate
  Rust value, use the type's `clone()` method where the import provides one.
- **A Rust function that copies a borrowed handle by value** passes its loans
  on to the result. For `saved = forward(original)`, where
  `fn forward(value: Ty<'_>) -> Ty<'_>` copies a `Ty` at any lifetime, Jac lets
  you reuse `original`. The owner that `saved` borrows stays protected for as
  long as the result is used, including when the loan is exclusive.
- **A nested field can require a static lifetime.** For example, a Rust
  `struct Fixed { pub here: Ty<'static> }` cannot store a `Ty` borrowed
  from a local variable. Jac rejects field construction when the record
  has no lifetime to carry the loan. Use a Rust constructor that supplies
  a value with the required lifetime.
- **A ported record can keep an imported handle with static lifetimes.**
  For a field such as `view: View<'static>`, port uses `Static[View]`
  from `rust`. If `saved(self)` returns `View<'static>`, Jac can write
  `v = Static[View](View.new[bytes](data).saved());` and call
  `v.get().bytes()`. The constructor checks the exact native result.
  Rust must prove that the declared and instantiated result types have
  only static lifetimes, no interior mutability and no significant drop
  behavior. Port accepts the result directly or through a single-use
  immutable binding. A native `Clone` implementation also permits
  `Static[View](v.get().clone())`. An inherent method named `clone`
  supplies no such guarantee. The stored handle is read-only through
  `get()`. Keep operations requiring mutable access in Rust.
- **A borrowed `Copy` struct can combine native handles.** For example, a public
  `Pair<'a>` with fields `left: Ty<'a>`, `right: Ty<'a>` and `n: u32` is made as
  `Pair(left=x.ty(), right=y.ty(), n=1)`. The pair keeps both owners alive.
  Neither owner may be changed while the pair is in use. The struct and
  each borrowed field must be `Copy` types with only lifetime parameters
  and no extra bounds. When borrowed fields are covariant, each loan can
  shorten to the lifetime of the pair. A single field can also pass one
  invariant lifetime through unchanged. For example,
  `Tagged<'a>` can hold `id: Id<'a>` and `index: Option<Mark>` if `Id` is
  invariant and `Mark` is a lifetime-free `Copy` type. Other fields can be
  numbers, characters, booleans or native `Copy` values with no lifetime
  arguments.
  Several invariant handles can be copied directly from fields of one
  local native record, as in `Duo(a=parts.left, b=parts.right)`. Each
  field of the new record must carry the same invariant lifetime, as
  declared in Rust. A native method can return a handle with the receiver's
  invariant lifetime, and a native function can return one with an input's
  lifetime. For example, `Duo(a=parts.left_id(), b=forward(parts.right))`
  works when Rust declares both relationships. You can save each result
  in a local if each local and its source have a single binding. Reassigning
  either or returning an independent lifetime loses this proof.
  The source fields can also belong to one `Deref` target, as with an
  `Arc` holding a range. Inside an unguarded case
  matching `r.right` against `Limit.Finite(v)`, the constructor can
  combine `r.left` with `v` when the variant copies that same lifetime.
  If `v` is a record, a field such as `v.right` can supply that lifetime
  too, including through a local bound once in the case.
  The enum itself may be borrowed. Reading its field keeps the owner's
  lifetime, and the payload must still implement `Copy` for every lifetime.
  Jac rejects unrelated records, distinct lifetime parameters, mixtures
  of a record's fields with fields of its `Deref` target and reassignments
  of the matched record or binding in the case, including through a
  closure. These invalid joins give E5138. The constructor also checks
  the handles' origins before calling Rust.
- **A Jac function can require a shared origin for two parameters.**
  Import `same_rust_region` from `jaclang.comptime`. For a crate `regions` with the
  `Duo`, `Id` and `Parts` above, each call of the following function must give a `b`
  from the same invariant lifetime as `a`.

  <!-- example: not checked: needs the Rust crate defining Parts, Id and Duo -->
  ```jac
  import from jaclang.comptime { same_rust_region }
  import from regions { Duo, Id, Parts }

  @same_rust_region("a", "b")
  def pair(a: &Parts, b: Id) -> u32 {
      return Duo(a=a.left, b=b).sum();
  }
  ```

  Jac accepts `pair(first, first.right)`. After `saved = first`, both
  `pair(first, saved.right)` and `pair(saved, saved.right)` work when
  `first` and `saved` each have a single binding. Jac rejects
  `pair(first, other.right)` when it cannot prove that the origins agree
  (E1053). Reassigning a parameter, a local handle or a saved projection
  loses the proof, including when a nested function performs the write
  while the call evaluates its arguments. An explicit mutable loan such
  as `swap(&mut first, &mut other)` also allows replacement, so Jac cannot
  rely on the old origin. Two reads of a fresh binding within one loop
  iteration still have the same origin.

  A non-generic struct method with an explicit shared receiver can also
  name a direct field of `self`.

  <!-- example: not checked: needs the Rust crate defining Parts, Id and Duo -->
  ```jac
  import from jaclang.comptime { same_rust_region }
  import from regions { Duo, Id, Parts }

  struct Reader {
      has ctx: Parts;

      @same_rust_region("self.ctx", "id")
      def pair(self: &Reader, id: Id) -> u32 {
          return Duo(a=self.ctx.left, b=id).sum();
      }
  }
  ```

  Jac accepts `r.pair(r.ctx.right)` for a local `r`. It checks the named
  field on that receiver, including when forwarding an argument from
  another method with the same requirement. Replacing the receiver or
  its field loses the proof. A separate local that held an earlier
  field value cannot establish this relationship.

  The same declaration works on an `obj` without inheritance, interfaces,
  type parameters or a custom initializer. The field named in the
  requirement must be a required constructor argument holding the
  native handle. Jac fixes the identity of that field at construction.
  Assigning to it, taking it or swapping it gives E1319, including
  through an alias. A dynamic setter raises `AttributeError`. Other
  fields keep their usual behavior. Adding a subclass invalidates the
  method declaration (E1492).

  Use two distinct handles, each carrying one invariant lifetime. A
  non-generic module function can name required parameters. A shared
  method can name required parameters and direct fields of `self`.
  Call the function or method directly so Jac can check the
  arguments. Taking it as a value gives E5090. A method that needs this
  check is unavailable through `any`. This also holds for borrowed tuple
  arguments and temporary worker slices. A dynamic lookup cannot prove
  the arguments are safe to borrow.
- **Calls can require two handles to share a lifetime.** For example,
  `fn overwrite<'a>(slot: &mut Id<'a>, value: Id<'a>)` requires the
  same origin for both handles when `Id` is invariant in its lifetime.
  The import follows that origin through field reads, wrappers such as
  `Arc<Parts<'a>>` and functions returning a handle with the same lifetime.
  It follows each type argument separately, including through nested
  wrappers. For example, returning `Twin<B, A>` from `Twin<A, B>` swaps
  the origins. A parameter of type `Twin<Id<'a>, Id<'a>>` requires both
  origins to agree. A tuple variant's constructor checks
  its arguments too. If the origins differ, the call raises `RustPanic`
  before Rust can change `slot`.
  Two shared borrows of the same handle can supply the same origin.
  For example, `row.tag()` and `tag_of(row)` agree when their signatures
  are `fn tag(&self) -> Id<'_>` and `fn tag_of(row: &Row) -> Id<'_>`.
  Rust must tie the result's one invariant lifetime to that sole shared
  input. The input must be a struct with no lifetime or type parameters,
  and the function must impose no additional bounds. Results from
  different owners or calls borrowing several inputs keep separate
  origins unless Rust links them through an invariant input.
  When `Index::Output` carries the receiver's invariant lifetime, an
  indexed read keeps that origin too. In a `Vec<Id<'a>>`, replacing
  `v[i]` checks the new handle's origin before Rust writes the element.
  A parameter of type `Id<'static>` requires a known static origin.
  A shared lifetime on outer references alone, as in `&'x mut Id<'a>`
  and `&'x Id<'b>`, lets the handles have independent origins. If a
  function requires an exact match with one of the distinct lifetimes
  in a record like `Split<'a, 'b>`, binding it gives E5138. You can
  still pass the record to a function with independent lifetimes.
- **A `&'static str` parameter or field takes a constant of the program**, a text literal or a
  `comptime` text, which the program holds for its whole run: Rust is given the constant's own
  bytes, with no copy made, and may keep them as long as it likes
  (`keep_label("kept")` of a `fn keep_label(s: &'static str)`, `Tagged(tag=TAGGED, n=u32(2))` of
  a struct whose `tag` is one). The parameter is a `comptime` one, so a text made as the program
  runs is E0033 there (`'kept' must be known at compile time`). A returned `&'static str`
  becomes a Jac `str`.
- **A Rust function can keep a stateless implementation of a trait.** For
  example, `fn install(handler: &'static dyn Handler)` can register a Jac
  struct that implements `Handler`. The import must find one such stateless
  struct. It can have no fields or fields of type `None` only, with no custom
  initialization or destruction. Rust holds a permanent value of the
  implementation. A later callback constructs the same unit value in Jac.
  No address into the registering call is retained. The callback must use
  a shared receiver and pass the worker checks below. A later Rust function
  can start a worker and wait for it to call that implementation. To let
  the worker enter Jac, the generated binding releases the program lock
  around eligible Rust calls with scalar or text arguments. The call runs
  on the calling thread. A shared receiver must be `Sync`. An implementation
  that needs instance data cannot be retained this way. Other unsupported
  static parameters, including `&'static [u8]`, report E5138.
- **Another crate's constants** (`ExitCode::SUCCESS`, an associated constant of a type's own
  impl, and `std::time::UNIX_EPOCH`, a free one, imported by its path) and a `static` that is not
  `mut`, of a number, a `bool`, a `&str`, a `Copy` type or a tuple of numbers
  (`core::char::UNICODE_VERSION`, a `tuple[u8, u8, u8]`), are a static field of the class
  (`ExitCode.SUCCESS`) and a global of the module the import makes
  (`import from std.time { UNIX_EPOCH }`), each made once, as the program starts, from Rust's own
  value through a shim. Once is what Rust means by both: a constant's value is fixed, and Rust
  copies it at each use, as the import copies a `Copy` value wherever Rust takes one by value; and
  a `static` of a `Copy` type holds no cell, so nothing changes it. A type's own constant of a
  type that is not `Copy`, which Rust makes anew at each use, is a static method of no parameters
  that makes it the same way at each call: `Kind.PLAIN()` of
  `impl Kind { pub const PLAIN: Kind = .. }`, a new `Kind` each time, which the caller owns. A
  free constant that is not `Copy` is the module's function of no parameters that does the same:
  `ORIGIN()` of `pub const ORIGIN: Kind = ..` (`import from dep { ORIGIN }`). One of a type the
  import gives no class of, or that borrows, a `static` of such a type, which Rust only lends,
  and a `static mut`, which Rust's code may change at any time, are left out with their reason.
  A constant or a static the import gives is not assigned to, by `=` or by an operator's `+=`:
  `ExitCode.SUCCESS = c` is E1191.
- **A fieldless `Copy` enum** has a Jac value for each variant if the enum has no generic
  parameters, every variant is public and stable, and every discriminant fits a signed 64-bit
  integer. When the type implements `Display`, `str` uses that implementation.
  Otherwise it prints the qualified variant, such as `Ordering.Less`. Rust
  debug formatting uses the enum's own `Debug` implementation, including
  alternate formatting when requested. A program can use
  `o.reverse()`, `o == Ordering.Less` and `case Ordering.Less:`. Rust keeps other fieldless
  enums as Rust values. Call their public, stable variants as constructors, such as
  `ErrorKind.NotFound()` below.
- **An enum any of whose variants holds fields is a sum**: a class of Rust's value, whose
  members a `match` names as a [sum's](../language/pattern-matching.md#sums) are named,
  `case IpAddr.V4(a):`, `case IpAddr.V6():`, by position for a tuple variant (its fields are
  `f0`, `f1`, ...) and by name for a struct variant. A case tests the member by the tag a shim
  reads, and each field it binds is read through a shim, as a struct's public field is: a
  number, a `bool`, a `&str`, an enum whose variants hold nothing and a `Copy` type the import
  gives a class of are copied, and a struct or an enum that is not `Copy` is lent, a borrow of
  the value matched. A field of a type the import gives no class of is not given, and a case that
  binds it is E1030. A variant Rust has not made stable, or hides from its documentation, is no
  member, and a `match` over such an enum, or over one Rust marks `#[non_exhaustive]`, ends with
  a case that takes what is left (E1292); one over any other covers each member or ends so. A
  member with fields is made by its constructor, `IpAddr.V4(a)`. A generic enum's member is
  named in a pattern through the bare generic, `case Bound.Included(k):` over a `Bound[u32]`,
  and the subject's instance resolves it, as a [generic sum's](../language/enums.md#generic-sums)
  is; it is made through the instance, `Bound[u32].Included(u32(3))`,
  `Bound[u32].Unbounded()`. A member of an enum whose value borrows is made the same way, and
  the value holds what it is made from, as a result lent from an argument does:
  `Option[&Ipv4Addr].Some(a)` holds `a` as long as it lives, and `Option[&Ipv4Addr].None()`
  holds nothing. A member made from a borrow of a value Jac gives Rust as a copy made for the
  call (a `Bound[&u32]` from a number) is not given, saying so: the value would outlive the
  copy. Such a sum is matched only where the subject is that sum: over an
  `any`, or a value of another type, a case of it is E1184, and a subject that is `None` goes on
  to the next case. A `match` whose subject is a
  borrow (a `&IpAddr` parameter, a value a call lends) lends it to the statement, and a field a
  case binds that is lent carries that borrow, as any match's subject and bindings do
  ([Borrows](../language/ownership-borrows.md#a-matchs-subject)).
- **`==` and `!=`** of two values of a type that implements `PartialEq<Self>` are Rust's own
  `eq` and `ne`, which the import gives the class as `__eq__` and `__ne__`:
  `Ipv4Addr.new(u8(10), u8(0), u8(0), u8(1)) == Ipv4Addr.new(u8(10), u8(0), u8(0), u8(1))` is
  `True`, where two objects compared by who they are would not be. **A type that is also `Eq`
  and `Hash` is hashed by Rust's own `Hash`**, the import giving the class `__hash__`: a shim
  that hashes the value with std's `DefaultHasher` made by `new()`, whose keys are fixed, so
  equal values hash alike wherever they are, and a set or a dict is keyed by it
  (`{Ipv4Addr.LOCALHOST}`, `{PathBuf.from("a"): 1}`). One that is `Eq` without `Hash`
  (`Utf8Error`) is not hashable (E1180).
  For a wide `NonNull` pointer, Rust compares both the address and the metadata.
  Two `NonNull[str]` values at the same address with different byte lengths compare
  unequal. Comparing the pointers does not read the text.
- **`<`, `<=`, `>` and `>=`** of two values of a type that implements `PartialOrd<Self>` are
  Rust's own comparison, which the import gives the class as `__lt__`, `__le__`, `__gt__` and
  `__ge__`, so `sorted` and `sort` order such values as Rust does: a path by its components,
  `PathBuf.from("a/b") < PathBuf.from("a-b")` is `True` and
  `sorted([PathBuf.from("a-b"), PathBuf.from("a"), PathBuf.from("a/b")])` is `a`, `a/b`, `a-b`.
  A type Rust does not order has no `<` (E1110).
- **A trait** is an interface a Jac type conforms to: listed as a base or in an `impl`, its
  methods written in Jac (`cmp`, `eq`), which Rust calls. `BinaryHeap[Job]` orders the
  program's `Job`s by its `cmp`. The import gives a trait so where it has at most one type
  parameter but `Self`, with no default or with `Self` for its default, which is the
  interface's own, with that default (`From<T>` is `From[T]`, and `PartialEq<Rhs = Self>` is
  `PartialEq[Rhs = Self]`, so that a bare `PartialEq` among a type's bases is `PartialEq` at
  that type), and each method it requires takes `self` by value or by reference, or takes
  no `self` (a static function the interface requires), has no
  type parameters of its own and names only `Self`, `&Self`, that parameter or a reference to it, its own associated types, `()`,
  numbers, `bool`, `&str` (a `str`), `&[u8]` (`bytes`), `fmt::Arguments` (below) and
  other types the import gives, which a parameter may also take by reference (`&Def`, `&mut
  Vec<u8>`): such an argument is given as that class, lent for the call, shared or mutably, to a
  Jac conformer's method as to a Rust type's: one fact, which rustc's reading of the program
  states and which `neojac port` reads too. Any other trait is left out with its reason (E5138). A method the interface cannot give
  is left out of it, and a trait one of whose required methods is so (or that must be given one
  of several, none of which the interface gives) is one Rust's types conform to and a Jac type
  cannot: `std.io.Read` must be given `read`, which takes a `&mut [u8]`, so a Jac type that lists
  it is E5090, naming the method. The type is then one that does not conform to it, and the check
  goes on: a use of it as a `Read` is the error that says so (E1283), reported with the rest.
- **A static trait method** can be called through a type parameter. For example,
  `import from std.default { Default }` lets you write
  `def made[T: Default] -> T { return T.default(); }`. Jac integers and floating-point
  types supply zero and `bool` supplies `False`. A conditional conformance such as
  `impl Meter[T: Default](Default)` can use `T.default()` to initialize its field.
- **Rust keeps responsibility for unsafe trait implementations.** You can call a safe
  method on a Rust implementation even when the trait is `unsafe` or other methods are
  `unsafe`. The interface leaves out unsafe methods, including those with a default body.
  A Jac type cannot supply an `unsafe impl` or implement a trait that requires an unsafe
  method (E5090).
- **A callback may use a borrowed argument only during the call.** When Rust calls
  `after_analysis(&mut self, compiler: &Compiler, cx: Ctx<'_>)`, the Jac method can
  declare `compiler: Compiler, cx: Ctx`. The compiler infers the shared loan from
  the Rust signature. An argument declared `&mut T` is lent exclusively. A local
  struct can hold `cx` while the callback runs. Saving the loan or the struct in
  a global or on the receiver is an error (E1306).
- **A function that takes `&dyn Trait` or `&[&dyn Trait]`**, the trait one the import gives as
  an interface with no associated type or constant, takes `&dyn Trait` or `list[dyn Trait]` of
  the program's `obj`s that conform to it: `run(&g)`, `run_all([g, h])`. Each object is lent to
  Rust for the call, as the face the import makes of its class (`impl Trait for` a type that
  holds the object's address and calls its methods), and nothing of it is released after: the
  object is the program's after the call. A function that may keep the
  reference past the call is left out, as for any borrowed argument; so is one whose trait no
  class of the program conforms to, and one whose trait is closed to Jac conformers, saying
  which method closes it. A `struct` conformer passed there raises `TypeError`: it has no
  address to lend.
- **A generic function whose type parameter is bounded by such a trait** is called at a class
  of the program that conforms to it: `checked[Given](&g, k)` gives Rust `checked::<Face>`, where
  `Face` is the import's face of `Given`, and lends `g` to Rust as the `&T` for the call. The
  trait's methods with no receiver are the class's static methods. When rustc selects the
  instance, it uses the class's compile-time type members and literal constants. For
  example, a generic call returning `V::Unit` returns `u32` for an implementation that
  gives `comptime Unit: type = u32;`.
- **A `Box<dyn Trait>` parameter** takes such an object too: `run_boxed(Given(..))`. The import
  gives Rust the object's face boxed, holding a reference to the object of its own, which the
  box's drop lets go, so the object lives as long as either side holds it.
- **A `&mut dyn Trait` parameter, and the `&mut T` of an instance at such a class**, take the
  object lent mutably: `walk_dyn(&mut c)`, `walk_all[Count](&mut c)`. The import lends Rust the
  object for the call, and what Rust's calls of its `&mut self` methods change is the object's.
  A call given the object so and the same object another way beside it (shared, by value, boxed
  or in a list) is refused when it is made, as Rust refuses a value borrowed mutably while it is
  borrowed; the import asks it of the object itself, whatever form the program gives it in, and
  a refused call holds nothing of what it was given.
  Rust may mutate the object through its methods. If a generic function replaces the
  entire `T` behind `&mut T`, or a provided method replaces its `&mut self`, the
  original Jac binding still refers to the original object. The call raises `RustPanic`
  on return. A panic inside the call is propagated unchanged. Rust holds its own reference
  for the loan, so dropping the old value during replacement cannot release Jac's reference.
  The import leaves out a function that could keep a reference to the temporary callback
  beyond the call.
- **A parameter written `impl Trait`** is a type parameter of a function or method.
  Jac names these after the explicit type parameters. For example, call
  `fn run_impl(p: impl Put)` as `run_impl[Given](g)`. Rust infers the type of
  `impl Put` from the argument. A class of the program that conforms to the
  trait is given by value. Rust holds the object until it drops it.
- **A type parameter bound by `Fn`, `FnMut` or `FnOnce`** is supplied by the
  closure. Jac leaves it out of the type argument list. For example, call
  `fn apply<F: FnMut(u32) -> u32, T: Copy>(x: T, f: F)` as `apply[u32](n, f)`.
  The generated Rust call uses `apply::<_, u32>` so Rust infers `F` in its
  declared position.
- **Rust can retain a native comparator and call it on another thread.**
  Use `NativeOrder.Ascending` or `NativeOrder.Descending` from `rust` for a
  comparator that takes two shared references to the same concrete type,
  returns `Ordering` and requires `Send` or `Sync`. For example,
  `builder.sort_by_file_name(NativeOrder.Ascending)` passes a Rust
  function that calls `Ord::cmp`. It holds no Jac state. Port accepts
  `|a, b| a.cmp(b)` and its reverse when rustc identifies the same
  `Ord` implementation. A capture, an extra effect, a different reference
  depth or an unrelated method named `cmp` prevents this translation.
- **A closure can modify a native value that Rust lends exclusively.** For
  example, `Vec<String>::dedup_by` calls a lambda with two `&mut String`
  parameters. Rust passes the next element first and the last retained one
  second. Changes to either element take effect immediately, even if the
  lambda raises. The compiler rejects a conflicting capture or a loan
  stored in a field. This applies to scoped native handles, excluding
  mutable slices and values that borrow other data.
- **Ported traits keep their auto trait requirements.** For example,
  `trait Flag: Send + Sync` gives an interface with bases `Send` and `Sync`
  imported from `rust`. The same storage requirements apply to associated types,
  type parameters on functions and records, and conditional implementations.
  For example, `def share[T: Send & Sync](value: T) -> T` accepts `u32` directly.
  A record used as `T` must satisfy both bounds, including when its fields come
  from another module. Jac checks scalars, immutable
  text and bytes, plain enums, tuples, fixed arrays and plain value structs
  recursively, including private fields. A conditional implementation can
  prove a field's requirements through its declared type parameter bounds.
  A conditional marker implementation controls when that marker applies. For
  example, `impl Envelope[T: Send & Sync](Send) {}` requires both guarantees
  from `T` even when `Envelope[T]` is a field of another value. Jac checks
  those conditions after decorators have established which fields permit
  interior mutation.
  For shared tuples, both `Send` and `Sync` are required for either thread
  guarantee and `RefUnwindSafe` for either unwind guarantee.
  A field with interior mutation can satisfy `Send` and `UnwindSafe` but
  prevents `Sync` and `RefUnwindSafe`.
  For an imported Rust handle, rustc must prove each required trait for
  every lifetime the handle can carry. An implementation valid only for
  `'static` cannot establish this. Copies can share one Rust value, so either
  thread guarantee needs both `Send` and `Sync`. Both unwind guarantees
  require `RefUnwindSafe`, and `UnwindSafe` also needs its own proof.
  The ownership checker still tracks any loans carried by the handle.
  Unproven types, including unconstrained generic fields, Jac reference
  fields, payload enums and scoped native handles, fail with
  [E1543](../reference/diagnostics/e15-2.md#e1543). Rust worker callbacks
  also require a separate check of their storage and what their methods do.
  A Jac tuple held directly or inside a worker callback's field gives
  [E1542](../reference/diagnostics/e15-2.md#e1542). Jac manages the tuple’s
  reference count across its own parallel threads. A native Rust thread
  runs outside that protocol.
- **A trait object's auto traits are part of its type.** A shared reference
  such as `&(dyn Trait + Sync)` can borrow a native value when rustc identifies an
  imported class with the required traits. A parameter of type
  `&[&(dyn Trait + Sync)]` can borrow a list of such handles. Passing one of them
  mutably as well raises `RustPanic` before Rust receives the references.
- **A Rust method can ask Jac for a visitor per worker.** For a consuming
  method with a single factory parameter, Rust can choose a fresh lifetime
  for each call to the method. For example, a factory with the bound
  `F: FnMut() -> Box<dyn FnMut(u32) -> State + Send + 's>` is a Jac
  `Callable[[], Callable[[u32], State]]`. The receiver, input and output
  must be independent of borrowed data and safe to send. The result can be
  a number, boolean or fieldless enum. The reader checks these bounds
  before erasing lifetimes. A factory returning a visitor required to live
  for `'static` does not meet this contract.

  The consuming method runs in a scoped Rust thread. The Jac caller
  handles creation, invocation and release requests synchronously. The
  native workers send owned values and visitor keys. They never receive
  a Jac closure address. Each visitor has its own captured state, which
  is released before Rust finishes dropping that visitor. An exception
  that unwinds through the call keeps its Jac identity. Keep a callback
  that observes the native worker's thread identity, or that waits on
  another callback in the same scope, in Rust.
- **A worker can call a checked Jac implementation during the call.** For a
  shared `&(dyn Trait + Sync)` or a slice of these references, the import keeps
  each Jac receiver alive until Rust returns. Rust borrows an adapter for that
  call. Workers can invoke Jac methods concurrently. While the original
  caller waits in Rust, the collector can proceed without it. The receiver must be of the
  exact checked class. Its fields and reachable methods must be safe to share.
  An owned `Box<dyn Trait + Send>` transfers ownership and cannot use this
  borrowing protocol. A slice may mix native values and Jac implementations.
  Rust cannot retain a scoped reference after the call. A separate argument
  such as `&Statement` can accompany the callback when rustc proves the native
  value is `Sync` and it carries no other borrow. The call keeps that shared
  loan active until the worker finishes.
- **A worker can borrow an implementation exclusively.** A free Rust function
  taking `&mut (dyn Trait + Send)` can borrow a freshly built Jac object for
  one call. Give the function `&mut receiver`. Its `&mut self` methods may
  update the object's scalar, text or immutable byte fields. The caller sees
  those changes when the worker returns. A direct function may forward the
  borrow, and the compiler checks every caller for aliases. A managed alias,
  an outstanding loan or a receiver kept in module state prevents the call.
  The worker cannot keep the receiver, nest another worker loan or take a
  shared handle to another caller-owned object alongside it. The loan ends
  when Rust returns or unwinds, including when a Jac exception crosses a
  worker join.
- **An exclusive receiver may hold a native value for shared reads.** For
  example, `Api(out=PathBuf.from("result"))` gives the receiver a fresh
  path. The native type must be both `Send` and `Sync`, with no outstanding
  borrow. A worker may call shared methods such as `self.out.is_absolute()`.
  It cannot replace the field or borrow it mutably. A named path or a
  reference returned by another function could have an alias, so give the
  constructor the owned Rust result directly. A free function or static
  method can also return that constructor call directly. For example,
  `Api.new(PathBuf.from("result"))` works when `new(out)` simply returns
  `Api(out=out)`. The compiler checks which arguments supply native fields
  and rechecks callers when the factory changes.
- **A synchronous Rust closure can forward the exclusive loan.** A free
  function can pass its `&mut` parameter through an inline lambda to a Rust
  function whose only argument is a borrowed `FnOnce`. For example,
  `once(lambda -> u32 { return run(code, &mut callbacks); })` lets `run`
  borrow the receiver on a worker. The lambda must be the parameter's only
  use, and it must use that capture only to forward the loan. The compiler
  checks the free function's callers for aliases. A closure that Rust may
  keep or invoke repeatedly cannot forward the loan.
- **A worker can also read a slice of a fresh native value.** For example,
  `read(make_args().as_slice(), &mut callbacks)` lends a Rust `&[String]`
  from the `Vec<String>` that `make_args()` returns by value. The call holds
  the vector alive until the worker finishes. Both the vector and the
  slice must be `Sync`. The slice method must borrow only its receiver,
  and the worker function cannot keep the slice. Use the direct expression.
  A stored slice, a named vector or a function returning a reference to a
  vector can have other aliases, so the compiler refuses these forms.
- **Independent worker calls can overlap.** Separate Jac tasks can lend
  distinct receivers to Rust at the same time. The runtime assigns each
  loan a fresh key. It locks the registry only while looking up or updating
  a loan, then releases that lock before running the callback or waiting for
  Rust. A second entry into the same exclusive loan is refused.
- **A local conversion can return a checked error.** The Jac interface
  `rust.TryFrom[T]` requires a compile-time type `Error` and a static method
  `try_from(value: T) -> Result[Self, Self.Error]`. When translating
  `Index::try_from(n)` or `n.try_into()`, `port` selects the local record's
  implementation for the integer type of `n`. It evaluates `n` once. The
  error can be a scalar or another local record. Both records must be
  values that carry no loans and require no destruction. A Jac
  conformance cannot satisfy a native Rust function's `TryFrom` bound.
- **An inherent method can require more than its record.** For example,
  `struct Ring<T> { item: T }` can have a method defined in
  `impl<T: Score> Ring<T>`. When the implementation adds direct trait
  bounds on its parameters, port can write a generic function with
  those bounds. You can still construct `Ring[i32]` and read its item
  even if `i32` does not implement `Score`.
- **An inherent method can share a name with an imported trait method.**
  For a record with both an inherent `clone` and an implementation of
  `Clone`, `port` keeps the trait method in a separate `impl Key(Clone)`.
  A call to the inherent method stays `key.clone()`. Rust's
  `Clone::clone(&key)` becomes `Clone.clone(key)`, and derived clones
  of records containing a `Key` also use the trait. A collision that
  needs a qualified static method or associated item is refused.
- **Repeating a record runs its clone method.** For a local `Copy`
  record stored in a Jac list, `vec![value; n]` becomes
  `rust.repeated(value, n, duplicate)`. The value and the length are
  evaluated once, in that order. A zero length skips cloning. For a
  positive length, the callback runs once for each slot before the
  last, which receives the original value. With an optional record the
  callback clones only a present payload. Cloning the entire list also
  calls the trait method for each present payload.

  A numeric record with a custom `Clone` stays local because a native
  proxy would copy its fields without running that method. Keep a call
  that needs to pass that vector to another crate in Rust. Both
  `rust.repeated` and `rust.resize` call
  `rust.reserve_items(xs, size)` before growing a list. A capacity
  overflow raises `RustPanic` before the first clone.
- **Growing a vector preserves the record's clone behavior.** For a
  `Vec` stored as a Jac list of local `Copy` records, `port` lowers
  `rows.resize(n, value)` to `rust.resize`. The length and fill expressions
  run once in order, even when the list is already long enough.
  Growth reserves capacity, calls the record's `Clone` method for each
  new slot except the last, and puts the supplied value in the last
  slot. A shorter length keeps the existing prefix.
- **A local collection can choose how to accept items.** The Jac `rust`
  module provides `Extend[T]` with `extend(iter: Iterable[T])` and
  `FromIterator[T]` with the static method
  `from_iter(iter: Iterable[T]) -> Self`. When translating a Rust call
  such as `ledger.extend([a, b])` or
  `let ledger: Ledger = [a, b].into_iter().collect();`, `port` runs the
  method declared by the local record. Array expressions run in order
  before the call. The method can stop early, skip items or transform
  them. A local collection can take an array or vector of scalars or
  scalar tuples, a vector represented by a Jac list, a half-open integer
  range or an iterable forwarded from another function. A consumed
  native vector yields one item at a time. A closure mapping a range to
  pairs runs only as far as the collection asks. For scalar items and
  scalar tuples, an array read with `iter().copied()` or
  `iter().cloned()` stays available after the call.

  A record can implement `Extend` for several distinct scalar types and
  tuples of scalars. For example, `Bag<T>` might implement both
  `Extend<T>` and `Extend<(i32, T)>`. The receiver's type arguments and
  the iterator item type select the implementation. On `Bag<char>` the
  two interfaces are `Extend[Char]` and `Extend[tuple[i32, Char]]`.
  Generic character items and tuple slots use `rust.Char` to keep them
  distinct from strings. Keep borrowed items, overloaded `from_iter`
  methods and other ambiguous calls in Rust.
- **An iterator can yield `None` as an item.** For a Jac
  `Iterator[T]`, `rust.next_item[T](items)` returns `Option[T].Some(item)`
  when the iterator yields and `Option[T].None()` when it stops. This
  keeps a Rust unit value `()` distinct from exhaustion. For example,
  a mapped range yielding three units gives three `Some(None)` results
  before the first absent result. Each call resumes the existing iterator
  and leaves it available to its caller.
- **A Rust iterator may resume after returning no item.** For values that
  cannot themselves be `None`, `rust.Stepper[S, T](state, advance)` owns the iterator
  state of type `S`. Each call to `next()` lends that state to `advance` as
  `&mut S` and returns `T | None`. A `for` loop
  stops on the first `None`, and a subsequent call can still return a value.
  Port uses this for saved native `map` and `filter_map` chains when rustc
  confirms that calling the underlying iterator's `next()` preserves dispatch.
  A consuming Rust loop takes ownership of the saved iterator. Its source
  drops when the loop exits, even on `break` or `return`. An unused iterator
  drops at the end of its scope without requesting an item.
  A private Rust helper whose whole body is `Box::new(source)` can pass the
  saved iterator through as an owned type parameter in Jac. The input and
  result must agree on the item type and lifetime. The call transfers the
  current position, including the ability to resume after `None` when the
  source supports it.
  A helper that can return either the saved iterator or a vector’s
  consuming iterator uses `own rust.Cursor[T]`. Both `rust.Stepper[S, T]`
  and `rust.IndexedCursor[T]` implement this interface. A Rust vector
  keeps its native iterator. For a vector represented as a Jac list,
  `rust.IndexedCursor[T].of(items)` retains the list and its current index.
  For `Box::new(items.into_iter().map(|(row, _)| row))`, the stepper
  stores the cursor and calls the closure only when the caller requests
  a row. A `filter_map` step skips absent results on that same request.
  Stopping the loop early leaves the remaining rows unprocessed.
  Choosing the replacement releases the old source when its scope ends.
  If the helper consumes the old source with `collect()`, it drops the
  source before the next statement runs.
- **Sorting by a comparator keeps ties in input order.** For a vector held
  as a Jac list, `rust.sort_by(items, compare, Ordering.Less)` sorts the
  list in place. The callback receives two items and returns a Rust
  `Ordering`. A result of `Ordering.Equal` keeps their relative order.
  Port uses this form for a closure over values it can safely retain.
  A vector that stays in Rust uses its own `sort_by` method.
- **A local iterator can inherit `fold` from the Jac `rust` module.**
  Use `NullableIterator[T]` when `next()` returns `T | None`, or
  `OptionIterator[T]` when it returns `rust.Option[T]`. Both advance the
  cursor from its current position. A call such as
  `items.fold[int](0, add)` passes the running total and each item to
  `add` in turn. The first absent item ends the fold. An empty iterator
  returns the initial value without calling `add`. The caller retains
  its Jac cursor. When port translates Rust's consuming `Iterator::fold`,
  it binds the cursor for the duration of the call and preserves any
  explicit Rust override. A conditional implementation can also provide
  `size_hint()` through `IteratorSizeHint` with the same type constraints.
  It returns a lower bound of type `usize` and an optional upper bound on
  the number of remaining items. An upper bound of `None` means unknown.
- **A local iterator can advance from either end.** When a local struct
  implements `DoubleEndedIterator` for all its instances, port translates
  `next_back()` as a mutable method on the same cursor as `next()`. Calling
  one can exhaust the other. An inherent `next_back()` and an explicit
  `DoubleEndedIterator::next_back(&mut steps)` keep their separate
  implementations. A call through a generic `DoubleEndedIterator` bound
  still requires a conformance that port cannot translate.
- **A saved enumeration borrows its boxed slice.** Port translates
  `bits.iter().enumerate()` on a `Box<[bool]>` to
  `EnumeratedSlice[bool, Box[[bool]]](&bits, usize(0), bits.len())`.
  `EnumeratedSlice` comes from `rust` and `Box` from `std.boxed`.
  Its last argument is the exclusive end. With either `next()` or
  `next_back()`, each pair holds the original index and the scalar value.
  A clone advances independently. The slice stays borrowed until the
  last use of all its cursors. Port refuses comparisons of element
  addresses and a mix of boxed and inline storage for the same saved
  iterator type.
- **A saved flatten keeps the source cursor.** For a local iterator
  `Rows` yielding `Option<Row>`, port stores `rows.flatten()` as
  `rust.FlattenOptions[Row, Rows](rows, fused)`. The source implements
  `rust.OptionIterator[Row | None]`. Each `next()` skips absent rows
  and returns the first present row or `None` when the source ends.
  After the end, the adapter stops polling the source unless rustc
  confirmed an implementation of `FusedIterator` (`fused = True`).
  In that case Rust forwards even those later calls, so the source
  can still have observable effects. The cursor retains any borrows
  the source holds. Port needs a concrete value iterator with the
  default `flatten` and `fold`, no significant destructor, and items
  representable as a nullable scalar or plain local value record.
- **A saved enumeration of a local iterator owns its position.** For
  a concrete local iterator `Names`, port can store `names.enumerate()`
  as `rust.Enumerate[Names]`. Its `next()` advances the source once and
  increments the index only when the source yields an item. For example,
  a group name of `None` in an iterator of `Option<&str>` gets an index.
  If the source yields another item after exhaustion, numbering resumes
  where it stopped. A `for` loop also starts at the saved position.
  When the source implements `Debug`, the enumerator formats its current
  source as `iter` and its next index as `count`.
  When the source implements `Clone`, `cursor.clone()` calls the source's
  `Clone` method once and copies the next index. A struct that derives
  `Clone` can also hold a shared reference to a local record alongside
  the cursor. Both copies borrow the same record, which need not
  implement `Clone`.
  `size_hint()` and `count()` use the source's overrides. Without them,
  `default_size_hint()` reports an unknown count and `default_count()`
  steps to exhaustion. The source needs one supported `IteratorStep.Item`,
  the default `enumerate` and `fold`, and no observable destructor.
- **An iterator can lend records to a stored callback.** A bound such as
  `F: FnMut(&Input<'_>, &mut Count) -> bool` on the iterator implementation
  lets each call read its input and update a separate inline record. Each
  borrow must have an independent lifetime, including the lifetime inside
  `Input`. A callback can return a local record or a value such as
  `Result<Option<Count>, Issue>` when the records have no loans and no
  significant destruction. Returning the input reference or requiring a
  specific lifetime keeps this implementation in Rust. A wrapper around
  the iterator can forward that same callback signature.
- **A local adapter can forward another iterator's items.** For an
  implementation with `I: Iterator + ExactSizeIterator`, port uses
  `I: IteratorStep & ExactSizeIterator` from `rust` and `std.iter`.
  `IteratorStep.next_option(it)` advances the input once and returns
  `rust.Option[I.Item]`, even when the input uses `None` for exhaustion in
  its own `next()`. A numbered item can have type `tuple[usize, I.Item]`.
  The input needs a local step with a single associated item type.
  A native input without this contract or a different interface giving
  the input another `Item` can prevent this translation.
- **A private iterator extension can construct an adapter.** For a
  crate-private trait extending `Iterator` with one empty blanket
  implementation, port can turn each default method into a generic
  function. The method takes only `self` by value, requires
  `Self: Sized + ExactSizeIterator`, and returns a local adapter over
  `Self`. A call needs a concrete local iterator and rustc's selection
  of that default. Keep public extension traits, overrides and uses of
  the extension as a bound or trait object in Rust.
- **A cloned array zip advances independently.** When a function takes
  `Iterator<Item = (A, B)> + Clone + ExactSizeIterator` for two concrete
  scalar types, `port` can pass a zip that consumes two fixed arrays by
  value. It captures each array once and uses `rust.IndexedCursor[tuple[A, B]]`
  to read the pairs on demand. Both bounds of `size_hint()` equal the
  number of remaining pairs, limited by the shorter array. Calling
  `clone()` copies the current position and shares the saved arrays.
  Reading the clone leaves the original position unchanged. A private
  function can receive zips of different array lengths. Each cursor
  carries its own limit, so the array lengths need no Jac type parameters.
- **The default `ExactSizeIterator.len()` checks both bounds.** Import
  `ExactSizeIterator` from `std.iter`. A Jac conformer can define
  `def size_hint -> tuple[usize, usize | None]`. The inherited `len()`
  calls that method once, raises `RustPanic` if the upper bound is absent
  or differs from the lower bound, and returns the lower bound otherwise.
  The default hint is `(usize(0), None)`. A conformer can override `len`
  directly. This default works on local and generic Jac types.
- **Formatting supertraits use the Jac implementation.** If a trait requires
  Rust's `Debug`, define `__repr__` on the Jac class. For `Display`, define
  `__str__`. A worker that formats a borrowed implementation calls these
  methods under the same checks as a regular trait method.
- **The compiler checks the fields and the code the worker can reach**
  ([E1542](../reference/diagnostics/e15-2.md#e1542)). A numeric field is safe
  to read. An imported Rust value must be one rustc proves is `Sync`. Keep
  mutable collections and outstanding loans out of the object. A method can
  read a ticket through its `&self` method. It cannot change the ticket, even
  through a local alias, use mutable module state, call raw C, or start a task.
  These checks apply to helpers too. The compiler refuses a call when it
  cannot establish which implementation will run.
- **A callback may write to an output that Rust lends exclusively.** A trait
  method taking `&self` and `out: &mut Output` may use `out.push(value)` on the
  Jac side. The compiler checks the original parameter against the Rust
  declaration. Reassigning the parameter loses that permission. The receiver
  and its fields stay shared. Required associated functions without a receiver
  undergo the same checks on the code they call.
  You can pass the original output to another Rust method with a scoped
  mutable parameter, including through a generic function. A value created
  inside the worker can be changed there. Replacing it with a field of the
  shared receiver loses that permission.
- **A borrowed callback argument is valid only during the callback.**
  If Rust lends a callback an `item`, the callback can read it. Saving
  the handle in a field with `self.saved = item` or assigning it to a
  global is a compile-time error (E1306). This applies even if the
  callback raises an exception. A mutable loan lets you modify the value
  while Rust retains ownership. Returning a `Copy` value by value copies
  it while the loan is valid.
- **A trait object Rust makes or takes as a type of its own** (`Box<dyn Fn(u32) -> u32>`, a
  `dyn` of any trait, its arguments and associated types part of its type) is a class of the
  import, which a program holds and gives back as any other:
  `apply_twice(adder(u32(3)), u32(4))`, of `adder(k: u32) -> Box<dyn Fn(u32) -> u32>` and
  `apply_twice(f: &Box<dyn Fn(u32) -> u32>, x: u32) -> u32`.
- **A trait's provided methods** are the interface's defaults, and their bodies are Rust's
  own: `std.io.Write` requires `write` and `flush`, and has `write_all` and `write_fmt` as
  defaults. A provided method may take a `&` or a `&mut` of a class the import gives, which it
  is given as that class, lent (mutably for `&mut`), as a function is: `std.io.Read`'s
  `read_to_string(buf: String)` fills the `String` it is given. A provided method
  can return an associated type such as `Self::Output` on a trait with no type
  parameters when the projection uses the trait's own lifetime arguments. The
  conformer's choice of `Output` gives the call its result type, including
  `None` for Rust's `()`. Other uses of `Self` outside the receiver and methods
  that are unstable or hidden from the trait's documentation are left out.
  When a provided method of `Visit<'v>` takes a shared `&View<'v>`, Rust
  can call a Jac object's override with the original view. The callback may
  read that view during the call. Storing it in the receiver reports E1306
  and lending it mutably reports E1331. Rust chooses the lifetime of that
  argument, so Jac cannot call the default directly.
  A default with extra bounds such as `where Self::Item: PartialOrd` is available on
  a concrete Rust type when rustc proves those bounds. For example, importing
  `Iterator` for a cursor of unordered items still lets you call `next()`, but
  `is_sorted()` requires ordered items. These conditional methods are available
  on non-generic traits for bounds that resolve without lifetime assumptions.
  They are omitted from the general Jac interface.
  If the import cannot forward a Jac override of a provided method to Rust,
  generating the callback reports E5190. A Jac conformer that gives no
  method of a default's name
  takes the default, which calls Rust's provided method on it: Rust's type for the conformer
  is the conformer's value, a `struct` its `repr(C)` twin, lent by its address, and an `obj` a
  handle Rust owns, whose `Drop` lets the object go, where Rust keeps it, and the object's
  address for the call, where Rust takes it as `&self` or `&mut self`; Rust calls back into its Jac methods,
  each one the trait requires and each provided one the conformer gives itself, which then
  overrides Rust's. So Rust's `write_all` loops on the Jac `write`, and `Hasher`'s
  `write_i8` calls the conformer's own `write_u8` where it has one. The method is the
  conformer's, called on it in place: a struct's fields are written where the struct is, as
  Jac passes `self` to any method. A struct conformer holds numbers alone, since its address
  is given to Rust as C plain data; a default taken by one that holds anything else, or by a
  generic conformer, is E5090.
- **A function a trait requires that takes no `self`** is a static function the interface
  requires (`static def label -> u32 abst;`), given static by a conformer and called through the
  type: `std.default`'s `Default` requires `` static def `default -> Self ``, so `T.default()`
  under `[T: Default]` makes a `Fresh` of the program as its own `` static def `default `` does,
  and a `String` by Rust's `<String as Default>::default()`. Rust's provided methods call a Jac
  conformer's static function back, with no `self`: a trait's `fn twice(&self) -> u32 {
  Self::label() * 2 + self.weight() }` reaches the Jac `label`. One that gives `Self` gives Rust
  a value it owns: a struct's fields, written where Rust holds it, or an object's handle, which
  Rust releases when it drops the value; one that takes `Self` is given Rust's value, a struct
  as a copy and an object as the object. So a trait's `fn fresh_tag(&self) -> u32 { let mut m =
  Self::made(); m.absorb(Self::made()); m.tag() * 100 + self.tag() }` makes two conformers of
  the program through its `static def made -> Self`, and lets each go. A provided function that
  takes no `self` is left out.
- **A trait's lifetime parameters stay in Rust.** An implementation of
  `Count<'a, 'b>` in Jac names `Count` and supplies its methods. The generated Rust
  implementation must hold for both lifetime parameters independently. Rust checks that
  implementation and resolves native implementations' associated types and constants.
  When a generic function returns an associated type such as
  `<T as Measure<'a>>::Amount`, a concrete result such as `u32` carries no loan of
  the callback. If the result still has a lifetime after rustc resolves the type, the
  import checks which inputs can supply that lifetime.
- **A synchronous visitor can contain a borrowed Rust handle.** For a trait
  such as `Counter`, a Jac object can store a borrowed handle and read it in
  the implementation of `fn read(&mut self) -> u32`. A function such as
  `fn reading<T: Counter>(t: &mut T) -> u32` can call it through
  `reading[Given](&mut g)`. The generated wrapper lends the object for the
  call. Its methods take borrowed receivers and return scalars or unit.
  A Jac implementation can receive scalars, shared handles such as
  `&View<'v>` and non-borrowing `Copy` handles. A shared argument cannot
  be mutated or kept after the callback. A call taking the visitor by value or requiring
  `T: 'static` is refused.
- **A visitor can return its own borrowed context.** For a trait such as
  `Observe<'v>` with `fn context(&mut self) -> Self::Context`, the Jac object
  can give `comptime Context: type = Ctx;`, declare a required field
  `has ctx: Ctx;` and define `def context -> Ctx { return self.ctx; }`.
  When several fields have this type, the accessor selects the one
  passed to Rust. A conditional choice between fields gives E5190.
  Rust must confirm that `Ctx<'v>` is invariant in its only lifetime and
  implements `Copy` for every lifetime. The accessor must return the field
  directly. The object must have no subclasses or custom initializer.
  Replacing the field or taking it through an alias is E1319.
  A call like `observe[Given](&mut g)` requires a synchronous Rust function
  of the form `fn observe<'v, V: Observe<'v>>(v: &mut V) -> u32`. The
  result can be a scalar or unit. The other visitor methods can receive
  the same arguments as a synchronous visitor above.
  Rust receives a copy under a shared loan of the context for the call.
  A mutable use through an alias during that loan raises `RustPanic`, as
  does re-entering the visitor while Rust mutably borrows the context.
  A bound of `Observe<'static>` cannot borrow this context.
- **A visitor can lend a non-`Copy` owner.** A trait such as
  `Visit<'a, 't: 'a>: Sized` can require a single getter
  `fn owner(&self) -> &'a Tree<'t>`. The Jac object declares
  `has current: &Tree;` and `def owner -> &Tree { return self.current; }`.
  The field is fixed after construction. The getter must return it
  directly, and the object can have no subclasses or custom initializer.
  Use a named tree with its own native handle. For
  `fn inspect<'a, 't: 'a, V: Visit<'a, 't>>(v: &mut V) -> u32`,
  `inspect[Given](&mut g)` lends the original tree for the duration of
  the call. The inner lifetime `'t` belongs to the data the tree holds.
  Returning from the call ends the visitor loan, leaving the tree with
  its original owner. A guard with a shared `Deref` implementation
  valid for all its lifetimes can also lend the tree. Other borrowed
  projections raise `RustPanic` at the crossing.
- **Rust chooses references tied to the visitor's lifetime.** For a provided
  method such as `fn visit_block(&mut self, block: &'a Block)` on
  `Visit<'a>`, Rust can call its own default or a Jac override. The
  override borrows the original block during that callback. Even if
  `Block` has no lifetime parameters, Jac cannot call the inherited
  default with an arbitrary block borrowed just for the call.
  A native default taking a non-borrowing `Copy` identifier by value
  can be called from Jac. The caller can still use the identifier after
  the default calls back into the visitor.
- **An indexed visit can start in Jac.** Suppose `Given` implements
  `fn record(&mut self, sample: &'a Sample<'t>)` by calling
  `descend[Given](self, sample)` on a native function with the same visitor
  and input lifetimes. After `g = Given(current=t);`, call
  `g.record(t[0]);` or `g.record(g.current[0]);`. Rust must provide a unique
  `Index` implementation on `Tree<'t>` with output `Sample<'t>`. The key
  must be `usize` or a non-borrowing `Copy` handle. The call evaluates the
  key once. Rust indexes the original tree and lends its result to the
  override. A recursive call under the same visitor uses that same loan.
  An unrelated tree or an ambiguous constructor binding gives E1053.
  For a named guard, use `g = Given(current=t.deref());` followed by
  `g.record(t.deref()[0]);`. The two calls to `deref()` can return
  different trees. The visitor keeps the first, and its argument comes
  from indexing the second. Both calls must use the same guard binding.
  The guard stays shared while the visitor borrows it.
- **An override can give the same visitor and argument back to Rust.**
  For example, an override of `fn visit(&mut self, path: &Path<'v>)`
  on that visitor can call `walk[Given](self, path);` for a function
  `fn walk<'v, V: Observe<'v>>(v: &mut V, path: &Path<'v>)`. The function
  must return unit for this visitor. The input must identify one method
  and parameter on the trait. Passing an alias, a reassigned parameter,
  or arguments from outside that method gives E1053. Rust calls the
  function with its original references. Each recursive visit has its own
  pair, active only while Rust calls the override. Using another receiver
  or argument, or calling outside that visit, raises `RustPanic`.
- **A visitor can run on its own context.** For an inherent method
  `fn drive<V: Observe<'v>>(self, v: &mut V) -> u32` on `Ctx<'v>`, pass
  the same handle to the visitor's constructor and to the method.
  For example, `current = s.ctx(); g = Given(ctx=current);` allows
  `current.drive[Given](&mut g)`. The receiver must be a parameter or a
  local with one stable binding. The visitor must be a local initialized
  directly by its constructor. A different handle or a reassignment of
  either binding gives E1053. Rust receives the same context copy that
  the visitor returns under the shared loan.
- **A trait's associated type is the interface's type member**, bounded as the trait bounds
  it: `std.hash`'s `BuildHasher` has `comptime Hasher: Hasher;` and requires
  `def build_hasher -> Self.Hasher abst;`. A Jac conformer gives the member a type
  (`comptime Hasher: type = Fold;`, `Fold` a struct of the program that conforms to `Hasher`),
  which is the type Rust's impl names for it, so under `[B: BuildHasher]`, `b.build_hasher()`
  is a `B.Hasher` with `Hasher`'s methods, Rust's provided `write_u32` among them; a Rust type
  conforms with the type rustc gives (`comptime Unit: type = u64;`). A bound the import gives
  as an interface is read with the trait, whether or not the program imports it.
  For a local generic call with `BuildHasherDefault<H>`, where `H` is a local inline
  record without loans or drop, the port can use `BuildHasherDefault` from
  `rust.hash`. It requires rustc to confirm that the builder is zero-sized and
  needs neither a loan nor a destructor. When `H` implements both `Hasher` and
  `Default`, each call to `build_hasher()` returns a fresh `H.default()`.
  A native Rust container still needs a native hasher.
  A bound can take the containing trait's lifetime parameters in order. For example,
  `trait Visitor<'a> { type Filter: Tag<'a>; }` requires a `Filter` that implements
  `Tag` for the same lifetime. Rust checks that requirement on the generated implementation.
  A bound declared by a Rust trait can also accept the unit type. For example,
  `type Output: Complete` accepts `comptime Output: type = None;` when rustc
  confirms `(): Complete` and `Complete` takes no type or lifetime arguments.
  This evidence applies only to the Rust bound. It gives `None` no Jac methods
  or conformances.
  A trait whose associated type is bound by a marker (`type Key: Copy`), by a trait with type arguments,
  with other lifetime arguments or without an interface, or by what another associated type is (`Iterator<Item = u32>`), is
  left out with its reason (E5138).
- **An associated constant a trait requires is the interface's compile-time value member**,
  of an integer type or `bool`: `trait Scaled { const SCALE: i32; }` gives
  `comptime SCALE: i32;`, read through the type (`S.SCALE` under `[S: Scaled]`). A Jac conformer
  gives it a literal (`comptime SCALE: i32 = 4;`), which its callback impl gives Rust, so Rust's
  provided method reads `Self::SCALE` as the conformer's; a Rust type conforms with the value
  rustc evaluates (`Rod.SCALE` is `-3`). A constant of another type leaves the trait out with
  its reason (E5138).

  A trait can also provide a default, as in `const SCALE: i32 = 3;`. Leave it to Rust
  by omitting the member, or override it with a literal of the declared type inside
  `impl Item(Scaled) { comptime SCALE: i32 = 4; }`. The override belongs to that
  conformance. A same-named constant on the class itself or a different conformance
  leaves the default intact. Jac requires explicit members of the same name on one
  type to agree. When porting, conflicting definitions in the Rust source or a
  constant override on a trait with explicit type arguments are reported as E4001.
- **A Rust type conforms to each interface the import gives that rustc says it implements**,
  where the program asks for both, by Rust's own impl: `Vec[u8]` is a `Write`
  (`v.write_all(b"ab")`, `v.write_fmt(f"<{n}>")`), and a `[W: Write]` takes it.
  To an interface with a type parameter it conforms at each argument rustc says it implements
  it at, among the numbers, `bool`, `str`, `&str` and the types the program names, each an `impl` of
  its own: with `OsString`, `String` and `PathBuf` imported, `OsString` conforms to `From[&str]`,
  `From[String]`, `From[PathBuf]` and `From[OsString]`. A call chooses among them by its
  argument's type, and `into()` by the type its result is given to
  ([interfaces](../language/interfaces.md)): `OsString.from("abc")` is Rust's
  `OsString::from(&str)`, `OsString.from(s)` of a `String` its `From<String>`, and
  `o: OsString = s.into();` its `Into<OsString>`. So do the operator traits and `PartialEq`,
  whose parameter defaults to `Self`: `Duration` conforms to `Mul[u32]`, and `d.mul(u32(3))` is
  Rust's `d * 3`; `Ipv4Addr` conforms to `PartialEq[IpAddr]`, and `a.eq(ip)` of an `IpAddr` is
  Rust's `a == ip`. `==` is Rust's `PartialEq<Self>` alone, as above: of two values of
  different classes (`a == ip`) it is E1110. A reference argument other than `&str`
  is not conformed to yet.
- **Use `str` for Rust's unsized text type in a trait argument.** With
  `AsRef` imported from `std.convert`, `AsRef[str].as_ref(owner)` on an
  `Arc[str]` calls Rust's `AsRef<str>` implementation. Jac receives a string
  and the original `Arc` keeps its identity and reference count. An
  `AsRef[&str]` call requires a distinct Rust implementation for `&str`.
  In `def size[T: AsRef[str]](item: T)`, a call of `item.as_ref()` invokes
  the selected method at that point. Jac's builtin `str` uses Rust's
  implementation for `&str`. The import requires that implementation to
  work at every borrow lifetime. The native call copies the text into
  a Jac string before it releases its temporary receiver.
- **Call a Rust comparison predicate directly** when the two operands have
  different Rust types. With `import from std.cmp.PartialOrd { le }`,
  `le[Level, Filter](level, filter)` calls `<Level as PartialOrd<Filter>>::le`.
  Rust checks that exact implementation, including the order of the operands.
  Import `lt`, `le`, `gt` or `ge` from `std.cmp.PartialOrd` and `eq` or `ne` from
  `std.cmp.PartialEq`. Both type arguments must be concrete and free of lifetimes.
- **A builtin conforms to an interface the import gives by Rust's own impl**: `bytes` (Rust's
  `&[u8]`), `str` (`&str`), `int` (`i64`), `float` (`f64`), `bool` and the sized numbers, to each
  interface rustc proves for its Rust type with no type argument or one supported concrete
  argument, where an annex
  neojac ships gives the builtin no conformance of its own (`Clone`) and the trait's methods take
  and give `Self` as their receiver alone. `b"ab".read_to_string(s)` and
  `Read.read_to_string(b"ab", s)` are Rust's `<&[u8] as Read>::read_to_string`, the slice made
  for the call and dropped after it, as Rust drops `&mut &*v`'s; a trait whose methods take or
  give `Self` otherwise (`Ord`, `Default`) gives a builtin no conformance yet. **A `str`
  conforms by Rust's impl for `char`** where the trait is implemented for `char` and not for
  `&str`: a text of one character crosses as the `char`, and one of another length raises
  `ValueError` where it crosses (`a Rust char is one character, and self is a text of 2`), so
  `"e".is_vowel()` of a `trait Vowel` that Rust implements for `char` is
  `<char as Vowel>::is_vowel('e')`. Where Rust implements the trait for `&str` too, a text
  conforms by that impl alone, and the one for `char` is left out.
- **An unsized struct** (`CStr`, `Path`, `OsStr`), which a reference to is two words, is held
  only as that reference: the class the import gives of it (`import from std.ffi { CStr }`) is
  `&CStr`, the reference's two words, which borrows what it was made from, as a slice does
  (below), and is never made, kept or passed as the struct itself. Its functions and its methods
  are the struct's: `CStr.from_ptr(p)` gives one, `c.to_bytes()` reads it (`Slice[u8]`, whose
  `bytes(...)` is its bytes), and a `PathBuf`'s `as_path()` lends its `Path`, whose `is_absolute()`
  and `as_os_str()` it has.
- **A function Rust marks `unsafe` that takes a raw pointer** (`CStr::from_ptr`) is given, a
  `*const T` or `*mut T` of a number a `ptr[T]`: what it requires of the pointer is what the
  program's own `ptr[T]` already answers for. A result whose lifetime is the function's own
  and that no input can supply (`from_ptr`'s `&'a CStr`) carries nothing a caller lends.
- **An imported unsafe free function or inherent method without a raw pointer**
  takes an explicit final argument. With `import from rust { Unsafe }`,
  `Choice.auto(Unsafe.AssumeValid)` acknowledges that the caller has met the
  safety requirements of Rust's `Choice::auto()`. The argument performs no
  runtime check. Review the original contract at each call, including any
  obligations that continue after the function returns. Omitting the argument
  gives E1050. Unsafe trait methods are still unavailable.
- **A raw pointer result** to a number crosses as `ptr[T]`. For example,
  `CStr.from_ptr(p).as_ptr()` returns the address `p`. Keep the original storage alive while
  using the pointer, and respect Rust's rules for reading or writing it. A raw pointer does
  not keep its owner alive. A native Rust `Copy` argument or receiver that holds no loans can
  pass by value. For example, `p.as_ptr()` on `NonNull[u8]` leaves `p` usable, and
  `alloc(layout, Unsafe.AssumeValid)` leaves the same `Layout` available for deallocation.
  The import refuses pointer results from calls that consume an owner, pass a value carrying
  loans by copy, or make a temporary copy of borrowed data such as a scalar, text or bytes.
- **A direct call to a dependency’s `#[track_caller]` function** can retain its
  Rust source location. For example, port writes `home["src/lib.rs", "8", "5"]()`
  to preserve the file, line and display column that Rust reports, including
  the call site of a macro. The file is relative to the source root used by
  `file!()`. Both numbers start at one. These arguments work on safe, non-generic
  free functions with a direct call. A function that itself forwards its caller
  must stay in Rust.
- **A Rust free function taking `fmt::Arguments`** can receive a format string and typed
  inputs. For example, `report["error {0} at {1}", &Error, i32](err, n)`
  lets Rust build the arguments at the call. The function may skip formatting or repeat it.
  `report["fixed"]()` passes a literal that `as_str()` can read. Use numbered positions,
  double literal braces, and supply values in the order of the types. Rust checks the
  `Display` or `Debug` requirement for each position. A count such as `{0:1$}` requires
  a `usize` in position 1. E1625 reports an unsupported format or missing instance.
  A local value can supply its text with a callback. For example,
  `report["{0:?}", Callable[[bool], str]](render)` calls `render(True)` for
  each use of the position and `render(False)` for a `{0}` position. Rust
  borrows the callback for the call. The callback takes no formatting
  options, so alternate format, width and precision require native inputs.
- **An ordinary `str` argument** passes already formatted text when Rust declares
  a `fmt::Arguments` parameter with its own lifetime confined to that call.
  For example, `w.write_fmt(f"a {x} b")` formats `x` before the first write.
  In Rust, `write!(w, "a {} b", x)` can format `x` between writes.
- **A generic input instantiated as `Arguments`** takes the Rust handle itself.
  So does `fn reuse<'a>(a: Arguments<'a>) -> Arguments<'a>`, whose result can
  retain the input. With `import from std.fmt { Arguments }` and
  `import from std.convert { From }`, `Arguments.from(reuse(value))` preserves
  the loans of the original Rust value. Passing a string to `reuse` is E1053.
- **An import that comes to declarations alone needs no Rust on the target.** The module the
  import makes needs Rust's code where it holds a function, a class or a method of Rust's, each
  a shim compiled into the program, or a Jac conformer's callback impl; where it holds none, it
  is Jac alone: interfaces whose required methods are the program's, and the annexes neojac
  ships, which conform Jac's own types. Such an import (`import from std.clone { Clone }`)
  builds on every native target and on wasm32, rustc reading the traits on the machine that
  builds, and links no Rust. On a target with no Rust (wasm32), an import that needs Rust's code
  is E5090 where it is imported, and a provided method, whose body is Rust's, is E5090 where it
  is called (`h.write_u8(u8(7))` of a `[H: Hasher]`), not where the interface is named. In a
  node and a cpython space the import makes the same module, and a conformance written apart
  from its type is not built there yet (E5090), the annex of `std.clone` among them.
- **Annexes neojac ships.** The module the import gives for a Rust module path may have an
  impl annex neojac ships in its runtime, as any module may: `rt/rust/std/clone.impl.jac` is the
  annex of `std.clone`. It holds `impl` blocks alone, and no import: what it asks of rustc's
  reading is what its `impl` heads name, the interface of each conformance (`impl int(Clone)`
  asks for `std::clone::Clone`). Where the program imports an item of that path, the annex is a
  file of the module the import makes for the program (one module for all of a program's Rust
  items, made from rustc's reading of them), so what it declares stands in the trait's own
  module. The annex of `std.clone` gives the conformances `std` gives the types Jac holds as its
  own: `bool`, `bytes`, `float`, `f32`, `int`, the sized integers of 8 to 128 bits and `str`
  conform to `Clone`, so `[T: Clone]` takes them, and `x.clone()` of one is the value. An
  interface an annex names that the reading does not give under that name is E5279.
  `neojac check rt/rust/std/clone.impl.jac` and `neojac precommit` of it check the annex with
  the module the import gives for its path, as a program that imports what its heads name gets
  it, and report what is wrong in it at its own lines.
- **A closure** Rust calls before it returns (`then_with`, `map`) is a Jac lambda, and an exception
  it raises passes out through Rust to the Jac that called it. Its parameter is a `&Callable`:
  Rust borrows the closure for the call, so a closure that carries a borrow (one that names a
  struct the function borrows) is given to it, as to any `&Callable`
  ([borrows](../language/ownership-borrows.md)). A closure whose parameter is a reference to
  another crate's value (`Option<&Ipv4Addr>`'s `is_some_and`) takes it as that borrow,
  `lambda (f: &Ipv4Addr) -> bool { return f.is_private(); }`, lent for the call: kept or
  returned from the lambda, it is E1306. One whose parameter is a reference to a number or a
  `bool` (`Vec<u32>`'s `retain`, whose closure takes a `&u32`) takes the number, as a
  function's `&u32` parameter is: `own.retain(lambda (i: u32) -> bool { return i != skip; })`.
- **Immutable byte slices and text passed to a callback** arrive as Jac `bytes` and
  `str`. The callback gets a copy of each input before Rust can reuse its buffer.
  The copy preserves embedded zeros, non-UTF-8 bytes in a byte slice and empty
  inputs. A mutable slice would need to update the same storage, so this
  conversion does not apply to `&mut [u8]`.
- **A closure's result fixes the type parameter it is.** Where a method or a function is generic
  over what a closure it takes gives (`Option::map<U, F: FnOnce(T) -> U>`,
  `catch_with_exit_code<T: Termination>(f: impl FnOnce() -> T)`), its instance is the one the
  lambda's result names: `Option[u32].Some(u32(7)).map(lambda (x: u32) -> Ipv4Addr { ... })` is
  Rust's `map` at `U = Ipv4Addr`, which the import makes because the program's lambda gives an
  `Ipv4Addr` at a call of `map`, and to which `check` binds the call by the lambda's result
  type. A bound on the parameter (`T: Termination`) holds by rustc's own answer for that
  instance. A lambda declared `-> None` selects Rust's unit type `()`. The closure may also
  give a number, a `bool` or a value of a class the import gives. Rust takes that result by
  value, copying a `Copy` value and moving any other value out of the Jac object.
- **A closure Rust keeps** (`pub fn new(f: impl Fn(i64) -> i64 + 'static) -> Hook`, which the
  `Hook` holds and calls whenever it is fired) is a Jac lambda too, given to a method or to a
  function, by value: one that carries a borrow is E1306 there. It lives, with what it captured, until Rust drops what holds it, as a closure a Jac
  value keeps does. An exception it raises passes out through Rust to the Jac whose call into
  Rust was running it (`hook.fire(3)`). One that captured a borrow and is called once the
  borrow's owner is gone raises `RustPanic`.
- **A closure Rust may call on a thread of its own** (one bounded by `Send` or `Sync`) is not
  given: a program's Jac runs on the threads the program starts. The method or function that
  takes it is left out, and a call of it says so (E5138).
- **A panic** is the Jac exception `RustPanic`, of `import from rust { RustPanic }`.
  A Jac exception raised in a callback travels through Rust in the panic payload.
  If Rust catches and drops that payload, the exception is handled. If Rust resumes
  unwinding with it, Jac receives that same exception, even after other callbacks have raised.
- **A call that Rust could not have written is refused before Rust runs**, with `RustPanic`:
  a value borrowed mutably while the call borrows it another way (`given(&mut c, c)`, `a
  value is borrowed mutably while it is borrowed`; a Jac `obj` that conforms to a trait lent
  as a `&mut dyn Trait` beside the same object given another way, `walk_boxed(&mut c, d)` with
  `d = c`, is refused so too), and a value of a class the import gives
  taken by value while the call borrows it or takes it again (`joined(c, c)`,
  `joined_ref(c, c)`, `c.eaten(c)`: `a value is moved while it is borrowed or moved`). A
  refused call takes none of its arguments: what it was given by value, alone or in a
  tuple, is the caller's after. Its receiver taken by value (`def merged(self: own
  Count, ..)`) is consumed as Jac's `own self` says of any method, refused or not: on a
  refusal the import drops the Rust value, and the receiver reads as moved after (`a value
  is used that Rust moved`).
- **A value whose drop runs code** (rustc's significant drop: a guard, a lock, a collection) is
  dropped where its `own` owner's scope ends, as Rust drops it. A local or a field with no
  ownership annotation is a managed place, which shares it and drops it when its last reference
  goes; an `own` binding takes it only from where it is made, not from such a place (E1637;
  [Ownership](../language/ownership.md#values-whose-drop-runs-code-dropped-where-their-scope-ends)).

```jac
import from rust { RustPanic }
import from std.cmp { Eq, Ord, Ordering, PartialEq, PartialOrd }
import from std.collections { BinaryHeap }
import from std.io { ErrorKind }
import from std.option { Option }
import from std.vec { Vec }

def order_of(a: u32, b: u32) -> Ordering {
    if a < b {
        return Ordering.Less;
    }
    return Ordering.Greater if a > b else Ordering.Equal;
}

"""A job, ordered by its rank, the lowest first."""
struct Job(Ord, PartialOrd, Eq, PartialEq) {
    has start: u32 = 0,
        rank: u32 = 0;

    def cmp(other: &Job) -> Ordering {
        return order_of(other.rank, self.rank).then(order_of(other.start, self.start));
    }

    def partial_cmp(other: &Job) -> Option[Ordering] {
        return Option[Ordering].Some(self.cmp(other));
    }

    def eq(other: &Job) -> bool {
        return self.start == other.start and self.rank == other.rank;
    }
}

with entry {
    heap: own BinaryHeap[Job] = BinaryHeap[Job].new();
    heap.push(Job(start=u32(0), rank=u32(3)));
    heap.push(Job(start=u32(2), rank=u32(1)));
    heap.push(Job(start=u32(1), rank=u32(1)));
    order: list[str] = [];
    while not heap.is_empty() {
        j = heap.pop().unwrap();
        order.append(f"{j.start}/{j.rank}");
    }
    print(order);
    o = Ordering.Less;
    print(o.reverse(), Ordering.Equal.then_with(lambda -> Ordering { return o; }));
    print(ErrorKind.NotFound(), ErrorKind.NotFound() == ErrorKind.Other());
    pairs: own Vec[tuple[u64, u32]] = Vec[tuple[u64, u32]].new();
    pairs.push((u64(3), u32(7)));
    pairs[0] = (u64(4), u32(8));
    print(pairs.len(), pairs[0]);
    try {
        Vec[u32].new().pop().unwrap();
    } except RustPanic as e {
        print("panic:", e);
    }
}
```

```output
['1/1', '2/1', '0/3']
Ordering.Greater Ordering.Less
entity not found False
1 (4, 8)
panic: called `Option::unwrap()` on a `None` value
```

For a local record implementing `AsRef<[u8]>`, `neojac port` keeps the
`AsRef[bytes]` bound on a generic function. Each call of `as_ref()` runs at
its original point in the body. Generic projections name the target explicitly,
as in `AsRef[bytes].as_ref(data)` and `AsRef[str].as_ref(data)`. A function
can forward its type argument even when a value supports both projections.
A getter that updates a counter can therefore
return a different byte sequence on each call. A record with several
`AsRef` targets gives E4001.

Rust's unsized `[u8]` target appears in Jac as `AsRef[bytes]`. Text supplies
its UTF-8 bytes. A byte slice or a `Vec[u8]` supplies its contents. The result
of `AsRef[bytes].as_ref(data)` is a snapshot that stays valid after the call,
including when a later call changes the vector. Use `data.as_slice()` to
borrow the vector itself. A Rust expression that observes a pointer into a
copied projection gives E4001.

For a fieldless `Copy` enum, port writes a Rust array such as
`[Key::First; 3]` as a list of three enum values. Copying the array produces
an independent list. A derived `Clone` on a containing record invokes the
enum's `clone` method for each element, preserving the behavior of a custom
implementation.

A Rust crate can implement `From<Span>` or `PartialEq<Span>` for an external
type such as `Range<usize>` when it defines `Span`. For concrete value types
that need no destruction or retained borrow, `neojac port` writes the selected
methods as Jac functions. Both `Range::from(span)` and `span.into()` call the
conversion for the destination type. The comparison `range != span` calls an
explicit `ne` when provided and otherwise negates `eq`. These functions cannot
satisfy a generic bound such as `T: Into<Range<usize>>`. Passing a value that
requires that implementation to such a function gives E4001.

When translating a Rust record such as `struct Packet<T> { marker: [T; 0], body: u8 }`,
port keeps `marker` as `array[T, 0]`. The [empty array](../accel/arrays.md)
aligns the record without occupying any bytes. Its derived Rust debug output
is `[]`. Converting an empty byte slice to `[u8; 0]` produces the same fixed
array type. The conversion checks the exact input length as it does for every
other array length. The C import rules for opaque records still apply at a
foreign boundary.

A Rust function taking one `&[u32]` can return a slice of identifiers with
`slice::from_raw_parts(s.as_ptr().cast::<Id>(), s.len())`. If `Id` is a
single-field `#[repr(transparent)]` record that implements `Copy`, port can
express that cast as a `rust.MappedSlice[Slice[u32], Id]`. Reading an item
constructs the record from the original storage. Nested transparent records
work the same way. The pointer and length must come from the same input.

The corresponding `from_raw_parts_mut` function takes a `VecRangeMut[Vec[u32]]`
and returns a `MappedSliceMut[Vec[u32], Id]`. Pass
`vec_range_mut(&mut data, usize(1), usize(3))` to select positions 1 and 2.
Assigning a whole identifier to `view[usize(0)]` writes its integer value
back to `data[usize(1)]`. The exclusive borrow lasts through the final use
of the view. A conflicting write to `data` during that borrow gives E1302.

For direct calls of `std::mem::size_of::<T>()` and `std::mem::align_of::<T>()`
with a concrete type, `neojac port` uses rustc's layout of the original Rust
type for each target. The resulting `usize` gives the size including padding
or the ABI alignment in bytes. Editing the translated Jac record leaves the
constant unchanged.

Inside a generic function, a direct `align_of::<T>()` on a type parameter becomes
`usize(alignof(T))`. The [target alignment](../language/compile-time-values.md#alignof)
is computed when Jac instantiates the function. Port follows the parameter through
calls to other generic functions and checks the Rust type arguments it finds.
Numbers, booleans, fixed numeric arrays and naturally aligned records of those
types preserve alignment. Field reordering can affect the size of such a record
but leaves its maximum field alignment unchanged. A packed or explicitly aligned
record gives E4001, as does a size query on an open type parameter. A new Jac
call to the generic function requires a type with a C layout (E1636).

When `neojac port` translates a struct update such as
`Span { start: next(), ..previous() }` on a local `Copy` value record, it evaluates
the explicit fields in written order, then evaluates `previous()` once and copies
the omitted fields. Even an update that supplies every field runs the base
expression. Updates that require a field move or borrow give E4001.

`Clone` is the interface the import gives of `std`'s trait, to which a Jac struct conforms and,
by the annex neojac ships, `int`, `str` and the sized numbers do:

```jac
import from std.clone { Clone }

struct Pt(Clone) {
    has x: int = 0;

    def clone -> Pt {
        return Pt(x=self.x + 1);
    }
}

def twin[T: Clone](a: T) -> T {
    return a.clone();
}

with entry {
    print(twin(Pt(x=1)).x, twin(3), twin("ab"), u8(7).clone());
}
```

```output
2 3 ab 7
```

`Read` is the interface the import gives of `std`'s trait, to which `bytes` conforms by Rust's
impl for `&[u8]`; an `Err` is Rust's own `io::Error`:

```jac
import from std.io { Read }
import from std.string { String }

with entry {
    s = String.new();
    got = b"read in".read_to_string(s);
    bad = Read.read_to_string(b"no\xff", String.new()).unwrap_err();
    print(got.unwrap(), s.as_str(), bad.kind(), str(bad));
}
```

```output
7 read in invalid data stream did not contain valid UTF-8
```

`BufRead` is given too, and `Cursor[Vec[u8]]` conforms to it by Rust's own impl; `bytes` does
not: Rust's `fill_buf` gives a borrow of the slice it is called on, and the slice the import
makes of a Jac `bytes` for a call ends with the call. A builtin's conformance whose required
method gives a borrow of its receiver is left out for that reason.
A provided method of such a trait whose result borrows its receiver is the one part left out:
the builtin still conforms, and a call of that method raises `NotImplementedError`, saying that
its result borrows the value made for the call.

`Write` and `Hasher` are interfaces the import gives of `std`'s traits. `Vec[u8]` conforms to
`Write` by Rust's own impl, and a Jac `obj` conforms to `Hasher`: Rust's `write_u32` and
`write_u8` call its `write`.

```jac
import from std.hash { Hasher }
import from std.io { Write }
import from std.vec { Vec }

obj Tally(Hasher) {
    has seen: list[int] = [];

    def finish -> u64 {
        return u64(sum(self.seen));
    }

    def write(`bytes: bytes) {
        self.seen += list(`bytes);
    }
}

def emit[W: Write](w: &mut W, n: int) {
    w.write_all(b"ab");
    w.write_fmt(f"<{n}>");
    w.flush();
}

with entry {
    v = Vec[u8].new();
    emit(&mut v, 7);
    print(bytes(v.as_slice()));
    t = Tally();
    t.write_u32(u32(258));
    t.write_u8(u8(9));
    print(t.seen, t.finish());
}
```

```output
b'ab<7>'
[2, 1, 0, 0, 9] 12
```

### Keys, references to numbers and ranges

- **A method generic over the borrowed form of a key** (`HashMap::get<Q>`, `contains_key`,
  `remove`) is bound once, with `Q` the key's `Deref` target: a `Vec<u8>` key is looked up by
  `bytes` (`[u8]`), a `String` key by a `str`, and a key with no `Deref` target by the key
  itself. Jac has no overloading, so this one instance stands for those Rust makes per call.
  For `Arc<str>`, `Rc<str>` and `Box<str>` keys, pass a Jac `str`. For example,
  `map.contains_key("résumé")` looks up the borrowed text without constructing
  another owner. Port keeps this map in Rust when its values are plain numeric
  records such as `#[derive(Clone, Copy)] struct Id(usize)`. Replacing a value with
  an equal key preserves the original key. A map that needs a Jac dictionary
  instead requires a lookup key with the same representation as the stored key.
- **Call-scoped Rust text arguments borrow Jac's UTF-8 storage.** Rust receives the
  exact byte length, including embedded zeros. A surrogate raises `UnicodeEncodeError`
  before the call. Strings that Rust can retain keep a separate backing buffer.
  A Rust owner converted to Jac text by `AsRef[str]` still copies its text.
- **A map is indexed by the same form**: `ranks[b"ab"]` is Rust's `ranks[&b"ab"[..]]`, through
  `Index<&Q>`, and panics where the key is missing, as Rust's does. A map keyed by a number is
  indexed by the number: `decoder[u32(1)]` is Rust's `decoder[&1]`, the item lent by the map.
  For a reference key, rustc must prove the implementation accepts the key
  for the duration of the call independently of the receiver. The importer
  checks `Index` and `IndexMut` separately. A type that accepts any `&str` to
  read but requires `&'static str` to write only provides shared subscripting.
- **A translated record can implement `Index` for scalar reads.** For
  example, `impl<K: PartialEq, V> Index<&K> for Entry<K, V>` becomes a
  conformance to `rust.Index[&K, V]` with `__getitem__` as its method.
  The bound on `K` checks `PartialEq[K]`. For a scalar key and scalar
  output, `entry[&key]` reads `entry[key]` and evaluates the key once.
  Keep the implementation in Rust if it observes the key's address,
  reads or forwards its caller location, or needs a second indexing
  implementation. Keep uses that borrow the indexed scalar in Rust.
- **A local record can use shared storage.** Port translates `Arc::new(record)`
  to `LocalArc[Record].new(record)` from `rust` when the record has no native
  representation. The record must be concrete, with no borrowed storage,
  interior mutation or observable destructor. A one-element tuple holds
  the record. `handle.get()` lends it for reading. `handle.clone()` shares
  the allocation, and `handle.ptr_eq(other)` checks whether the two handles
  share it. Distinct allocations compare false even for equal records.

  A fresh allocation can hold a local trait object. For example,
  `let a: Arc<dyn Read> = Arc::new(record)` uses
  `LocalArc[dyn Read].new(record)`. A shared method in
  `impl<P: Read + ?Sized> Read for Arc<P>` dispatches through
  `impl LocalArc[T: Read](Read)`. Converting an existing allocation to a
  trait object or widening an implementation limited to sized payloads
  gives E4001.

  Keep the allocation in Rust for weak references, reference counts, mutable
  projections, worker captures or calls through a native boundary. `Arc<str>`
  and records that the Rust import can represent retain native storage.
- **A box can hold a translated enum with payloads.** Port translates
  `Box::new(Kind::Miss { at: 42 })` to `LocalBox[Kind](Kind.Miss(at=42))`.
  `LocalBox` comes from `rust`. It keeps the enum in a heap object.
  Its `value` field can be borrowed and replaced, and two boxes compare
  by their values. Cloning a box allocates another object and clones the
  value. The enum must be local and non-generic, with no borrowed storage,
  interior mutation or observable destructor. Keep a box in Rust if you
  pass it to another crate, need its address or lend the box itself mutably.
- **A boxed slice of numbers or booleans supports indexing.** Read or
  write `bits[i]` on a `Box[[bool]]` with a `usize` position. Rust checks the
  index against the slice length and accesses the original allocation.
  Writing through a shared borrow of the box gives E1331.
- **A local key can select a record in a vector or an item in a slice.** For
  `impl<T> Index<Key> for Vec<T>` or `[T]`, port can translate a method
  returning `&self[key.offset()]`. The corresponding `IndexMut<Key>` method
  can use a different offset. The translation evaluates the key and the
  selected offset once, then checks the `usize` index. In `items[key()] = value()`,
  `value()` runs first. This applies to direct reads and writes of plain
  records in a Jac list or list view and to numbers and booleans in a
  boxed slice. In a vector of copyable tuples without interior mutability,
  `let end = &mut rows[key].1` checks the position once. When the field is
  a plain record, each successful `*end = value` updates the original row.
  A later `?` returning an error leaves the earlier writes in place. Keep
  a reference to a copied field that escapes or enters a closure in Rust.
  The offset method must be independent of `self` and of its caller's location.
- **A local key can select a byte or text range.** A Rust `Index<Span>`
  implementation for `[u8]` or `str` can return `&self[span.range()]` when
  the `Range<usize>` depends on the key alone. The receiver runs before the
  key and the selected range expression runs once. Slicing checks the byte
  limits and, for text, both UTF-8 boundaries. An `IndexMut<Span>` projection
  passed to a function taking `&mut [u8]` narrows the borrowed array's range
  and writes into the original storage.
- **A slice address keeps the original byte storage.** Port translates
  `bytes.as_ptr()` and `bytes[start..end].as_ptr()` using the original buffer
  and the checked offset. An empty tail points one past the last byte.
  A range outside the buffer raises `RustPanic`. When earlier code copied
  the slice and the original address is unavailable, port gives E4001.
  Keep the buffer alive and in place while using its raw pointer.
- **A read-only byte helper can accept both arrays and byte strings.** A
  function that reads a slice length and copies individual bytes in
  `for (i, &b) in slice[..n].iter().enumerate()` can take Jac `bytes`.
  Port follows uses through checked ranges and calls to other helpers.
  It can copy the contents of a local fixed array or range when every
  use observes only its length or byte values. A call that observes a
  pointer rules out this copy.
- **A ported byte writer can work on part of a fixed array.** For example,
  `write(8, &mut data, ByteBounds(2, 4))` lends positions 2 through 5 of
  an `array[u8, 8]`. Import `ByteBounds` from `rust`. The capacity is known
  at compile time, including through a generic function or a static method
  of a local trait. A writer can narrow its own view with
  `dst = &mut dst[1..]` in Rust. Port refuses rebinding to a different array.
  To copy into a view, `rust.copy_from_bytes(8, &mut data, bounds, raw)`
  takes a `bytes` source. With another fixed array, use
  `rust.copy_from_array(8, &mut data, bounds, 6, &other, ByteBounds(1, 4))`.
  Both functions validate the views and require equal lengths before writing.
  Invalid bounds or unequal lengths raise `RustPanic`.
- **A subscript is the `Index` conformance the import gives for each key**: every `impl Index<K>
  for T` whose key its type fixes is a conformance of `T`'s class to `rust`'s `Index[K, V]`,
  `V` its `Output`, and each `impl IndexMut<K>` to `IndexMut[K, V]`; a position (`usize`) and a
  map's borrowed key are two of them. A type indexed by several keys is subscripted by each, the
  key's type choosing the impl, as Rust's does: `thir[e]` of an `ExprId` is `impl Index<ExprId>
  for Thir`'s `Expr`, and `thir[b]` of a `BlockId` the `Block` of `Index<BlockId>`. An item of
  another crate's class is lent. A number or a fieldless enum represented by a Jac enum
  is copied. Changing the collection through any
  alias while a borrowed item is still in use gives E1302. For a class with a Rust `Copy`
  value that holds no borrow, `v[i] = item` copies `item` into the indexed place through
  Rust's `IndexMut`. A native `Vec[T]` also accepts a `Copy` value of `T` that carries
  borrows. The vector keeps those borrows, including when a function fills a slot of
  a vector passed to it. The import names `Index` and `IndexMut` in its `import from rust`.
  A program imports them only where it names them.
- **A native vector can lend a mutable item.** For example, when
  `rows` is a `Vec[Vec[u8]]`, `rows.index_mut(usize(0)).push(u8(42))` appends
  to the first row in place. The method requires an exclusive receiver
  and a Rust class item that carries no borrows. It calls Rust's
  `IndexMut<usize>`, which checks the bounds before the next argument runs.
  The outer vector stays borrowed through the last use of the row, including
  while evaluating later arguments. Port uses this method for
  `rows[key].push(value)` when a local `IndexMut<Key>` supplies the position.
- **Shared references to numbers normally cross by value.** For example,
  `Option<&u32>` becomes `Option[u32]`, just as Rust's `.copied()` copies the number.
  A free Rust function can borrow one or more numbers or booleans from native
  vectors. In `same(row, &row[i])`, Rust receives the actual element. A function
  using `std::ptr::eq` can tell this apart from `same(row, row[i])`, which
  passes a copy. In `pair(&row[i], &row[j])`, two equal elements have the
  same address only when the indices are equal. Supply an indexed borrow for
  each shared scalar parameter to use this form.
  Jac evaluates each owner and index once in written order and checks the
  index before any later argument runs. Rust borrows each element for
  the call, checking its index again if later arguments changed the vector.
  This works for safe, non-generic free functions that return a number or
  `bool`, whose other inputs are numbers, `bool`s or shared references to
  vectors of those values, and whose signature allows a temporary borrow.
  Functions called through a waiting adapter use the ordinary value conversion.
  For an immutable Rust binding such as `let item = &row[next()];`, `neojac port`
  saves the vector and calls `next()` once at the binding. A later `let alias = item;`
  refers to the same element. A call through either name lends that element to Rust.
- **A Rust function or method that takes a shared reference to a tuple of
  numbers or booleans can borrow a temporary for the call.** Pass a tuple
  value, as in `rows.contains((1, 2))` for a `Vec[tuple[int, int]]`. Nested
  tuples work too. Rust compares the elements on the vector's own slice,
  so `NaN` compares unequal to itself. An explicit borrow such as
  `&rows[0]` would require the address of the original tuple. Jac rejects
  it where only a temporary is available. The import also rejects a
  signature that could keep the temporary beyond the call.
- **A range of a slice or a `str`** is a function of `rust`: `slice_bytes(b, start, end)` and
  `slice_bytes_from(b, start)` for `&b[start..end]` and `&b[start..]`, `slice_str` and
  `slice_str_from` for a `&str`, whose bounds are UTF-8 byte offsets. Each panics where Rust
  panics (a bound past the end, reversed bounds, a bound inside a character), where Jac's slicing
  would clamp: `neojac port` writes them for Rust's ranges.

```jac
import from rust { RustPanic, slice_bytes, slice_str_from }
import from std.collections { HashMap }
import from std.string { String }
import from std.vec { Vec }

with entry {
    ranks: own HashMap[Vec[u8], u32] = HashMap[Vec[u8], u32].new();
    key: own Vec[u8] = Vec[u8].new();
    key.push(u8(97));
    key.push(u8(98));
    ranks.insert(key, u32(7));
    print(
        ranks.get(b"ab").unwrap(),
        ranks.get(b"zz").is_none(),
        ranks.contains_key(b"ab"),
        ranks[b"ab"],
    );
    names: own HashMap[String, u32] = HashMap[String, u32].new();
    ann: own String = String.new();
    ann.push_str("ann");
    names.insert(ann, u32(3));
    print(names.get("ann").unwrap(), names["ann"]);
    decoder: own HashMap[u32, Vec[u8]] = HashMap[u32, Vec[u8]].new();
    word: own Vec[u8] = Vec[u8].new();
    word.push(u8(122));
    decoder.insert(u32(1), word);
    print(decoder[u32(1)].len(), decoder.contains_key(u32(1)));
    print(slice_bytes(b"hello", usize(1), usize(3)), slice_str_from("héllo", usize(3)));
    try {
        slice_str_from("héllo", usize(2));
    } except RustPanic as e {
        print("panic:", e);
    }
}
```

```output
7 True True 7
3 3
1 True
b'el' llo
panic: byte index 2 is not a char boundary; it is inside 'é' (bytes 1..3) of `héllo`
```

### Slices, iterators and generic methods

- **An unsized slice in a native Rust type argument** uses the Rust spelling `[T]`.
  For example, write `NonNull[[u8]]` for Rust's `NonNull<[u8]>`. The enclosing value
  stays in Rust and carries the slice length. The element can be a numeric type, a
  `bool` or a sized type imported from Rust. The byte slice `[u8]` also accepts
  the spelling `bytes` in a type argument. For example, `RangeBounds[bytes]`
  lends a `Bound[&bytes]`, Rust's `Bound<&[u8]>`. A parameter that requires
  `Sized`, such as the element of `Vec`, rejects `[T]` under either spelling.

- **A tuple can carry a native slice.** For a type `Item` imported from Rust,
  `items.split_first()` on a `Slice[Item]` returns `Option[tuple[&Item, Slice[Item]]]`.
  The first item and the remaining slice refer to the original elements. Either
  keeps the original owner borrowed through its last use.

- **A slice, `&[T]`, is `rust`'s `Slice[T]`**, a borrowed run of the items of what it is a
  slice of, from a start to an end. What it is depends on `T`:
  - **of a number** (`Slice[u32]`), it is Rust's own `&[u32]`, the import's class of it;
  - **of another crate's type** (`Slice[Ipv4Addr]`), it is Rust's own `&[Ipv4Addr]` too, and
    `s[i]` lends the item, as a `Vec`'s does;
  - **of a type Jac holds** (a `str`, a `bool`, a class or an enum of the program's, a tuple
    of them and of numbers: `Slice[str]`, `Slice[Opt]`, `Slice[tuple[str, u32]]`), it is
    `rust.jac`'s own class, which holds the Jac `list` and the start and the end, and copies
    nothing: `Slice[str].of(names)` is the slice of the whole list, and every item it reads is
    the list's own. Another crate's call whose result is a slice of tuples of numbers, `bool`s
    and the `Copy` values the import gives (`&[(Id, Span)]`) gives this class too,
    `Slice[tuple[Id, Span]]`, of the items' copies, made as the call returns: it holds
    nothing of the receiver.

  The methods are the same for all three: `s[i]` reads an item by a `usize` index, and
  `s.len()`, `is_empty()`, `first()`, `last()`, `get(i)`, `contains(x)` and `to_vec()` are
  `[T]`'s own; `s.sub(a, b)` and `s.sub_from(a)` are `&s[a..b]` and `&s[a..]`. Each panics
  where Rust's panics, with Rust's message. `def total(s: Slice[u32])` takes one, and
  `v.as_slice()` gives a `Vec`'s. A slice of what Jac holds is written through where Rust's
  `&mut [T]` is: `s[i] = x` writes the list's item, and `s[i].x += 1` the item's field. A
  slice of a number or of another crate's type borrows what it is a slice of, so it is a
  value that borrows (below): a parameter or a local, and its `Vec` is not changed while it
  is used (E1302). A slice of what Jac holds shares its list as any Jac object does, and
  sees a change made to the list while it lives. You can call `sub`, `sub_from` and `to_vec`
  through a shared borrow of that slice. A subview of an `imm` slice stays read-only.
  `Slice[u8]` names `&[u8]` as a type
  argument; a parameter of type `&[u8]` takes a Jac `bytes`, and `bytes(s)` of a `Slice[u8]`
  copies its bytes out into a Jac `bytes`.

  For a record whose fields let it cross into Rust, a program can hold both
  a Jac list and a native vector of that record. Use `ListSlice[T]` from `rust`
  for the list. For example, `view = ListSlice[Point].of(points)` and
  `view.sub_from(usize(1))[usize(0)] = p` update `points[1]` in place.
  `ListSlice` has the same list operations and bounds checks as `Slice[str]`.
  To borrow an item through a shared view, use `view.item_ref(usize(0))`.
  The index is relative to the start of the view. The result is a shared
  `&T`. To check for absence, use `get_ref(i)`, `first_ref()` or `last_ref()`.
  Each returns a `Shared[T]` with the borrowed item in its `value` field,
  or `None` for an index outside the view or an empty view. If a second
  handle shortens the list past the view's end, all four borrow operations,
  `len()` and `is_empty()` raise `RustPanic`.
  For a native `Vec[Point]`, `v.as_slice()` returns a `Slice[Point]` that keeps
  the vector borrowed. The two types have separate storage and cannot be
  passed in place of each other.

  For a list of optional `Copy` records, a Rust slice can borrow the
  original storage. `ListView[Point | None].of(&points)` reads the
  list. `ListViewMut[Point | None].of(&mut points)` permits indexed
  replacement. Both types come from `rust` and have `len()`, `is_empty()`,
  `sub(start, end)` and `sub_from(start)`. Their indices and range
  endpoints are `usize`. A subrange shares its owner's storage and
  uses indices relative to its start. A method can return a view of
  its own list field. The owner stays borrowed through the last use
  of that view or a subrange, and the view cannot outlive the owner.

  `port` selects these views for a list whose optional payload is a
  local `Copy` record with no borrowed fields or destruction. Rust's
  `xs.get(i).copied()` returns `rust.Option[Point | None]` in Jac. An
  invalid index gives `None()`, and a slot containing no point gives
  `Some(None)`. Returning a reference to the optional slot itself is
  unsupported.

  To store an iterator over a range of plain records in a Jac list, use
  `ListIter[Point].of(&points, start, end)` from `rust`. The bounds are
  `usize` values. Omit `end` to use the rest of the list, or both bounds
  for the whole list. The constructor checks the range immediately.
  `next()` returns a `Shared[Point]` holding a reference to the next element,
  or `None` at the end. The list stays borrowed through the last use of
  the iterator or an element it returned. For example, `it.next().copied()`
  in Rust translates to `shared_value(it.next())` for a `Copy` record.
  Debug output shows the remaining items without advancing the iterator.

  A local mutable range into a numeric vector such as `Vec[i32]` uses
  `s = vec_range_mut(&mut v, a, b)` from `rust`. The helper checks the bounds when it
  borrows the vector. Omit `b` for the rest of the vector. A write such as
  `s.data[s.index(i)] += 1;` checks `i` within the range and updates the original element.
  A closure can capture this view while the loan is live. For a shared read, use
  `s.data.as_slice().sub(s.start, s.end)`. To keep an independent copy after changing
  `v`, call `to_vec()` on the shared slice first.
- **A slice's methods are a `Vec`'s**, as Rust reaches them through `Deref`: `v.sort()`,
  `v.contains(&x)`, `v.starts_with(b)`, `v.to_vec()` of a `Vec[u8]`.
- **Every class has the methods Rust's lookup reaches through `Deref`**, those that take `self`
  by reference (by `&mut` only where `DerefMut` holds too): `PathBuf`'s `has_root` and
  `is_absolute` are `Path`'s, and `OsString`'s `len` is `OsStr`'s. One generic over an
  argument's type is bound when the program calls it, as the class's own are: `p.join("x")`,
  `p.starts_with[&str]("/")`.
- **An iterator of a Rust type has `next()`**, which gives an `Option` of its item: a loop steps
  it as Rust's `for` does, `while True { got = it.next(); if got.is_none() { break; } ... }`.
  An item borrows what the iterator borrows (a `HashMap`'s `iter()`, `keys()` and `values()`,
  a `Vec`'s `iter()`), not the iterator: `next` lends the iterator for its call alone, so the
  loop steps it again while an item lives, and the collection is not changed while either is
  used (E1302). An item that is a reference to a number, or a tuple of them (a `HashMap[u32,
  u32]`'s `(&u32, &u32)`), is copied to the numbers. A tuple holding a reference to another
  crate's value among them (a `HashMap[Vec[u8], u32]`'s item) is `tuple[&Vec[u8], u32]`: the
  `Vec` lent, the number copied, and each item unpacked from it borrows as the tuple does.
  A Rust type that makes an iterator and is none (an `IntoIterator` that is no `Iterator`, as
  rustc's `InstantiatedPredicates` is) has `into_iter()`, which gives the iterator it makes:
  `steps = preds.into_iter();`, stepped by `next()`. An item that is a tuple of numbers and
  another crate's values by value (`(Clause, u32)`) is `tuple[Clause, u32]`, each value an
  owned object. A collection has `extend[I](items)` when `I` implements `IntoIterator` and
  the collection implements `Extend` for its item type. This applies to collections in
  dependencies as well as the standard library. In `out.extend[Vec[Region]](held(k))`,
  Rust's `Extend::extend` takes ownership of the vector returned by `held(k)`.
  For an iterator of shared references, `cloned()` and `copied()` give a Rust iterator
  when the item implements the corresponding trait. Each call consumes the original
  iterator. Cloning or copying happens only when the new iterator is stepped.
- **A Rust function can pull items from a vector or a copied slice iterator through Jac callbacks.**
  Import `Mapped` and `Filtered` from `rust`. For a `Vec[u32]` named `items` and a Rust
  function `fn first(mut it: impl Iterator<Item = u32>) -> u32` that calls
  `it.next().unwrap()`, write

  <!-- example: not checked: needs a Rust crate named pull that exports first -->
  ```jac
  import from pull { first }
  import from rust { Filtered, Mapped }
  import from std.vec { Vec }

  def first_incremented(items: Vec[u32]) -> u32 {
      f = Filtered[Vec[u32], u32](items, lambda (n: u32) -> bool { return n > 0; });
      m = Mapped[Filtered[Vec[u32], u32], u32, u32](f, lambda (n: u32) -> u32 { return n + 1; });
      return first[Mapped[Filtered[Vec[u32], u32], u32, u32]](m);
  }
  ```

  The type argument selects the adapter in Jac, including for an `impl Iterator` parameter.
  Rust runs `items.iter().filter(...).map(...)` for the call, preserving the iterator's
  size bounds and invoking Jac only as it requests items. Here `first` maps just the
  first positive item. Each call starts again from the vector. To give a callback
  the index as well, import `Enumerated` from `rust` and wrap the source in
  `Enumerated[Vec[u32]](items)`. The next callback takes a `tuple[usize, u32]`.
  Enumerating a filtered sequence numbers the retained items consecutively from zero.
  Filtering an enumerated sequence preserves the original indices.
  An alias that tries to change the vector during the call raises `RustPanic`.
  The borrow ends on return or on an error.

  A Rust method can also give you a `Copied[Iter[Id]]` over a borrowed slice.
  Import `Copied` from `std.iter` and `Iter` from `std.slice`. Pass that iterator
  to `Mapped` directly, or wrap it in `Enumerated` first. Each call takes a clone
  of the cursor at its current position. If you already pulled one item with
  `next()`, Rust sees only the remaining items, and the original cursor stays
  at the same position. The slice stays borrowed throughout the call, including
  while a callback runs. A map may take a scalar or a `Copy` handle whose invariant
  lifetime is known from the cursor. For a handle, the callback receives the
  element's lifetime origin even if the consuming method expects a different one.
  The callback cannot keep a borrowed item after returning.

  You can also call an inherent method on a non-generic Rust type,
  such as `s.pick[Mapped[Vec[u32], u32, u32]](m)` for a map directly over the vector.
  The receiver can be `&self` or a `Copy` value. An alias cannot change a shared
  receiver during a callback.
  Apart from the receiver, the call takes only the iterator, with a single type parameter bounded by
  `Iterator` or `IntoIterator` and no further requirements such as `Send` or `'static`.
  If the function declares the item separately, as in `fn head<I, T>(it: I) -> T::Output`
  with `I: Iterator<Item = T>` and `T: Apply`, give the item type after the adapter.
  For instance, `head[Mapped[Vec[u32], u32, u32], u32](m)` takes a map over a vector.
  Rust checks the bounds on `u32` and selects its implementation of `Apply`. The
  associated result can be a different scalar, such as `u64`.
  On a method, a blanket implementation can also link the item and result to the
  receiver's lifetime. For example, suppose `impl<X, R> Apply<X, R> for X` sets
  `type Output = R`. With the bound `T: Apply<Id<'a>, &'a Row>`, the item is the
  invariant `Copy` handle `Id<'a>` and the result is a shared reference to a row.
  Call `x.first[Mapped[Vec[u32], u32, Id], Id](m)` on an `Id<'a>` receiver. Its
  owner stays borrowed through the last use of the result. A bound that requires
  `Id<'static>` in place of `Id<'a>` does not give this proof.
  The final step is a map. Vector elements and intermediate mapped values are numbers
  or booleans passed by value. The final map and the call can return these too.
  An inherent method on a type with one invariant lifetime can also take or return
  a `Copy` handle tied to that lifetime. For example, in
  `fn head<I: Iterator<Item = Id<'a>>>(self, it: I) -> Self` on `Id<'a>`,
  the last map may return an `Id`. The bridge checks each item's lifetime origin
  against the receiver before giving it to Rust. A mismatch raises `RustPanic`.
  The returned handle keeps the receiver's owner borrowed until its last use.
  Returning the iterator, including through an opaque result, is refused.
- **A concrete native iterator supports `skip(n)`.** The returned `Skip` takes
  ownership of the cursor at its current position. Rust advances the cursor on demand.
  The adapter and its clones keep the original owner's loans.
- **`it.size_hint()` calls Rust at the current cursor.** A concrete iterator or
  an `impl Iterator` gives `tuple[usize, usize | None]`, the lower bound and an
  optional upper bound. If the type already has a member called `size_hint`,
  the trait method is `iterator_size_hint`, with a suffix such as `_2` if
  needed. The same rule applies to `next`, `nth`, `skip`, `take`, `copied` and
  `cloned`. A ported loop calls the trait's step even when the type has its
  own `next` method.
- **A method or a function that returns `impl Iterator<Item = T>` gives Rust's boxed
  `Box<dyn Iterator<Item = T>>`.** For example, `steps = t.ids();` calls a method
  declared as `pub fn ids(&self) -> impl Iterator<Item = u32> + '_`. To step a
  returned iterator, use `it = walk(n); first = it.next(); third = it.nth(1);`.
  What the result borrows is what its opaque type
  captures: one that captures no lifetime (`fn evens(n: u32) -> impl Iterator<Item = u32>`, a
  method's `-> impl Iterator<Item = u32> + use<>`) borrows nothing of the call, and one that
  captures `&self`'s (`+ '_`) borrows the receiver, as a method's `&` result does. The class
  is one that borrows either way (a local-only value): the trait object's own lifetime is
  erased with the rest of the signature's.
- **A `Vec` of another crate's values lends its item by index.** In Jac, `v[i]` is Rust's
  `&v[i]` for an item represented by a native class. Rust checks the index and panics past
  the end. To save an independent `Copy` value before replacing the item, import `identity`
  from `std.convert` and write `saved = identity(v[i]);`. Rust takes the item by value.
  Name a type that carries a borrow at the call, as in `identity[Ty](v[i])`. The copy
  still carries the loan. A `Vec` of numbers gives the number directly.
- **A type parameter that is the type of an argument is taken from the argument**, of a method
  and of a function alike: `e.label("title")` calls `pub fn label(self, s: impl Into<String>)`,
  or `label<S: Into<String>>(self, s: S)`, with `&str`, and `e.label(owned)` with a `String`,
  moved. The argument's Jac type says which Rust type: a `str` is `&str` and `bytes` is `&[u8]`,
  lent for the call; `int` is `i64`, `float` is `f64`, a `bool` is `bool`, and a sized number is
  its own type (`u8(2)` is `u8`); a value of a Rust type is that type. An argument of a type the
  parameter's bounds do not hold for (`counter.add_any("three")` of an `N: Into<u32>`) is E1625.
- **A type parameter no argument is the type of is named at the call**:
  `o.zip[u32](p)`, `re.find_iter[str](text)`. A type argument is a number type or `str`, which
  names Rust's `str` (`Matches[str]`). Each instance a program names is made for it, as a C++
  member template's is. Called with no type named, such a method is E5138, which says that the
  call names it.
- **A trait function without a receiver can be imported directly.** For a
  Cargo dependency `peer`, `import from "cargo:peer.Build" { build as make }`
  and `import from "cargo:peer" { Token }` let you call `make[Token](40)`.
  This calls `<Token as peer::Build>::build(40)`, even when `Token` has an
  inherent `build` too. Rust checks that `Token` implements `Build` and selects
  its implementation or the trait's default. A missing implementation is
  E1625. This also works when the trait has associated type bounds that
  Jac cannot express. The trait must have no parameters besides `Self`.
  Name the function's own type arguments after `Self`. This form requires
  concrete types without lifetimes and excludes const, closure and
  `impl Trait` parameters.
- **A trait method taking `self` can take a borrowed receiver.** If
  `peer` implements `Make` for `&mut Counter` and declares
  `fn using<D>(self, delta: D) -> Growing<D, Self>`, import
  `import from "cargo:peer.Make" { using as make }`. A call to
  `make[&mut Counter, &Counter](&mut counter, &delta)` lends both
  arguments to the result. While the result is in use, only it can
  access `counter`. Other readers may use `delta`, but a write to it
  conflicts with the loan, even through an alias. The same rules apply
  when an ordinary Rust function returns a handle borrowing its arguments.

  Each borrowed type argument must name a reference to a concrete Rust
  record or enum without lifetime parameters. It must appear once as a
  whole input and once as a direct type argument of the result. Rust
  checks the method with a separate lifetime for each input.
- **A function of another crate generic over its input is called both ways too**:
  `loudly("quiet")` gives a `pub fn loudly(s: impl AsRef<str>)` its `&str`, and
  `decode_last_utf8[Slice[u8]](b)` calls `bstr`'s
  `decode_last_utf8::<&[u8]>`, and `size_of[u32]()` std's `size_of::<u32>`. A parameter Rust
  writes as `impl Trait` has no type argument in Jac, as it has none in Rust: its instance is
  the argument's type, except when the Jac call selects an iterator adapter as above.
  Calling `loudly[str]("quiet")` is E1040, as a type argument given to any
  function that takes none is. A function with written type parameters and an `impl Trait` one
  takes its written ones alone: `mixed[u32, u32](..)` of
  `fn mixed<T: Copy + Into<u32>>(a: T, b: impl Into<u32>)` is E1164. A function's
  instance names Rust's types as they are written, as a method's does: `str` is Rust's `str` and
  `&str` its borrow, so `var[&str](key)` is std's `env::var::<&str>`, and `size_of[&str]()` is 16
  on a 64-bit target; Rust's owned `String` is the import's class of that name (`import from
  std.string { String }`). A function imported
  under another name is named so (`import from std.cmp { max as larger }`, `larger[u32](u32(3),
  u32(7))` is 7). The instance is asked of rustc as the module is read, and what it lends and
  keeps is judged on the instance: only an input whose type there holds a borrow is lent, and
  only where the result holds one is it kept, so `max[u32]` of two numbers borrows nothing. One
  whose bounds do not hold for its type arguments (`max[float]`: Rust's `f64` is not `Ord`) is
  E1625. A generic function imported or included where no instance is named is no error:
  there is nothing to bind until one is named, in that module or in one that takes the name
  from it. A Rust function is named only through an import of it: a module's dotted path
  (`std.cmp.max`) is not a form for a Rust module (W1100).
- **`rust.Char` preserves character formatting in ported generic code.** Port writes
  `Wrapper<char>` as `Wrapper[Char]` when the crate defines `Wrapper`. Its character
  value is a `Char` containing one Unicode scalar in `text`. The generic formatter can
  then print `'λ'` for a character and `"λ"` for a string, even though both have length one.
  Use `std.primitive.char` for a type argument to a native Rust import.
- **A trait function without a receiver** names its implementor first. For example,
  `import from "cargo:bstr.ByteVec" { unescape_bytes }` makes
  `unescape_bytes[Vec[u8], &str](text)` call the implementation for `Vec<u8>`.
  The text is lent for the duration of the call. Rust can take a shared `&str` or
  `&[u8]` this way when the generic parameter occurs only as one whole argument,
  its bounds need only sizing or `AsRef<str>` or `AsRef<[u8]>`, and the result
  carries no borrow. A temporary cannot meet a `'static` bound.
- **`rust.char_is_whitespace(c)`** is Rust's `char::is_whitespace`: whether `c` has Unicode's
  White_Space property, as Rust's table gives it. Python's `isspace` also counts U+001C to U+001F,
  which are not White_Space: `char_is_whitespace("\x1c")` is `False` where `"\x1c".isspace()` is
  `True`. `neojac port` writes it for a `char`'s `is_whitespace()`.
- **`rust.char_escape_default(c)` and `rust.str_escape_default(s)`** are the text Rust's
  `char::escape_default` and `str::escape_default` make: a tab, a return and a new line as `\t`,
  `\r` and `\n`, a backslash and both quotes behind a backslash, printable ASCII (U+0020 to
  U+007E) as it is, and every other char as `\u{..}`, its code point in lowercase hex
  (`char_escape_default("é")` is `\u{e9}`). `neojac port` writes them for the two calls.

```jac
import from rust { RustPanic, Slice }
import from std.option { Option }
import from std.vec { Vec }

def total(s: Slice[u32]) -> int {
    t = 0;
    for k in range(int(s.len())) {
        t += int(s[usize(k)]);
    }
    return t;
}

def main {
    v: own Vec[u32] = Vec[u32].new();
    for n in [4, 5, 6, 7] {
        v.push(u32(n));
    }
    print(
        total(v.as_slice()),
        total(v.as_slice().sub_from(usize(1))),
        total(v.as_slice().sub(usize(1), usize(3))),
    );
    steps = v.iter();
    seen: list[int] = [];
    while True {
        got = steps.next();
        if got.is_none() {
            break;
        }
        seen.append(int(got.unwrap()));
    }
    print(seen, Option[u32].Some(u32(2)).zip[u32](Option[u32].Some(u32(3))));
    try {
        v.as_slice().sub(usize(3), usize(9));
    } except RustPanic as e {
        print("panic:", e);
    }
}

with entry {
    main();
}
```

```output
22 18 11
[4, 5, 6, 7] Some((2, 3))
panic: range end index 9 out of range for slice of length 4
```

```jac
import from std.collections { HashMap }
import from std.vec { Vec }

def main {
    m: own HashMap[u32, u32] = HashMap[u32, u32].new();
    m.insert(u32(1), u32(10));
    m.insert(u32(2), u32(20));
    total = 0;
    it = m.iter();
    while True {
        got = it.next();
        if got.is_none() {
            break;
        }
        (k, v) = got.unwrap();
        total += int(k) * int(v);
    }
    rows: own Vec[Vec[u8]] = Vec[Vec[u8]].new();
    first: own Vec[u8] = Vec[u8].new();
    first.push(u8(26));
    rows.push(first);
    row = rows[usize(0)];
    print(total, row.len(), row[usize(0)]);
}

with entry {
    main();
}
```

```output
50 1 26
```

```jac
import from std.collections { HashMap }
import from std.vec { Vec }

def main {
    v: own Vec[u8] = Vec[u8].new();
    for n in [9, 3, 7] {
        v.push(u8(n));
    }
    v.sort();
    print(bytes(v.as_slice()), v.contains(&u8(7)), v.starts_with(b"\x03"));
    copied: own Vec[u8] = v.to_vec();
    m: own HashMap[Vec[u8], u32] = HashMap[Vec[u8], u32].new();
    m.insert(copied, u32(17));
    it = m.iter();
    (key, n) = it.next().unwrap();
    print(bytes(key.as_slice()), n);
}

with entry {
    main();
}
```

```output
b'\x03\x07\t' True True
b'\x03\x07\t' 17
```

`m.clear()` before the last `print` would be E1302: `key` borrows `m`.

### Borrowing a reference binding

For a sized Rust handle `Token`, passing `&&Token` lends the address of the
reference itself. Import `Box` from `std.boxed` and make one
`slot = Box[&Token].new(token)` per binding. Pass `slot` to every call
that borrows that binding. Two such boxes have different addresses even
when they refer to the same token. If Rust saves a borrow in another handle,
changing the token before the last use of that handle gives E1302.

For `&&str`, use `slot = Box[&str].new(text)`. The box holds the reference
to the UTF-8 bytes and their length. Two reads of the same binding use the
same box. The Rust function must accept both loans for the duration of
the call. An implementation limited to static text cannot accept this
scoped binding.

For `&mut &mut Token`, use `Box[&mut Token].new(token)`. Both loans must
be scoped to the call. A native function can replace the reference in
this box and a later call on the same box sees that replacement.

`neojac port` creates a box when a call needs the address of an immutable
reference binding or when a mutable reference binding is used only in
scoped calls and shared reads. A shared read borrows the current referent.
Moving the mutable reference into a second local requires a separate proof
and is refused.

A private generic helper can take both `&mut Out` and `&mut &mut Out` when
all calls are known. The second specialization borrows the caller's box.
If the helper borrows its own parameter again, it uses a separate
`Box[&mut (&mut Out)]`. Mutating the first box while that borrow is live
gives E1302. A native trait method such as `write_fmt` uses the exact
receiver type Rust selected. An implementation restricted to `'static`
cannot take this loan.

### Types that are not `Sized`, and enums with unstable variants

- **A shared reference to an unsized struct** keeps the original address and any
  pointer metadata. In Jac, `import from std.path { Path }` names Rust's `&Path`.
  Pass the result of `p.as_path()` to a function that expects a `&Path`. Its
  `as_os_str()` in turn gives an `&OsStr`. Both borrow the original `PathBuf`, so
  changing it while either reference is still in use gives E1302. Jac cannot
  pass the unsized struct by value or bind a parameter of type `&mut Path`
  (E5138). Explicit generic method arguments retain each Rust reference.
  For an unsized `Chunk<T>`, `pick.through[&Chunk[u8]](value)` selects
  `&Chunk<u8>` and `pick.through[&(&Chunk[u8])](value)` selects `&&Chunk<u8>`.
  In both calls `value` has Jac type `Chunk[u8]`. Match an enum variant that
  stores `&Chunk<u8>` with `case Packet.Item(item):`. Passing `item` as
  `&&Chunk<u8>` lends the address of the reference inside the enum. Mutating
  the enum before the last use of `item` gives E1302, even through an alias.
- **Unsized trait arguments** name the target itself. For example,
  `P: AsRef[Path]` requires Rust's `AsRef<Path>`. A call to `p.as_ref()`
  returns a shared reference to that path. Two bindings made by separate
  calls have different addresses when passed as `&&Path`, even if both
  point to the same path. Returning a shared path field copies the
  reference and preserves the borrow of its owner.
- **Trait implementations on shared references** belong to the same class.
  For an unsized `Chunk<T>`, Jac's `Chunk[u8]` holds Rust's `&Chunk<u8>`.
  A call to `Score[u32].score(value, k)` selects the implementation of
  `Score<u32>` for `&Chunk<u8>`, even when `Chunk<u8>` has an inherent `score`
  method. A trait implemented on `Chunk<u8>` alone supplies no such method.
  A trait whose mutable receiver could replace the stored reference is unavailable.
- **An enum with a variant that is not stable** (`std::io::ErrorKind`) is not a Jac enum: Rust
  gives values of it that no variant a program can name is. It is an object Rust holds, as a
  struct's is. Each variant that is public and stable is made by calling it
  (`ErrorKind.NotFound()`), and a value prints as Rust prints it: `str` is its `Display` and
  `repr` its `Debug`.

```jac
import from std.fs { read_to_string }
import from std.io { ErrorKind }
import from std.path { PathBuf }

with entry {
    p = PathBuf.new();
    p.push("usr");
    p.push("lib");
    print(p.as_path().as_os_str().len());
    print(p.to_str().unwrap(), p.is_absolute(), p.pop(), p.to_str().unwrap());
    kind = read_to_string("/no/such/file").unwrap_err().kind();
    print(kind, repr(kind), repr(ErrorKind.PermissionDenied()));
}
```

```output
7
usr/lib False True usr
entity not found NotFound PermissionDenied
```

### A `Vec` of numbers as a buffer

A `Vec` of numbers (an integer of up to 64 bits, `f32` or `f64`) has Python's buffer protocol:
`memoryview(v)` views its items in place, with no copy, one dimension, read-only, its format the
item's (`u32` is `I`, `f64` is `d`, `usize` the target's word), and `bytes(m)` and `m.tolist()`
read the `Vec`'s own memory. A view holds the `Vec` it views, which lives as long as the view does; a view of an
`own` `Vec` borrows it instead, as a view of any owner does, and is refused where it would outlive
the owner (E1306).

- **A call that may resize a managed `Vec` while a view is out raises `BufferError`**, as a
  `bytearray`'s does: each method that takes it `&mut` (`push`, `clear`, `reserve`) or by value,
  and the `Vec` given to Rust by `&mut` or moved. A change in place (`v[i] = x`, `sort`, `fill`,
  the slice's methods) is not one, and the view shows it. `m.release()` ends the view.
- **A `Vec` Rust lends** (`&Vec`, a `Vec[Vec[u8]]`'s item by index) has no view (`BufferError`):
  what lends it may change it through calls Jac does not see.
- An extension module's class whose `__buffer__` gives such a view gives Python the same buffer
  ([Packages](../toolchain/packages.md)); `neojac port` writes PyO3's `__getbuffer__` that fills a
  view of a field's `Vec` so ([Porting Rust](port-rust.md)).

```jac
import from std.string { String }
import from std.vec { Vec }

def main {
    v = Vec[u32].new();
    for n in [4, 5, 6] {
        v.push(u32(n));
    }
    m = memoryview(v);
    print(m.format, m.itemsize, m.readonly, len(m), m.tolist());
    v[1] = u32(50);
    print(m[1], bytes(m)[4]);
    try {
        v.push(u32(7));
    } except BufferError as e {
        print("BufferError:", e);
    }
    m.release();
    v.push(u32(7));
    s: own String = String.default();
    print(v.len(), s.len());
}

with entry {
    main();
}
```

```output
I 4 True 3 [4, 5, 6]
50 50
BufferError: Existing exports of data: object cannot be re-sized
4 0
```

For an `own Vec`, the shared borrow prevents even an in-place write while the
view is still in use. Move the write after the last use of the view.

```jac
# expect: E1302
import from std.vec { Vec }

def change {
    v: own Vec[u32] = Vec[u32].new();
    v.push(u32(4));
    m = memoryview(v);
    v[0] = u32(5);
    print(m[0]);
}
```

### A Result of Jac's types

Std's `Result` and `Option` are Rust's own where they hold Rust's types. Where what they hold is
Jac's (a crate's own type once it is ported, a tuple), a `Result` is `rust`'s `Result[T, E]`, a Jac
class with std's meaning: `Ok` and `Err` to make one, and `is_ok`, `is_err`, `ok`, `err`, `unwrap`,
`unwrap_err`, `expect` and `unwrap_or`, which panic (`RustPanic`) with Rust's messages, the value
printed by its `repr`, as Rust prints it by `Debug`; `ok()` and `err()` give `rust`'s `Option`, as
Rust's give an `Option`. An `Option` of a Jac type is `T | None`, but where its `T` can itself be
`None` (Rust's `()`, an `Option`, a type parameter), which `T | None` cannot tell from no value:
there it is `rust`'s `Option[T]`, whose `Some` and `None` stay apart whatever `T` is
(`Option<()>` is `Option[None]`, `Option<Option<u32>>` is `Option[u32 | None]`), with `Some`,
`None`, `is_some`, `is_none`, `unwrap`, `expect`, `unwrap_or`, and `held()`, its `T | None`.
Rust's unit as a type argument of a Rust type is `None`: `Result<(), Error>` is `Result[None, Error]`.
`neojac port` writes these for a crate's `Result`s
([Porting Rust](port-rust.md)), with a `Display` impl as `__str__` and a derived `Debug` as
`__repr__`.

When a Jac result holds a payload with an observable destructor, `neojac port` uses
`rust.OwnedResult[T, E]`. The result owns the active payload. For example, an `Ok` arm can
hold an inline struct while the `Err` arm owns a file. Extracting the struct gives a copy.
Extracting the file transfers responsibility for closing it to the new owner. Port
refuses a match guard that would take the payload before the match chooses an arm.

```jac
import from rust { Result, RustPanic }

obj Fault {
    has code: int;

    def __repr__ -> str {
        return f"Fault {{ code: {self.code} }}";
    }
}

def halves(n: int) -> Result[tuple[int, int], Fault] {
    if n % 2 == 1 {
        return Result[tuple[int, int], Fault].Err(Fault(code=n));
    }
    return Result[tuple[int, int], Fault].Ok((n // 2, n // 2));
}

with entry {
    r = halves(8);
    print(r.is_ok(), r.unwrap(), halves(3).err().unwrap().code, halves(3).unwrap_or((0, 0)));
    try {
        halves(5).unwrap();
    } except RustPanic as e {
        print(e);
    }
}
```

```output
True (4, 4) 3 (0, 0)
called `Result::unwrap()` on an `Err` value: Fault { code: 5 }
```

Rust's `Box<dyn Error>`, with any of `Send` and `Sync` after it, is `rust`'s `DynError`
wherever a Rust item names it: a function's result, a method's (`unwrap_err` of the `Result` it
is in, and `map` of it, whose result holds no borrow of it), and a `&dyn Error` or `&(dyn Error
+ 'static)` parameter, which a `DynError` is lent to for the call. A `DynError` can carry a concrete error in `held`, which conforms to
`rust`'s interface `RustError`. Calling `str(e)` or `repr(e)` formats that error at the time of
the call, as Rust's `{}` and `{:?}` do. For a text-only error, supply `shown` and `debug`
directly. The call `e.source()` returns the error's cause as a lent `DynError` or `None`
when the error has no cause. The default implementation returns `None`, and `e.downcast_ref[T]()` is
`downcast_ref::<T>()`: a `&T` for a class of the import (every class the import gives lists
`rust`'s `RustType`, whose static `rust_type()` names the Rust type it is), and, for a class
the program made that conforms to `RustError` and is held, that object. Other types give
`None`. The shared borrow is tied to the `DynError`, so returning a reference obtained
from a local error is rejected. The `RustError` implementation lends the result of
`downcast(self: &RustError, key: str) -> &any` through the same shared receiver. A
`DynError` the program made is given to Rust as an error whose `{}` and `{:?}` print the
text returned by `str(e)` and `repr(e)` when it crosses into Rust.
A native iterator can lend `&'a (dyn Error + 'static)` when rustc confirms the object bound
in the selected `Iterator` implementation. The bound lets Rust check the concrete type in
`downcast_ref`. The borrow still lasts only as long as its owner allows. For example,
`steps = err.chain(); item = steps.next();` gives an option. When `item.is_some()`,
`cause = item.unwrap(); got = cause.downcast_ref[Failure]();` lends a matching `Failure`
or gives `None`. Jac rejects mutating `err` while the loan is live or returning that loan
from a function where `err` is local. The option also supports `is_none()`.
An iterator that declares its object bound as `'a` lacks this proof.

`neojac port` writes a `Result<T, Box<dyn Error>>` as
`Result[T, DynError]`, and `?` of an error moves it into the `DynError`, as Rust moves it into
the box (`boxed: DynError = fault.into();`): another crate's error by the `Into` the import
gives it (with `import from std.convert { Into }`), and `rust`'s own `TryFromIntError` or
`NulError` (`i32::try_from(n)?`, `CString::new(b)?`) by its own `into`, a `DynError` that holds
it, whose `source()` is `None`. A `&Box<dyn Error>` parameter of the crate's own function is a
`&DynError` (`def told(e: &DynError)`), another crate's function's `Box<dyn Error>` is held as
the `DynError` the import gives (`e: own DynError = failure(n);`), `e.source()` is the
`DynError`'s own (a `DynError | None`, a `&dyn Error` being a `DynError` too), a
`while let Some(cause) = under` over it a loop while it is not `None`, `cause.to_string()` the
`String` of `str(cause)`, and `e.downcast_ref::<Failure>()` the `DynError`'s
`downcast_ref[Failure]()`, a `&Failure | None`, whose `match` is a test that it is not `None`.

```jac
import from rust { DynError, Result, RustPanic }

def parsed(text: str) -> Result[int, DynError] {
    if not text.isdigit() {
        why = DynError(shown="invalid digit", debug="ParseIntError { kind: InvalidDigit }");
        return Result[int, DynError].Err(why);
    }
    return Result[int, DynError].Ok(int(text));
}

with entry {
    print(parsed("42").unwrap(), parsed("4x").err().unwrap());
    try {
        parsed("4x").unwrap();
    } except RustPanic as e {
        print(e);
    }
}
```

```output
42 invalid digit
called `Result::unwrap()` on an `Err` value: ParseIntError { kind: InvalidDigit }
```

A `DynError` a function of another crate gives holds the error Rust made: `downcast_ref[T]`
reaches it and `source()` its cause. An error class the import gives conforms to `Into` at
`DynError`, Rust's own `From<E> for Box<dyn Error>`: `d: DynError = Failure(...).into()` moves
the `Failure` into the box Rust makes of it (`Box<dyn Error + Send + Sync>` where the error is
both, as an error mostly is), and `d.downcast_ref[Failure]()` gives it back. Given to a function
that takes a `Box<dyn Error>` by value, a `DynError` returns the original box if it owns the
box exclusively and the box satisfies the function's auto traits. After that call the Jac
value retains the error's text and debug representation. Its `source()` returns `None`.

A cause returned by `source()` and a reference returned by `downcast_ref` each keep the
native error alive. While either holds the box, passing the error by value gives Rust an
error made from its current text and debug representation. The same applies to a text-only
error or a box lacking a required auto trait. Rust can print this error but cannot downcast
it to the original type.

Written as a type argument, `DynError` is the boxed error the crates' own items name there,
whatever its auto traits: `Result[bool, DynError]` in a Jac class conforming to a trait whose
method returns `Result<bool, Box<dyn Error + Send + Sync>>` is that `Result`, and the method
returns `Result[bool, DynError].Ok(...)` or `.Err(DynError(shown=..., debug=...))`. Where the
crates make one generic at two forms of the boxed error (`Result<bool, Box<dyn Error>>` and
`Result<bool, Box<dyn Error + Send + Sync>>`), the type is refused (E5090), naming both.

A Jac type conforming to a trait gives a type member as `DynError` the same way:
`comptime Why: type = DynError` is the boxed error the trait's own methods name, with
their auto traits (`Box<dyn Error + Send + Sync>` where they return that). Where the
trait's methods name no boxed error, or name two forms of it, the type does not conform,
and a call of one of the trait's provided methods on it is refused (E5090), saying which.

Rust's `Option<T>` of a generic function's own `T` is `rust`'s `Option[T]`: whether it holds a
value (`some`) and the value. Its `Some` and its `None` stay apart whatever `T` is, so an
`Option<()>` and an `Option<Option<u32>>` keep their meaning, which `T | None` does not
(`Some(None)` and `None` are one value there). `held()` gives `T | None`, `of(x)` makes one from
it, and `unwrap`, `expect`, `unwrap_or`, `is_some` and `is_none` are Rust's. `neojac port` writes
`fn on<T>(..) -> Option<T>` as `def on[T](..) -> Option[T]`, and a call of it gives the caller the
`Option` the caller writes for the type it gives `T`.

A generic helper can forward `Result<Option<T>, E>` or `Result<E, Option<T>>`
when the other arm stays the same. At a call with a scalar or a loan-free
inline record, the helper runs once and port converts the selected arm to
the caller's representation.
`Ok(None)` stays distinct from `Err(e)`. A failing `unwrap`, `unwrap_err` or
`expect` prints the rejected option as `None` or `Some(value)`. Keep conversions
that require changing both arms or moving an owner with a destructor in Rust.

For a local `Result<Option<T>, E>`, `transpose()` evaluates its receiver once.
The output is absent only for `Ok(None)`. Both a present value and an error
produce an item, so a fallible iterator can yield an error without ending
the sequence. The values must have no loans or significant destruction.

```jac
import from rust { Option }

def on[T](v: T, k: int) -> Option[T] {
    if k > 5 {
        return Option[T].Some(v);
    }
    return Option[T].None();
}

with entry {
    a = on[None](None, 7);
    b = on[None](None, 3);
    c = on[int](4, 7);
    d = on[int | None](None, 7);
    print(a.is_some(), b.is_some(), c.unwrap(), c.held(), b.held(), d.is_some(), d.unwrap());
    print(Option[int].of(None).is_none(), Option[int].of(3).unwrap_or(9));
}
```

```output
True False 4 4 None True None
True 3
```

Where a Rust function takes `&mut Option<String>`, `neojac port` writes
`&mut Place[str | None]`. The `rust` module's `Place[T]` is a struct with a single
field, `value`. A local lent to the function holds its optional value there.
Passing the loan on lends the same storage, so `*slot = None` writes
`slot.value = None` and the caller sees the change. Jac checks the loan even
if the caller names it and uses it again. A call with `&mut None` borrows
fresh storage. A local that never lends its storage stays `str | None`.

This also works for an optional number or boolean. An exported C function
cannot use this representation for its argument or result. The layout of
`Place[T]` is independent of Rust's layout for `Option`. Port reports E4001
and marks the incompatible boundary in the [draft](../toolchain/port.md).

For a record such as `Point` that becomes a Jac struct, a mutable loan
of `Option<Point>` uses `&mut OptionPlace[Point]`. Each present value has
its own entry. `insert` replaces that entry. `get_or_insert` and
`get_or_insert_with` keep it if present, and only the latter waits until
the slot is empty to run its initializer. The result borrows the entry's
`item` field, so changing the point through it updates the caller's
optional value. Reading `slot.value` gives an ordinary `Point | None`.
For `slot.as_mut().unwrap()`, port lends `&mut slot.unwrap_mut().item`.
An empty slot raises the same panic as Rust's `unwrap`.

Port can lend the entry of a local, a forwarded mutable reference or
a field of a concrete local record. For example, calling
`self.names.as_mut().unwrap().next()` twice advances the same saved
enumerator. Two records initialized from the same copied option get
independent entries. Port reports E4001 if the containing record can
itself be copied, since the two copies would then share the mutable
entry. An owner can derive `Debug`, which displays the optional value.
A fixed layout, type or constant parameters, other derives or observable
destruction require a different storage contract.

Rust's `RefCell<T>` of what `neojac port` writes as Jac's own is `rust`'s `RefCell[T]`.
`borrow()` gives a `Ref[T]` and `borrow_mut()` a `RefMut[T]`: a guard, which an `own` local holds
until its scope ends, as Rust's does, and what it lends is `guard.cell.value`. A `borrow_mut()`
while a guard of the cell lives, or a `borrow()` while a `RefMut` does, raises `RustPanic` with
Rust's message. `replace(v)` is Rust's. A `RefCell` of what stays Rust's is the import's own.

```jac
import from rust { Ref, RefCell, RefMut, RustPanic }

def bump(count: RefCell[int]) {
    w: own RefMut[int] = count.borrow_mut();
    w.cell.value += 4;
    try {
        count.borrow();
    } except RustPanic as e {
        print(e);
    }
}

with entry {
    count = RefCell[int](value=1);
    bump(count);
    previous = count.replace(9);
    current: own Ref[int] = count.borrow();
    print(previous, current.cell.value);
}
```

```output
RefCell already mutably borrowed
5 9
```

### Values that borrow, and how a Rust value prints

- **A Rust value that borrows** (a type with a lifetime: `Option<&Vec<u8>>`, an `Iter<'_, u32>`,
  `Result<&str, Utf8Error>`) is a Jac value that
  [carries a borrow](../language/ownership-borrows.md#values-that-carry-a-borrow) of what rustc
  says it borrows: the receiver of the `&self` method that gave it, or the `str` or `bytes` a
  function was given. Its type is written as rustc writes it, a reference as a type argument:
  `Result[&str, Utf8Error]`, `Option[&Vec[u8]]`, `Slice[u8]` for `&[u8]`, and a `&mut` the same
  way: `fn slot_of(t: &mut Tray, k: u32) -> Option<&mut Slot>` gives an `Option[&mut Slot]`,
  whose `unwrap()` is the slot lent mutably, the tray changed through it. It is a local, a
  parameter, a result, a field of a struct (which then carries it too), a tuple's item or a local
  list's item, under the rule every such value keeps: it is not stored in a global, in a field or a
  container of a type that carries nothing, nor returned past what it borrows (E1306), and while
  it is used its owner may not be changed, moved or dropped (E1302, E1303, E1304), as Rust's
  borrow checker holds it. A value that borrows keeps what it borrows alive, as a Jac object
  keeps any object it refers to: `v = t.view(); it = t.evens(); t = Tray.new(u32(2));` still
  reads the first tray through `v` and `it`, which hold it until they end. Kept in another Rust
  value (`views.push(t.view())` of a `Vec<View<'_>>`), it is kept with what it holds: the `Vec`
  holds the tray until the `Vec` ends, though the local that owned the tray ended first.
  Jac tracks these loans through helpers that take ordinary native handles. If
  `def view(t: Tray) -> View { return t.view(); }` returns a view of the tray, the caller
  cannot change the tray while using the result. The same rule applies when a helper
  inserts the view into a vector supplied by the caller. An exclusive loan also
  prevents the caller from reading the tray through another handle.
  A method's receiver
  is the one Rust takes: `def view(self: &Tray) -> TrayView` for `&self`, `self: &mut Tray` for
  `&mut self`, and `def total(self: own Tray) -> u64` for `self` of a type that is not `Copy`. A
  call lends a `&` or `&mut` receiver as a written `&` does; a call of a method that takes
  `own self` moves the receiver into Rust, and a later use of it is a use after a move, as it
  is in Rust. A parameter Rust takes as `&T` of a type the import gives a class of is a borrow
  for the call, `p: &Placed` for `fn placed_sum(p: &Placed) -> i64`, where nothing keeps it past
  the call: the result does not borrow it and no other argument may keep it. A function of the
  program can then give its own borrow on
  (`def weighed(p: &Placed) -> int { return placed_sum(p); }`). A parameter that is kept
  (`Option<&Vec<u8>>`'s `Some(v)`, whose result borrows `v`) is the plain class, which what keeps
  it holds for as long as it lives. A `Copy` type's receiver is copied, and the caller keeps its
  value. A
  `&T` result is a borrow of the Rust value
  (`got.unwrap()` above is a `&Vec[u8]`), and a `&mut self` method lends its receiver mutably for
  the call. A slice also protects the vector through local aliases. After
  `other = rows; held = rows.as_slice();`, calling `other.clear()` before the
  last use of `held` is E1302. If you reassign `other` to a fresh vector,
  clearing it leaves the borrowed vector intact.
  A borrow of a native handle stored in a Jac object field also guards that handle.
  For example, `opt = state.first.front_mut()` prevents a call to `state.first.clear()`
  while `opt` is in use. The check follows copies of the field into local variables,
  assignments through local aliases of `state` and the arguments of a field constructor.
  A separate deque stored in `state.second` stays available.
  The borrow remains exclusive when a call consumes the value holding it. For example,
  `queue.front_mut().unwrap().push(u8.wrap(queue.len()))` is E1302. The first element
  already holds the mutable borrow when Jac evaluates `queue.len()`. Read the length
  before borrowing the element, or wait until its last use.
  A method that takes a borrowing receiver by value (`unwrap` of an
  `Option[&Vec[u8]]`) gives a result that borrows what the receiver borrowed, not the receiver,
  as Rust's signature says: an item taken out of a lending iterator's `Option` outlives the
  `Option`, and holds the iterator's owner. A result borrows what its type holds a reference
  of wherever in the type the reference stands: bare, in a tuple, in an `Option`, in a
  `Result`'s `Ok` or `Err`, one inside another. `r = t.slot(u32(2))` gives a
  `Result[tuple[&Slot, u32], String]` that holds the tray, and what is taken out of it holds
  the tray too, the `Result` gone: `t = Tray.new(u32(2)); got = r.unwrap();` reads the first
  tray's slot through `got[0]`, as does `t.slot(u32(1)).ok().unwrap()[0]`. A closure, a function
  pointer or a function item holds what it captures, never what its calls take and give: a
  method given a closure whose parameters or result name the lifetime a handle carries
  (`Total::picked(cx, n, |ar| ar.base * 2)` with `F: FnMut(&'a Arena) -> u32`) gives a result
  that borrows through the handle alone. A closure that captures a borrow carries it: the call's
  result borrows what the closure's captures borrow
  (`Total::counted(a.ctx(), n, |p| p.index + d.index)` is held no longer than `d`), never the
  closure itself, which may be a copy made for the call. A closure may give a value that
  carries the lifetime a handle of the call holds, and be lent a slice of such values, where
  every lifetime the closure's bounds name in what it gives and what it is lent (but `'static`
  and those its own signature binds) is one the call's result holds that an input which is no
  closure carries: `Args::made_by(a.ctx(), n, |p| Arg::of(p.index + 5))` is given
  `lambda (p: &Def) -> Arg { ... }`, and a closure taking `&[Arg<'a>]` is
  `lambda (p: &Def, got: &Slice[Arg]) -> u32 { ... }`, the slice lent for the call alone. A
  closure that gives a value of a lifetime of the call's own, which no input carries, is not
  offered.
- **A callback's invariant handles must come from the lifetime named by Rust.** For
  `F: FnMut(Id<'a>) -> Id<'a>`, the import traces `'a` to the receiver or an argument
  of the call. An `Id` passed to the callback carries that origin, including through
  a shared reference. Before accepting the result, the import checks its origin.
  Returning an `Id` taken from an unrelated owner raises `RustPanic`. Where the
  signature gives no origin, including a fresh lifetime for each invocation in
  `for<'a> FnMut(Id<'a>) -> Id<'a>`, the import declines the callback.
  Rust cannot keep a callback that needs these handles past the call.
- An argument is kept only in one whose type can hold it, a lifetime or a type
  parameter among what it names: `TraitRef::new_from_args(tcx, did, args)` keeps `args` in the
  handle `tcx` and nothing in `did`.
- **A value lent by a `str` or `bytes` argument keeps it.** `from_utf8(b)` gives a
  `Result[&str, Utf8Error]` that borrows the bytes made of `b` for the call: the value holds them
  for as long as it lives, and what it lends on (`decoded.ok()`, `unwrap()`) holds them too.
- **Rust's signature determines which inputs lend the result.** In
  `get(&self, k: &Did) -> Option<&V>`, the receiver alone lends it. In
  `out_of<'a>(&self, of: &'a Table<V>, k: &Did) -> Option<&'a V>`, only `of` does. An input can
  lend a result for a shorter lifetime. For example, `narrow<'a, 'b: 'a>(x: &'b Table) -> &'a Table`
  borrows `x` because `'b` outlives `'a`. Jac follows chains of these bounds too. If several
  inputs can lend the result, Jac keeps each borrow live while the result is in use.
  For example, a method of `Saved<'a>` with signature
  `store(&mut self, src: &'a [Item]) -> &'a [Item]` can return either a previously
  saved slice or the new one. Both owners stay borrowed. The call's mutable borrow of
  `Saved` ends when the method returns. With `-> &[Item]`, Rust instead ties the
  returned slice to the mutable borrow of `self`, which lasts through the slice's final use.
- **Native views keep exclusive loans.** A method on `&mut self` can return a mutable
  reference or a value that borrows its receiver. For example, `map.entry(key)` returns an
  `Entry` whose lifetime is implicit in Jac. In `bucket = map.entry(key).or_default()`,
  the call consumes the entry and lends `bucket` the vector stored in the map. Access to
  `map` resumes after the last use of `bucket`.
- **Moving a variant's payload.** A pattern such as `case Entry.Vacant(slot):` lends
  `slot`. To take ownership, match with `case Entry.Vacant():` and call
  `slot = entry.take_Vacant();` in that arm. The call consumes `entry` and transfers
  its exclusive loan of the map to `slot`. Calling it on the wrong variant raises
  `RustPanic`. Jac supplies `take_<Variant>` for a single non-`Copy` field held as a
  Rust object when the variant has a complete field list, the enum has no destructor
  of its own and the name is free on both the enum and its `Deref` target.
  When that field is a tuple, `value = result.take_Ok_1();` moves the second
  element of the tuple in `Ok`. Rust drops the other elements in field order during
  the call. Jac supplies `take_<Variant>_<index>` for a non-`Copy` enum and an
  element represented by a Rust object that carries no borrow. Indices begin at
  zero. The same tag, destructor and name checks apply.
- **Unsupported borrows.** Jac refuses a result that borrows the storage of a consumed
  receiver or a copy made for the call (a number, a char or an enum's value). It also refuses
  a bare reference into the bytes of a temporary buffer or a call that could keep a borrow of
  a temporary argument, such as `HashSet<&str>::insert`.
- **A Rust value prints as Rust shows it**: `repr()` is its `Debug` (`{:?}`), and `str()` and
  `print` its `Display` where it has one, else its `Debug`. A type with neither prints as its Rust
  type, `<adder::Bag>`. Its class is named as the program writes it, `HashSet[u32]`, in messages
  too.

```jac
import from std.collections { HashMap, HashSet }
import from std.string { String }
import from std.vec { Vec }

def main {
    m: own HashMap[u32, Vec[u8]] = HashMap[u32, Vec[u8]].new();
    v: own Vec[u8] = Vec[u8].new();
    v.push(u8(7));
    v.push(u8(9));
    m.insert(u32(1), v);
    got = m.get(&u32(1));
    inner = got.unwrap();
    print(inner.len(), inner[1], got.is_some());
    m.clear();
    print(m.len(), m.get(&u32(1)));
    s: own HashSet[u32] = HashSet[u32].new();
    s.insert(u32(3));
    name: own String = String.new();
    name.push_str("hé");
    print(s, name, repr(name));
}

with entry {
    main();
}
```

```output
2 9 True
0 None
{3} hé "hé"
```

`m.clear()` before the `print` that reads `got` would be E1302: `got` borrows `m`.

A value lent by the bytes it was given, read after those bytes, and much else since, are garbage:

```jac
import from std.option { Option }
import from std.result { Result }
import from std.str { Utf8Error, from_utf8 }

def main {
    decoded: Result[&str, Utf8Error] = from_utf8(("h\u00e9" * 3).encode());
    spilled = 0;
    for k in range(20000) {
        spilled += len(f"spill {k}".encode());
    }
    text: Option[&str] = decoded.ok();
    print(text.unwrap(), spilled > 0, from_utf8(b"\xff").is_err());
}

with entry {
    main();
}
```

```output
héhéhé True True
```

An item rustc reports that Jac cannot bind is left out with its reason (E5138), where it is
imported and, for a method, where it is called: a type that borrows and is not offered as above,
a method generic over a type no argument is of, a closure that is `Send`, a mutable reference
to an unsized struct, a type no crate gives a public path. Leaving one out never keeps the rest
of the program from building. An item of a kind Jac
does not import (a constant the interface does not give, a static, a module, a macro) is E5138
too, saying which it is, and a name the crate has no public item for is E1145. Rust items that
cannot be read or built at all are E5190.

## Tasks that wait in Rust

A [task](../language/async.md#tasks-flow-and-wait) whose call is a crate's function or a method
of a Rust value can wait in Rust while other Jac threads run. Keep the arguments
valid for the duration of the call and follow the
[sharing rules](../library/threading.md#how-threads-share-data) for callbacks.

<!-- example: not checked: needs a Rust crate with a function that waits and a Gate beside the program -->
```jac
def opener(gate: Gate) -> bool {
    awaited = wait flow gate.awaited(u64(10000));
    gate.open();
    return awaited;
}

with entry {
    naps = [flow nap(300) for k in range(4)];
    print([wait t for t in naps]);
    gate = Gate.new();
    opening = flow opener(gate);
    print(wait flow gate.pass(u64(10000)), wait opening);
}
```

```text
[300, 300, 300, 300]
True True
```

The four naps take the time of one. `gate.pass` returns once another thread has called
`gate.open`, which a thread that kept the lock while it waited would never let run.

- **`flow f(a)` runs on a thread of the program's pool, and `wait flow f(a)` on the thread that
  waits**: a loop that must stay on the thread that started the program, and still let the
  others run, is `wait flow app.run()`.
- **The waiting form of a `&self` method of a type Rust shares among threads (`Sync`) takes its
  receiver as `self: &X`**, as every other `&self` method does: the tasks that wait on one value
  at a time are counted in the module's own table, and nothing is written to the value, so
  while any of them waits, a `&mut self` method or a move of the value panics as a change
  through a shared reference does.
- **A Jac function Rust calls back while it waits** (a callback, a closure) takes the lock for the
  call, and gives it up again as it returns.
- **An `extern "C"` function is given only what no other thread can change meanwhile**: a number,
  a `bool`, a `str`, `bytes`, a `ptr`, a function, a record, a local given by `&`. Anything else,
  a `bytearray` say, is E1308.
- **A method needs a value another thread may be given**: one that is `Send`, or `Sync` for a
  method that takes `&self`, which rustc says of each type. A task of a method of any other value
  is E1308, and so is one given another Rust value as an argument.
- **A value that is `Sync` is shared while a method that takes `&self` waits in it.** Other
  threads go on calling its `&self` methods, any number of tasks wait in it at once, and a method
  that would change it or move it raises `RustPanic` until they are out.
- **Any other waiting call has its value to itself.** A thread that uses the value before the
  call returns raises `RustPanic` (`a value is used that Rust moved, or that a call that waits
  has to itself`).

### Porting a Rust worker

For a direct closure in `std::thread::spawn(move || work())`, `neojac port`
uses `JoinHandle[T].start` from `rust`. It starts a Jac thread on a host that
supports threads. Rust checks `Send` and `'static` at the original call.
The worker takes a snapshot of each scalar and can take a whole native
value that carries no loan. A `ThreadInput[T]` transfers a value with an
ordered destructor exactly once. The worker drops its remaining inputs
before `join()` returns, including when it panics.

The handle reports completion through `is_finished()`. Dropping the handle
lets the worker continue independently. Calling `join()` waits and returns
a `rust.Result[T, PanicPayload]`. The success value can be unit, a scalar
or a native value without loans or an ordered destructor. A panic gives
the same opaque payload as `catch_unwind`. Debug prints `Any { .. }`.
Jac exceptions do not run Rust's process-wide panic hook.

The sender and receiver of `std::sync::mpsc::channel` still use Rust's
channel. A blocking receive uses `wait flow` so the other thread can run.
A loop over `rx.iter()` receives until disconnection. A loop that consumes
`rx` owns its iterator and releases it on exit. A saved borrowed iterator
that could block the worker is refused.

## Calling Jac and C from Rust

A crate calls C modules and Jac functions by name, declared in an `unsafe extern "C"` block, and
the project's [archwire](../language/modules-wiring.md) says where each comes from. In a project
with C modules `shapes` and `geom`, a crate `tally` and a Jac module `helpers`:

`archwire.jac`:

<!-- example: not checked: an archwire.jac of a project with C modules and a crate -->
```jac
graph layers {
    helpers;

    """The project's C modules and its crate, which call each other and which the program calls."""
    layer libraries { shapes | geom | tally; }

    main;
}

graph import {
    edge Helpers: helpers --> libraries;
    edge Libraries: libraries --> main;

    shapes ++> geom;
    geom ++> main { geom_total }
    tally ++> geom;
    tally ++> main { tally_twice }
    helpers ++> tally { jac_double }
}
```

| Wire | Means |
|---|---|
| `helpers ++> tally { jac_double }` | The Jac module `helpers`' functions `jac_double` become C-ABI functions of that name, which the crate calls |
| `shapes ++> tally;` | The crate calls the C module `shapes`' functions by name; `shapes` is built into every program the crate is in |
| `tally ++> geom;` | The C module `geom`'s code calls the crate's `extern "C"` functions by name; the crate is linked, as a library whatever its `crate-type`, into every program `geom` is in |
| `tally ++> main { tally_twice }` | Jac binds the crate's names, as `import from tally { tally_twice }` does |

A crate takes names from a Jac module and a C module whole; any other wire into it is E5141. A Jac
function a crate calls by name that raises an exception returns 0 to Rust, and the exception's
traceback is printed on standard error. One a crate calls through an `extern "C" fn` pointer is a
callback, and what it raises is raised where Jac called into the crate, though the crate kept
the pointer from an earlier call ([A callback that raises](c-libraries.md#a-callback-that-raises)).

## A crate's files

A crate of the project's own is what cargo builds, and its files are modules of the project
besides: `ws/gear/src/teeth.rs` is `ws.gear.src.teeth`. Where one file of the crate names an item
another defines, a `-->` wire declares it, as for a file in any other language
([Declared wires](../language/modules-wiring.md#declared-wires---)):

<!-- example: not checked: a graph import block is valid only in a file named archwire.jac, beside the modules it wires -->
```jac
graph import {
    ws.gear.src.teeth --> ws.gear.src.lib { RATIO, count }
    ws.gear.src.util --> ws.gear.src.teeth;
}
```

`lib.rs` holds `use crate::teeth::count;` and `teeth::RATIO` in an expression; `teeth.rs` holds
`use crate::util::*;`.

- rustc reads the crate: its library and its programs, as cargo builds them. An import is a path
  rustc resolved to an item of the crate that another file defines, wherever the path is written.
  A method has no path of its own; the type's is the import. What a macro's expansion names
  counts for the file that calls the macro.
- A `mod` declaration is no import: it says a file is part of the crate, not that its names are
  used.
- A crate is the project's own where `jac.toml` holds its manifest (`[cargo."ws/gear"]`). A crate
  with a `Cargo.toml` that `jac.toml` does not hold is a dependency, one module whole, and so is a
  crate from crates.io. An import of another crate is cargo's, in the manifest.
- Code differs by platform (`#[cfg(windows)]`), so a crate is read for the platform being built
  and for every other platform neojac builds Rust for whose standard library is at hand. A reading
  never compiles a standard library. Where one is missing, an import no reading holds may be one
  that platform compiles, so a wire is not reported as declaring nothing (E1147) until every
  platform has been read; an import no wire declares (E1575) is reported from any.
- A reading is kept in the store by what the crate holds (its manifest and every `.rs` file
  under it), the platforms read, and the neojac that read it; it names the crate's files from the
  crate's directory. A copy of the project in another directory is checked from the same reading.
- These wires are checked by every command ([What a command judges](../language/modules-wiring.md#what-a-command-judges)), whether the program at hand uses the crate or not, and mended by `neojac fmt --fix`. A
  `macro_rules!` macro called by its textual scope leaves no path in what rustc resolves, and is
  not an import here.

## How it is built and linked

- **cargo plans, neojac compiles.** cargo resolves and fetches the dependencies from `Cargo.lock`
  and says what to build; neojac runs rustc on each crate, and each build script and procedural
  macro, as cargo would. A build script's output lines mean what they mean to cargo, in both
  spellings (`cargo::rustc-link-lib=static=cadd` and `cargo:rustc-link-lib=static=cadd`).
- **A crate is built as its cargo workspace builds it.** cargo plans a crate at the root of the
  workspace it is a package of, which is the crate itself where it is in no other. What cargo
  reads only at a workspace's root so holds for the crate, whether the program calls its
  `extern "C"` items or imports its Rust items: `[patch]`, `[replace]`, `[profile]`, and the
  workspace's `Cargo.lock`, which cargo writes there when it is missing. A crate that needs
  its dependencies patched says so in its own manifest, or in its workspace's.
- **The crates a program imports Rust items of are packages of one workspace.** rustc reads
  them together, and a type two of them share is one type only where cargo resolved them
  together. Crates of two workspaces are E5190, which names both: give them one root, a
  `Cargo.toml` with `[workspace]` and both as `members`. Crates whose `extern "C"` items a
  program calls are each built on their own, so those may be of any number of workspaces.
- **Profiles.** Each crate compiles with its profile's settings as cargo resolves them for it,
  `lto = "off"` among them, and a profile's own `rustflags` (cargo's `profile-rustflags`), which
  rustc is given ahead of those of `RUSTFLAGS`, as cargo gives them. One package that two Rust modules build with different settings
  (`debug-assertions = false` in one's `[profile.dev]`) is two crates, and the program links
  both.
- **Each crate is a thing in the store**, kept by the content of the files rustc read. A
  rebuild compiles what an edit changed and the crates that depend on it; an edit to the Jac alone
  compiles no Rust. A crate is the smallest thing rustc compiles, so editing one file of a large
  crate costs more than editing one C file.
- **Incremental mode.** A crate compiles with rustc's incremental mode where cargo's profile says
  so: a local package's crates in the dev profile (a build without `--release`), unless
  `CARGO_INCREMENTAL=0`, `build.incremental` or the profile turns it off, or the build runs under
  CI, where cargo turns it off. rustc's incremental session, which it changes on every build, is
  the project's, in `.jac/build/<builder>/state/` ([The store](../toolchain/store.md#what-a-project-keeps)), as
  are cargo's plans and each build script's output directory. An incremental crate is
  not the same bytes from build to build, since rustc names its objects at random; every other
  crate is the same bytes from every build of the same sources, wherever they, the toolchain and
  the store are, and a module's crates link in the same order from every build.
- **Variables.** A crate that reads a variable (`env!`, `option_env!`) compiles again when it
  changes, and a change to a variable cargo or rustc is configured by makes the build look again.
  When `include!`, `include_str!` or `include_bytes!` reads a file under the build script's
  remapped output directory, as in `include!(concat!(env!("OUT_DIR"), "/generated.rs"))`,
  the file's relative path and contents identify the input. Moving that directory alone
  allows reuse. A crate that also embeds the value of `OUT_DIR` in the program still
  compiles again when the value changes.
- **A migrated module can still read Cargo inputs.** Inside a package with a single
  build target, use `import from rust { cargo_env }` and pass a literal key such as
  `cargo_env("CARGO_PKG_VERSION")`. The result is a `str | None` determined at build
  time. Cargo supplies package metadata, configured variables and the build script's
  `rustc-env` directives for the selected target. A script can omit a key, in which
  case the result is `None` if the key is also absent from the environment. An input
  supplied only by the calling process gives [E5190](../reference/diagnostics/e51-2.md#e5190).
  For a direct `option_env!` with a supported literal key, `neojac port` keeps the
  Cargo manifest and writes the key into Jac. A change to the supplied value takes
  effect on the next build. Keep `env!`, nested macro reads and toolchain paths such
  as `OUT_DIR` in Rust.
- **cargo's configuration** applies as it does to `cargo build`: `.cargo/config.toml`'s `[env]`
  (a plain value, `{ value = ..., force = true }` which wins over the environment, and
  `{ value = ..., relative = true }` made absolute from the file's directory), its
  `[build] rustflags` for the target's crates (not procedural macros, which are built for the
  machine building), `RUSTFLAGS` in place of the configured flags, `CARGO_ENCODED_RUSTFLAGS` in
  place of both, and `$CARGO_HOME/config.toml`.
  When a Jac file in a workspace member imports a dependency by its Cargo
  name, the build reads configuration from that member's directory and its
  ancestors. Multiple callers must resolve the same joint build. If they
  disagree, [E5190](../reference/diagnostics/e51-2.md#e5190) names both directories.
- **Build scripts** receive the resolved flags in `CARGO_ENCODED_RUSTFLAGS`,
  separated by ASCII unit separators. The script environment omits `RUSTFLAGS`.
  Flags that enable a target feature affect `CARGO_CFG_TARGET_FEATURE`.
  `CARGO_CFG_FEATURE` lists the package's enabled features, separated by commas.
  `CARGO_CFG_DEBUG_ASSERTIONS` is present when the profile enables debug assertions.
- **`NEOJAC_DEPENDENCY_DIGEST`** is in every crate's compile environment: a digest (a multiple of
  64 hex characters) of what the crates it depends on are, their artifacts and the native
  libraries they link, by content and never by path. A crate that reads it
  (`env!("NEOJAC_DEPENDENCY_DIGEST")`) can say exactly which build of its dependencies it was
  linked with. Keep the crate that supplies this value in Rust and
  [port its callers](../toolchain/port.md) separately. A section initialized
  from this value must reflect the dependencies of the actual build. A
  translation that copied the bytes from a preview could use stale values
  or identify metadata artifacts instead of the linked libraries.
- **Builds at once.** Builds that compile Rust in one store run side by side: nothing a build
  script or rustc makes is made twice. Two builds that need the same crate at the same
  moment compile it once: one does, and the other does the rest of its work, waits for that
  crate if it has nothing else to do (`waiting for the crates another build is compiling`), and
  reads it.
- **`--release`** compiles the crate whose items the Jac binds to bitcode, which optimizes with the
  program's Jac and C, so calls inline across the languages both ways. Of a crate whose Rust
  items the program imports too, it is the shims that are so compiled: the crate's
  `extern "C"` functions are called, not inlined.
- **Each Rust module links as a unit of its own**, which shows the rest of the program only its
  interface: the names the Jac imports of it, and, for a module wired into a C module, the
  symbols that C module calls. Every other symbol of it, a `#[no_mangle]` one or one of the C its
  build scripts compile included, is private to it, so two modules may each define a symbol of
  one name. A static library a build script names from outside its build (`openssl-sys` naming
  the toolchain's OpenSSL) is linked once.
- **A crate whose Rust items a program imports is in the program once.** The crates those items
  are of link in one unit, with the shims, and what the program binds of such a crate's
  `extern "C"` interface is that unit's: a static of the crate is one static, whichever way its
  functions are called. Two modules that depend on one crate, each used through its interface
  alone, each have their own of it.
- **One standard library.** The crates of a program share one copy of `std`.
- **Panics and memory.** A panic unwinds inside Rust and aborts the program at an `extern "C"`
  boundary, as Rust defines (`panic in a function that cannot unwind`). Rust allocates with the C
  library's allocator; memory crossing the boundary is freed by the side that allocated it.
- **Targets.** A program with Rust modules builds for every platform `neojac build` does but
  `wasm32-wasi`, with `--target` and `--release` as usual; another target's Rust standard library
  is compiled the first time, as [Rust](rust.md) describes.

## What goes wrong

| Code | Cause |
|---|---|
| E5138 | The imported item, or the method called, is something Jac is not given; the message says why |
| E1145 | The crate has no public item of that name |
| E5146 | Two Rust modules both give the program a symbol the program calls by name |
| E5144 | The crates of one Rust module do not link together (two `#[global_allocator]`s, say); rustc's reason follows |
| E5140 | A crate does not compile; rustc's errors are printed first |
| E5137 | cargo cannot resolve the module (a bad `Cargo.toml`, a dependency it cannot fetch) |
| E5139 | The crate's interface cannot be read |
| E5141 | A wire into a crate other than names from a Jac module or a C module whole |
| E5190 | Rust items the program imports natively cannot be read or built; the message says why |
| E2270 | A dependency and a different module have the same name in a Jac file of the crate |
| E1637 | A value whose drop runs code is taken from a managed place into an `own` binding |
| E1625 | An instance of a generic function or method that rustc cannot make for its type arguments, written at the call or taken from its arguments |
| E1308 | A task of a Rust call is given a value another thread could change, or a Rust value no other thread may be given |

## Differences from Python and from the reference design

- Python reaches Rust through a compiled extension module (PyO3, maturin). Here a crate's
  `extern "C"` items are bound directly, and the crate is linked into the program.
- The reference design has no Rust modules.
