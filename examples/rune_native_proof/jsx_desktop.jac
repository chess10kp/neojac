# Baseline: unbound native JSX produces HTML markup.
def view -> Markup {
    return <div>Counter</div>;
}

with entry {
    print(view());
}
