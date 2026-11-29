---
title: "Rust modules: a fn-pointer parameter, and a closure whose signature names &mut T or a crate type, cannot be bound"
labels: bug
---

**Compiler:** neojac 0.5.4 (`146df902079a`, linux-x86_64) — the release with `f6bf905` (reexports, a dependency's types, generics from arguments, kept closures, tasks that wait in Rust).
**Repository revision:** `4dc2575`.
Found while implementing #90, against Rune `41cfc073ca5845f1d689a41535d796f37a8f7eba`.

Two closure shapes are refused. Both decide whether a Jac program can drive a Rust library's own entry points, or only be driven by a Rust host.

## 1. A `fn`-pointer parameter

```rust
// probe/src/lib.rs
pub fn apply_fn(f: fn(i64) -> i64, x: i64) -> i64 { f(x) + 1 }
```

```jac
import from probe { apply_fn }
def inc(x: int) -> int { return x + 1; }
with entry { print(apply_fn(inc, 41)); }
```

```text
probe_b.jac:1:21: error[E5138]: 'apply_fn' of the Rust module 'probe' cannot be bound: its parameter f has the Rust type other(fn(i64) -> i64)
```

A non-capturing Jac function is exactly what a `fn(..) -> ..` parameter takes; `impl Fn(..) -> ..` parameters already accept it.

**Blocks:** `rune::Runtime::new(state, view: fn(&S, &mut Cx<S>) -> El, viewport, env)` and `AppSpec::new(title, size, init: fn() -> S, view: fn(&S, &mut Cx<S>) -> El)`. With this, a Jac program could own the runtime and write its own view.

## 2. A closure signature naming `&mut T`, or returning a crate type

```rust
pub struct Ctx<S> { /* ... */ }
pub struct App { pub on: bool }
pub struct Tree { pub tag: String }

pub fn ctx_num(f: impl Fn(&mut Ctx<App>) -> i64 + 'static) -> i64   // refused
pub fn ret_tree(f: impl Fn(i64) -> Tree + 'static) -> String        // refused
```

```text
probe_e.jac:1:31: error[E5138]: 'ctx_num' ... it takes a closure of the Rust type refmut(adt(probe::Ctx;adt(probe::App)))
probe_d.jac:1:37: error[E5138]: 'ret_tree' ... it takes a closure of the Rust type adt(probe::Tree)
```

The same types cross fine everywhere else: `Ctx[App]` and `Tree` are ordinary argument and return types, and `&mut Ctx[App]` is an ordinary *parameter* of the crate's own function. Only the closure signature rejects them — this reads as a hole in the shape check, not a design limit.

**Blocks:** `rune::El::on_press<S>(self, f: impl Fn(&mut S) + 'static)` and every Rune handler taking `&mut State`; and any view closure returning `El`.

Together with (1) this is what forces a Rust host adapter: the tree can be built in Jac, but the handler has to be a no-argument Jac lambda called from a Rust closure, and the view has to be a Rust function.

Repros: `examples/native_gates` in the branch that accompanies #90 — 20-line crate, 3-line program, seconds to build.
