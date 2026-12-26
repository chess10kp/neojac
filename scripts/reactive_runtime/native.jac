import from stdjac { NativeObservation, observe }

node Folder {}

node Item {}

edge Holds: Folder --> Item {}

with entry:__main__ {
    hooks = NativeObservation();
    hooks.install();
    folder = Folder();
    count = observe(lambda -> int { return len([folder ->:Holds:->]); });
    count.subscribe(lambda (size: int) { print(size); });
    item = Item();
    folder +>:Holds:+> item;
    folder del --> item;
    count.dispose();
    hooks.close();
}
