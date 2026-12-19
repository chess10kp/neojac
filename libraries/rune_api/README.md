# Rune API for Jac

This experimental source package exposes typed Jac functions over Rune's
native `El` builder. From a project in `examples/`, add the package by path
in `jac.toml`.

```toml
[packages]
rune_api = { path = "../../libraries/rune_api" }
```

```jac
import from rune_api { Col, Element, Text, Pressable }

def button(click: Callable[[], int]) {
    target = Element().size(120.0, 40.0).center().key("increment");
    return Col().child(Pressable(target.child(Text("Increment")), click));
}
```

`Col()`, `Element()` and `Text(content)` construct native elements.
`Pressable(element, handler)` returns an element with a retained zero-argument
Jac callback. The callback returns an integer which the proof's host records.
Keep captured data valid for the handler's lifetime. See the [standalone
counter](../../examples/rune_counter) for a complete application using
`Kit`, `Switch` and the headless `press` helper from `rune_api.native`.

The [native crate](native) also backs the proof through the
[`desktop` symlink](../../examples/rune_native_proof/desktop). Its Rust package
name remains `rune_native_proof`. It includes test instrumentation. The
manifest pins upstream Rune, while the [Linux verification procedure](../../examples/rune_native_proof/PACKAGE_VALIDATION.md)
uses a temporary copy with a patched Rune checkout and logical frame hooks.
For a persistent component window, follow the [interactive example](../../examples/rune_live/README.md).
Its staging script adds the generated exports, native adapters, component
hooks and desktop driver to a copy of this library. Import
`run_component` for synchronous input, `run_async_component` for standard
asyncio on Linux, or `run_scheduled_component` for explicitly scheduled jobs.
These drivers are available in the staged package. Native JSX compiler
support and registry distribution remain separate work.
