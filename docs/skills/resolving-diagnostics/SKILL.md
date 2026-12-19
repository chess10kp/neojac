---
name: resolving-diagnostics
description: Use when neojac check, build or test reports an error such as error[E1452] or error[W2001], or a built program stops with a traceback: how to read the diagnostic, look its code up, fix errors in the right order, and tell a mistake in your code from a defect in neojac.
---
# Resolving neojac diagnostics

## When to use this

Use it when `neojac check`, `neojac build` or `neojac test` prints `error[...]`, when a built program ends with a traceback, or when neojac itself fails. It assumes the loop of `writing-jac`. Errors from the lint rules a project keeps are covered in more depth by `testing-and-formatting`, and errors from moving the reference design code by `porting-from-the-reference-design`.

## Before you start

Run the narrowest command that shows the error, on the main module that imports the file you changed:

```sh
neojac check main.jac
```

`check` reports what a build would, plus the main module's own tests and the project's lint rules. It writes to stderr and exits 1 when there is any error.

## Steps

### 1. Read each diagnostic

Its parts:

```text
c3.jac:6:9: error[E1030]: Cart has no field 'totl'
 6 |     t = c.totl;
   |         ^^^^^^

1 error
`neojac docs E1030` explains an error by its code.
```

`file:line:column` (from 1), the code, the message, the source line marked with `^` from where the mistake's place starts to where it ends. A `warning[CODE]` is shown the same way and fails nothing. A lint finding ends with the rule's name in brackets, `[combine-has]`. An error inside a generic function's copy carries a line `in positive[-1], asked for at main.jac:7:11` naming the call that made the copy, one such line for each copy back to your code. An error raised while a `comptime def` runs (a decorator's, `@restspec`'s) is shown at your call or decorator, with a `Traceback` of the lines of the comptime functions it ran.

### 2. Look the code up

`neojac docs E1030` prints the message's template, what it means, a program that raises it and the fix. A code means one condition everywhere, so the entry applies whatever the message's details.

The codes a new program meets most, what usually raises each, and its fix:

| Code | What raises it | Fix |
|---|---|---|
| W3050 | A `# comment` | `neojac fmt --fix` deletes it; say it in the commit message or the docs (step 6) |
| W3051 | A docstring, or any string written as a statement, but the docstring a module's file opens with | As W3050 |
| W3058 | A docstring extends past column 88 | Wrap prose at a space, counting indentation and quotes. A single newline keeps the paragraph together. |
| E2373 | A module's, a layer's or an edge rule's docstring whose first paragraph is over 120 characters | Say what it is for in a shorter first paragraph; the rest follows a blank line |
| E2201 | A module `graph layers` places nowhere | Name it in its layer, or by its name at the top of `graph layers`: `tools;` |
| E2376 | A layer in `archwire.jac` with no docstring | Write one on the line before `layer <name> {`, saying what the layer owns in a first paragraph of 120 characters at most |
| E2377 | A Jac module of a project whose declaration file does not open with a docstring | Open the file with one, before anything else, saying what the module owns in a first paragraph of 120 characters at most |
| E2378 | A layer that holds one box (one module or one child layer after expanding wildcards) and nothing else | Write that box where the layer is, and delete the layer |
| E2379 | A layer that is the project's only box | Write what it holds at the top of `graph layers`: `main \| tools;` |
| E2380 | A level (the top of `graph layers`, or a layer) that holds more than 10 direct children after expanding wildcards | Group some of them in a layer, with its docstring, and add the edge rules E2099 then names |
| E2381 | A layer more levels down than the project's size needs: a project of 4 boxes or fewer has no layer, one of 5 to 16 has layers at the top only, one of 17 to 64 one level more | Move what the layer holds up into the level above, and delete the layer |
| W3055 | A function's body written in the module | `neojac fmt --fix` moves it into an `impl` in `impl/<module>.impl.jac` |
| W3037 | `-> None` on a function or a method | Drop it, as `neojac fmt --fix` does: `def log(msg: str) {` |
| E2087 | A declaration with `;` and no `impl`: often a module written again whole after `fmt --fix` had moved its bodies to `impl/<module>.impl.jac` | Write the body in the declaration, or an `impl` in the module or its annex; bodies `fmt --fix` moved are in the annex |
| E0013 | A keyword as the name of a local, a parameter, a field or a method: `entry`, `by`, `here`, `flow`, `f32` | Another name, or a backtick before the keyword where the name is bound and wherever the bare word would be read as the keyword: `` `entry = 1; `` and ``print(`entry);``. After `.` and in a keyword argument the word is written bare (`neojac docs language/lexical-structure`) |
| E1540 | In a browser space, a module only the native runtime provides, such as `math` | JavaScript's own `Math`, which needs no import: `Math.floor(x)`, `Math.hypot(a, b)`, `Math.PI` |
| E1030 | A JavaScript method on a Jac value, such as `xs.push(v)` | The method Python's type has: `xs.append(v)` |
| E1146 | A name wired into a module that never uses it | Remove the name from the wire in `archwire.jac`, or use it |
| E2346 | A name of another module used with no wire bringing it in | Add the wire the message gives to `archwire.jac`; E2099 may follow, naming the `edge` rule to add |
| W2001 | A name read before it is defined or imported, such as `JsNull` or `js_array` | Import it: `import from js { JsNull, js_array }`; or define it, or correct the spelling |
| E1452 | One local bound to two types | Declare its type where it is first bound, the type that takes both or their union, or use a second name |
| E2225 | `pass` | Leave the block empty: `{}` |

