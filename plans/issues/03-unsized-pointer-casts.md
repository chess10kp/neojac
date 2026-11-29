---
title: "Rust modules: a method of an unsized type (std::path::Path) is shimmed as a thin-to-fat pointer cast"
labels: bug
---

**Compiler:** neojac 0.5.4 (`146df902079a`).
**Repository revision:** `4dc2575`.
Found while implementing #90, against Rune `41cfc073ca5845f1d689a41535d796f37a8f7eba`.

Once the shims of a crate's reexported types compile (see the private-module
report), binding a crate that mentions `&Path` anywhere produces shims for
`Path`'s own methods, and those do not compile:

```text
error[E0607]: cannot cast thin pointer `*mut c_void` to wide pointer `*const std::path::Path`
    --> cache/rust-native-.../shims-.../lib.rs:4198:31
     |
4198 |         let __r = (unsafe { &*(s as *const std::path::Path) }).to_str();
     |                               ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
```

13 of them (`to_str`, `to_string_lossy`, `is_absolute`, `is_relative`, …): `Path`
is unsized, so `*const Path` is a fat pointer and cannot be cast from `*mut c_void`.
`str` and `[u8]` cross as `str` and `bytes`, but `Path` has no such form and still
gets method shims.

Reproduced by importing any crate whose interface carries `&Path` — here
`rune::El`, whose drag-and-drop builders take `&Path`/`&[PathBuf]`. Demoting those
six methods (`on_drop_files`, `accepts_files`, `accepts_drag`, `on_drop_rejected`,
`drag_paths`, `set_represented_file`) in a local copy of the source removes it,
which is the workaround we use; the methods are not what the program calls.

Two ways out, either is fine for us: leave the unsized type's methods out with an
`E5138` that says why (the crate's own methods that take `&Path` stay callable),
or carry `&Path` as a `str`/`ptr`-shaped value the way `&str` and `&[u8]` already are.
