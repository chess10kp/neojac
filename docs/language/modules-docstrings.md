---
description: Docstrings - where a docstring is written (before the declaration it documents), the module's docstring and __doc__, the one docstring a project's module keeps, which says what it is for, and what a stray string is.
keywords: docstring
grammar: docstring_target
---
# Docstrings

```ebnf
docstring_target ::= STRING (test_decl | enum_decl | type_alias | ability | global_vars | comptime_element | asm_template | impl_def | module_code | default_element | decorated)
```

A docstring is a string literal written immediately before the declaration it documents.

- **The module's docstring** is a string that opens the file. It is the module's `__doc__`.
- **A declaration's docstring** precedes a function, an archetype, an enum, a `glob`, a type alias,
  an `impl`, a `test` or a `with entry` block. Inside an archetype's body it precedes a member.
- A string at the top level that precedes anything else, such as an `import`, documents nothing and
  is warned of (W0060): the program still builds.
- A file that opens with one string followed by a declaration gives that string to the module. To
  document both, write two strings.
- **In `archwire.jac`**, a layer opens with a docstring that says what it owns (E2376), an edge
  rule may open with one that says what it is for, and nothing else there has one
  ([What a box says it is for](modules-layers.md#what-a-box-says-it-is-for)).

In a project, every Jac module opens with a docstring (E2377), and it is the one docstring the
module keeps: the one its declaration file opens with, which says what the module is for. Its
first paragraph is the summary its box shows in the architecture's
picture, 120 characters at most (E2373), and what follows a blank line is Markdown, of any length
([What a box says it is for](modules-layers.md#what-a-box-says-it-is-for)). Every other docstring
is W3051: a declaration's, and one an impl or test annex opens with. What it would say goes in
the project's README or docs, and `neojac fmt --fix` removes it. Where `jac.toml`'s `[fmt]` says
`notes = true`, the fix keeps what it said in the module's notes annex, `notes/<module>.md`
([Lint rules](../toolchain/lint.md#the-notes-annex)). A module of a `cpython` space keeps its
docstrings, which are the `__doc__` Python reads, and a project written by hand may take the rule
out.

In Python a function's docstring is the first statement of its body. Here it is written before the
`def`; a string as the first statement of a body is an expression statement and needs its `;`.

```jac
"""Area helpers."""

"""The largest side the helpers accept."""
glob limit: int = 100;

"""The area of a square of side `n`."""
def area(n: int) -> int {
    return n * n;
}

with entry {
    print(__doc__);
    print(area(3) <= limit);
}
```

```output
Area helpers.
True
```

```jac
# expect: W0060
"""About this module."""

"""About the import."""
import os;

with entry {
    print(os.sep);
}
```

## Differences from Python

- A docstring is written before its declaration, not as the first statement of a body.
- A string at the top level that documents nothing is warned of (W0060), not an expression.
