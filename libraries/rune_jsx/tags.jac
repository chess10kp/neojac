"""The `ui` binding of a space that runs Rune components: its JSX is typed.

A native space with no binding reads JSX as HTML markup: a nested child is `Markup`
(E1053), and `key` and `ref` are refused on a tag (E1644). A space that selects this
binding calls what each tag names and checks every prop and child against that
function's signature: `<Column><Text content="a" /></Column>` is
`Column(children=Text(content="a"))`, and several children are a list.

The binding supplies no lowercase tags. The elements of a Rune window are the
components of `rune_api.ui`, capitalised tags that call functions in the application's
scope. They read the component runtime of stdjac, which a binding and the libraries it
declares cannot import (E2233).
"""