### 3. Fix the first error first

neojac checks in phases (syntax, declarations, types and ownership, lint) and reports a later phase only once the earlier ones are clean. Within syntax, one mistake can produce several errors after it, and the parser notices a mistake where the next token is, often on the line after it:

```jac
# expect: E0002 x3
def label(n: int) -> str {
    if n > 0 {
        return "pos";
    }
    return "neg"
}

with entry {
    x = label(1);
    print(x
}
```

This reports `missing ';'` at the `}` that closes `label` (the `;` belongs after `return "neg"`, on the line before), then `missing ','` and `missing '}'` at the end of the file, which are both consequences of the one missing `)` after `print(x`. Fix the first error, run `check` again, and repeat. Once syntax is clean, fix each type error in order; one cause rarely produces two type errors.

### 4. Expect some codes in pairs

These are one mistake reported at two places:

| Pair | Fix at |
|---|---|
| E1229 at a call, with the error inside the copy it asked for (E0109, E1001, ...) | The call's arguments |
| E1284 at a bounded generic's declaration, with E1030 or E1110 at the use | The bound or the body |
| E2093 on `archwire.jac`, with that file's syntax errors | `archwire.jac` |

```jac
# expect: E1229, E0109
def positive[comptime N: int](x: int) -> int {
    comptime assert N > 0, "N is positive";
    return x * N;
}

with entry {
    print(positive[-1](3));
}
```

### 5. A spelling neojac rejects is fixed by the formatter

W3001, W3004, W3005, W3007, W3009, W3013, W3039, W3043, E0155 to E0163 and E2084 each name an old spelling (`@staticmethod`, `def __init__`, `def f()`, `case (a, b):`, `sem x is`, `def f -> int { e }`, `lambda (x: int) { x * 3; }`, ...), and so does a missing `;` after `visit x` or a missing `,` after an enum's last member. Run `neojac fmt --fix <file>`, then `check` again. The table "Spellings neojac always rejects" in `neojac docs toolchain/lint` lists them. Fix W3010 (an impl whose signature differs from its declaration) by hand, copying the declaration's signature into the impl, before you run `fmt --fix` on that file.

### 6. A lint finding

(`[rule-name]` at the end) comes from a rule the project keeps: `"clean"`, which every project keeps, or one its `jac.toml` adds. Most have a fix: `neojac fmt --fix <file>`. `neojac docs toolchain/lint` says which.

**Never add `human_mode = true` or `kind = "fixtures"` to `jac.toml` to quiet a rule** (`writing-jac`, step 1).

A comment or a docstring (W3050, W3051) is deleted by the fix, but the docstring a module's file opens with stays. Say what the others said in the commit message, or in the project's README or docs (`writing-jac`, step 2).

### 7. An error whose location is not your code

Read the whole report first:
- A location inside a generic's body with an `asked for at` line is your call's fault: fix the call. The last such line is in your code; a `where 'f' is ...` line says which field, member or item of a `comptime for` the copy was made for.
- A location inside neojac's runtime or a library module, with an error of yours in the same report: fix yours, and the other usually goes.
- Only errors in neojac's own files, for code that follows the documentation: treat it as a defect (step 9).

### 8. A traceback when the program runs

is an exception nothing caught. It goes to stderr and the exit status is 1:

```text
Traceback (most recent call last):
  File "t1.jac", line 6, in <module>
    print(price("ink"));
  File "t1.jac", line 2, in price
    return {"pen": 2}[item];
KeyError: 'ink'
```

The last line is the exception; the frames above it go from the outermost call to where it was raised, each with its source line when the program can read the file from where it runs. `neojac docs library/exceptions` lists the builtin exceptions. An `OverflowError: integer overflow` means an `int` passed 64 bits.

### 9. When it is neojac's defect

Signs: `internal error` in neojac's output, a crash or a segmentation fault of neojac or of a built program, a program that checks but does not build, an error that contradicts the documentation's own example, or a wrong result. Then:
- reduce it to the smallest whole program that still shows it;
- report it with that program, the command, and what neojac printed;
- do not rewrite working code to dodge it, and do not leave a workaround in the code without saying so.

## What a correct result looks like

`neojac check main.jac` prints nothing and exits 0 (on a terminal, one line `✓ Checked main.jac in 0.21s`). Then the build and the tests pass as in `writing-jac`.

## Mistakes to expect

| Mistake | What happens | Do instead |
|---|---|---|
| Fixing errors from the bottom of the report | Consequences of the first error are fixed by hand and come back | Fix the first, re-run |
| Treating a `W` code as a warning | The build still fails: every diagnostic is an error | Fix it like any other |
| Searching the message's text | Details vary; the code does not | `neojac docs <code>` |
| Reading E5090 as a mistake in the code | It names something neojac does not build yet | Use the form the entry suggests |
| Expecting `check main.jac` to check an imported module's tests | Only the main module's tests are checked | `neojac check other.jac`, or `neojac test other.jac` |
| Reading the line of a syntax error literally | The mistake is often at the end of the line before | Look at the token before the `^` |

## Where to look things up

| Question | Command |
|---|---|
| One code's meaning and fix | `neojac docs <code>` |
| The diagnostic format, phases, code ranges | `neojac docs toolchain/check` |
| Every code, by range | `neojac docs section diagnostics` |
| Rejected spellings and lint rules | `neojac docs toolchain/lint` |
| What `fmt --fix` rewrites | `neojac docs toolchain/fmt` |
| Exceptions at run time | `neojac docs library/exceptions` |
