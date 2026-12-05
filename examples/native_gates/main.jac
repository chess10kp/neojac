"""The gates #90 was blocked on, on neojac 0.5.4: a crate's reexport, a
dependency's types, a closure Rust keeps, and a task that waits in Rust."""

import from probe { Color, palette, Hook, loudly, Gate, nap }

import from time { monotonic }

glob fired: list[int] = [];

def double(x: int) -> int {
    fired.append(x);
    return x * 2;
}

def opener(gate: Gate) -> bool {
    nap(u64(200));
    gate.open();
    return True;
}

with entry {
    # 1. `pub use dep::{Color, palette}`: dep's item, through probe alone.
    c = Color.named("teal");
    print("reexport:", c.rgb(), c.label("tag"), palette().len());

    # 2. a type parameter taken from the argument, function and method.
    print("generics:", loudly("quiet"), c.label("own"));

    # 3. a closure Rust keeps: the Jac lambda runs after `new` returned.
    hook = Hook.new(double);
    print("retained:", hook.fire(3), hook.fire(4), fired);

    # 4. a task that waits in Rust: other threads run meanwhile.
    gate = Gate.new();
    started = monotonic();
    opening = flow opener(gate);
    print(
        "waits:",
        wait flow gate.pass(u64(5000)),
        wait opening,
        int((monotonic() - started) * 1000),
        "ms",
    );
}
