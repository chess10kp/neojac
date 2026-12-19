---
name: testing-and-formatting
description: Use when writing or running tests for Jac code, reading a failing neojac test run, formatting Jac source with neojac fmt, or satisfying the lint rules a project keeps: test blocks, neojac test with -k, fmt, fmt --check, fmt --fix and [check.lint].
---
# Testing and formatting

## When to use this

Use it to add tests to Jac code, to run them and read what failed, to format what you changed, and to satisfy a project's lint rules. It assumes `writing-jac`; a project with no `jac.toml` yet starts in `starting-a-project`.

## Before you start

```sh
neojac docs language/tests       # the test declaration
neojac docs toolchain/test       # neojac test: finding modules, -k, -o, output, statuses
neojac docs toolchain/fmt        # the layout, --check, --fix
neojac docs toolchain/lint       # every lint rule, and which fmt --fix applies
```

## Steps

### 1. Write test blocks

A test is a top-level declaration: `test "name" { ... }` with `assert` statements. Put tests in the module, or in its test annex `<module>.test.jac` beside it or `test/<module>.test.jac`; an annex sees the module's names without importing them. A test passes when its body ends, and fails on a failed `assert` (shown with its message) or any other exception.

```jac
"""Prices in cents, and their text."""

def cents(text: str) -> int {
    (whole, _, frac) = text.partition(".");
    return int(whole) * 100 + int((frac + "00")[:2]);
}

def label(c: int) -> str {
    return f"{c // 100}.{c % 100:02d}";
}

with entry:__main__ {
    print(label(cents("12.5")));
}

test "whole numbers" {
    assert cents("3") == 300;
}

test "rounds to two places" {
    assert cents("1.239") == 123;
}

test "label pads cents" {
    got = label(705);
    print("label was", got);
    assert got == "7.5", f"got {got}";
}

test "parse then label is the same text" {
    for t in ["0.05", "12.50"] {
        assert label(cents(t)) == t;
    }
}

test "text that is no number" {
    cents("x");
}
```

- A test is checked like the rest of the module. Each test runs in a process of its own: the module's own code (globals and plain `with entry` blocks) runs first, then the one test, so a global one test changes is unchanged for every other, and a module's tests run at the same time. A test that writes files writes them under `os.environ["NEOJAC_TEST_DIR"]`, a private directory that starts empty and is removed when the test finishes. Print any failure details you need to keep.
- **A program's main code goes in `with entry:__main__`**, as above: it runs when the module is built and run as the program, and not under `neojac test` or when the module is imported. Keep a plain `with entry` for setup the tests rely on.
- To test that something raises, catch it: `try { cents("x"); assert False, "no error"; } except ValueError {}`.
- A walker is tested by building a small graph in the test, spawning, and asserting on the walker's fields (`modelling-with-graphs`).

### 2. Run the tests of what you changed

```sh
neojac test prices.jac             # one module; its annexes come with it
neojac test prices.jac -k label    # only tests whose names contain "label"
neojac test                        # the directories jac.toml's [test] lists
```

For the module above, where two tests are wrong on purpose:

```text
prices.jac:27:5: FAILED[rt AssertionError]: label pads cents: got 7.05
... the source line, the traceback, and after `output:` what the test printed: label was 7.05
... ERRORED[rt ValueError]: text that is no number: invalid literal for int() with base 10: 'x' ...
prices.jac: 3 passed, 2 failed
FAILED prices.jac::label pads cents
FAILED prices.jac::text that is no number
```

A failure is a diagnostic at the line the test stopped at: `FAILED[rt <exception>]` for an assertion that failed, `ERRORED[rt <exception>]` for another exception, with the test's name and message. What a test printed shows only when it fails. The last lines name every failure. A module whose runner does not build is listed first with its diagnostics: resolve those as in `resolving-diagnostics`.

| Exit status | Meaning |
|---|---|
| 0 | Every test passed |
| 1 | A test failed, a runner did not build, or the command line was wrong |
| 5 | No tests found under the paths, or `-k` matched none |

`neojac test prices.jac -o runner` builds the runner without running it; `./runner -k label` runs it, for a debugger or another platform.

### 3. Format only the files you changed

```sh
neojac fmt prices.jac impl/prices.impl.jac
neojac fmt --check prices.jac      # lists files that would change, exit 1 if any
```

There are no layout options. `fmt` never changes meaning, keeps every comment, and refuses to write a file that does not parse (exit 1, with the diagnostics). Do not run it over a whole tree you did not change.

### 4. Satisfy the lint rules

Jac formats to 88 columns. Wrap module, layer and edge rule docstrings by hand, counting quotes and indentation.

Every project keeps the `"clean"` rules (`writing-jac`, step 2), and `neojac check`, `build`, `run` and `test` all report them. A program in no project (no `jac.toml` above it) is judged by none.

- `[check.lint] select` only adds the two rules in no group: `select = ["no-print"]`. A name the project keeps already (`"style"`, `"clean"`) is E3058.

```toml
[check.lint]
select = ["no-print"]
```

A finding names its rule in brackets:

```text
calc.jac:3:5: error[W3002]: a `has` after one with the same modifiers belongs in it: `has a: A, b: B;` [combine-has]
calc.jac:23:5: error[E3012]: print() is not allowed in this project [no-print]
```

`neojac fmt --fix <files>` rewrites every finding that has a fix (the `clean` rules except `docstring-width`) and every old spelling the language rejects, then formats: it moves bodies into `impl/<module>.impl.jac`, and deletes comments and docstrings, but the docstring a module's file opens with. `no-print` and `too-many-params` need you. `neojac fmt --fix --check <files>` lists what `--fix` would change, writing nothing.

## What a correct result looks like

```sh
neojac check prices.jac            # quiet, status 0: types, the module's tests, the lint rules
neojac test prices.jac             # "N passed", "1 of 1 module passed", status 0
neojac fmt --check prices.jac      # quiet, status 0
```

## Mistakes to expect

| Symptom | Cause | Fix |
|---|---|---|
| E0046 | A `test` inside an `obj` | Tests are top-level |
| E0013 | A `test` inside a function | Tests are top-level |
| Status 5, `no tests found` | No module under the paths has a test, or `-k` matched nothing | Check `[test] directories` and the `-k` text |
| A test's print is missing | Output is shown only for a failing test | Assert on the value instead |
| The program's own work runs during `neojac test` | Its main code is in a plain `with entry` | Move it into `with entry:__main__` |
| W3050 `[strip-comments]`, W3051 `[strip-docstrings]` | A comment, or a docstring other than the one a module's file opens with, in a project's source | Say what it said in the commit message (`writing-jac`, step 2), and run `neojac fmt --fix <files>` |
| E3057 | A name in `select` that is no rule | Use a rule name from `neojac docs toolchain/lint` |
| E3058 | `select` names a rule the project keeps already | Remove it |
| `internal error: neojac fmt would change the syntax tree` | A formatter defect; the file is left as it was | Report it with the file (`resolving-diagnostics`) |
| A test annex's errors not shown by `check main.jac` | Only the main module's tests are checked | `neojac check <module>.jac`, or `neojac test` |

## Where to look things up

| Question | Command |
|---|---|
| `[test]` keys | `neojac docs test.directories` |
| `assert` | `neojac docs assert` |
| `[check.lint]` keys | `neojac docs check.lint.select` |
