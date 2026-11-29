---
title: "Rust modules: shims name a reexported item by its private module, so a crate that reexports its types cannot be imported"
labels: bug
---

**Compiler:** neojac 0.5.4 (`146df902079a`), after `f6bf905`.
**Repository revision:** `4dc2575`.
Found while implementing #90, against Rune `41cfc073ca5845f1d689a41535d796f37a8f7eba`.

`f6bf905` made a `pub use` item one of the crate's own for *binding*: `import from native { El }` resolves, and `El`'s methods are bound. But the **shims** neojac generates name the item at the module it is defined in, which the crate keeps private, so nothing compiles:

```rust
// native/src/lib.rs — a facade crate: private modules, public reexports
pub use rune::{Cx, El, Env, Runtime};
pub fn el() -> El { rune::el() }
```

```jac
import from native { el, measure }
with entry { print(measure(el())); }
```

```text
error[E0603]: module `system_material` is private
   --> cache/rust-native-.../shims-.../lib.rs:424:118
    |
424 | ... }).system_material(match a0 { 0 => rune::system_material::SystemMaterial::Glass, …
    |                                          ^^^^^^^^^^^^^^^ private module
note: the module `system_material` is defined here
   --> .../rune/src/lib.rs:23:1
    |
 23 | mod system_material;
    |
help: consider importing this unit variant instead
    |
424 +  ... rune::SystemMaterial::Glass ...
```

Cargo's own suggestion is the fix: use the path the item is *given* by, not the one it is defined at. The generated code is not something the program wrote — `main.jac` never mentions `system_material` — the shim enumerates every method of `El`, including ones whose parameter types live in modules `rune` reexports (`curve`, `spring`, `transition`, `window`, `selection`, `sequence`, `keys`, `looping`, `model`, `layout_watch`, `system_material`).

204 generated lines, 11 modules, from a program that calls three builders. `rune::El` is the type a UI program builds its whole tree with, so this is the whole distance between "Rune can be imported" and not.

Making those modules `pub mod` in a local copy of the pinned source is enough for the program to compile (what we do today as a workaround) — but a crate should not have to widen its API to be importable.

### Related: the shim surface is every method, transitively

The reason the private modules come up at all is that importing a type binds **all** of its methods, and their parameter types, transitively (`rune-text`, `rune-motion`, `rune-edit`, …). A facade of free functions does not avoid it — a type that appears in an imported signature is still shimmed whole. On a 20 GiB machine, compiling and linking Rune this way runs out of disk (`No space left on device` inside `rustc`, reported as `E5190: … cannot be read or built: rune_kit`). Binding only the methods a program calls would make patch-requiring crates of this size tractable.

### Related: a disk-full is reported as E5190

When rustc fails for lack of space, the message shown is `E5190: the Rust items the program imports cannot be read or built: <crate>` with the real reason scrolled away, which reads like a binding failure. Worth quoting the last rustc line on stderr as the cause.
