# The bindings #90 was blocked on, on neojac 0.5.4 and 0.6.1

[#90](https://github.com/jaseci-labs/neojac/issues/90) was blocked on four compiler
gaps recorded in the 0.5.3 baseline: a crate's reexports, a type a dependency
defines, a type parameter taken from an argument, and a closure Rust keeps — plus
no way to wait in Rust without the program's lock. `neojac` 0.5.4 (fix commit
`f6bf905`, *Rust modules: reexports, a dependency's types, generic arguments,
closures Rust keeps, and tasks that wait in Rust*) gives all of them. This
example is the smallest program that shows each one, so the Rune proof can
depend on them.

## Pins

| | |
| --- | --- |
| neojac | 0.5.4, build `146df902079a`, `linux-x86_64` |
| rerun | 0.6.1, build `1cf52dd988a8`, same output (`waits: … 200 ms`) |
| repository revision | `4dc2575` (`feat/90-rune-native-proof-0.5.4`) |
| fix commit | `f6bf905` (in `v0.5.4`, not in `v0.5.3`) |

## Run

```sh
neojac build main.jac -o native_gates --release && ./native_gates
```

```text
reexport: 16613023 fd7e9f-tag 2
generics: QUIET fd7e9f-own
retained: 6 8 [3, 4]
waits: True True 201 ms
```

## What each line proves

- **`reexport`** — `probe` gives `pub use dep::{Color, palette}`, and the program
  imports `probe` alone. `Color` is `dep`'s class, `Color::named(impl
  Into<String>)` takes the `str` argument as `&str`, `len(palette())` is a `Vec`
  of `dep`'s values.
- **`generics`** — `loudly(s: impl AsRef<str>)` and `Color::label<S: Into<String>>`
  take their type parameter from the argument, of a function and of a method.
- **`retained`** — `Hook::new(f: impl Fn(i64) -> i64 + 'static)` keeps the Jac
  lambda; `hook.fire(3)` and `hook.fire(4)` run it after `new` returned, and its
  captured `glob fired` shows `[3, 4]`. This is the retained-callback ownership
  the proof needs, without a hand-written `ptr`/`hold`/`release` adapter.
- **`waits`** — `wait flow gate.pass(u64(5000))` waits in Rust and returns in
  **201 ms** (200 ms on the 0.6.1 rerun), because the `flow opener(gate)` task ran `nap(200)` and called
  `gate.open()` meanwhile. The program's lock is released during the foreign
  wait; the callback reentry that takes it again is the same rule.

## Single executable

`neojac build --release` writes one executable with no companion libraries
(`ldd` names no neojac library). A development build writes
`libneojac-rust-<hash>.so` beside the executable and must be shipped with it, so
the release build is the one #90's single-executable gate needs.

## Files

- `dep/` — the dependency: `Color` and its typed constructors.
- `probe/` — the crate the program imports: reexports, the kept closure, the
  generic function, and the waiting `Gate`.
- `main.jac` — the program, one section per gate.
