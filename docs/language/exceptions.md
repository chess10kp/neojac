---
description: Raising and handling errors: try with except, else and finally, raise, bare raise and raise from, defining exception classes, notes added with add_note, assert, and what an exception nothing catches prints.
keywords: exception, exceptions, try, except, finally, raise, raise from, assert, traceback, uncaught exception, exception class, awaiting, add_note, __notes__, note
grammar: try_stmt, except_clause, raise_stmt, assert_stmt
---
# Exceptions

An exception is an object that a `raise` throws and a `try` catches. A raised exception unwinds the
calls in progress, running their `finally` blocks, until an `except` clause that names its class
takes it. One that nothing catches ends the program.

The builtin exception classes (`ValueError`, `KeyError`, `OverflowError`, ...) and their hierarchy
are those of Python; see `neojac docs builtin exceptions`.

## `try`

```ebnf
try_stmt ::= "try" block ("awaiting" block)? except_clause* else_stmt? ("finally" block)?

except_clause ::= "except" "*"? expression ("as" NAME)? block
```

1. The `try` block runs.
2. If it raises, the `except` clauses are tried in order. The first whose class the exception is an
   instance of runs, with the exception bound to the name after `as`. A clause may name a tuple of
   classes: `except (KeyError, IndexError) as e`. If no clause matches, the exception goes on
   unwinding.
3. If the `try` block raised nothing, the `else` block runs. An exception the `else` block raises is
   not handled by this `try`'s clauses.
4. The `finally` block runs last, whatever happened: after a handled exception, while an unhandled
   one unwinds, and when a `return`, `break` or `continue` leaves the `try`, `except` or `else`
   block.

In a CPython space, `except any` catches every exception, including `SystemExit`
and `KeyboardInterrupt`. It works like Python's bare `except:` even when a local
name hides `BaseException`. Use `except any as value` to bind the original
exception. A bare `raise` rethrows that same object.

In CPython and JavaScript spaces, put `except any` last. A typed handler
can match first. An `except*` handler needs an exception class to select
a subgroup, so it cannot use `any` (E2126).

In a JavaScript space, `except any as value` catches the original value JavaScript threw.
It may be an object, a number, `null` or `undefined`. A sole `except any` clause does no
conversion, even when the handler ignores the value. A preceding typed clause still tests the
Jac exception. If it misses, `except any` receives the original value. A bare `raise` inside
that handler throws the same value again.

A typed Jac handler receives a wrapper for a value thrown by JavaScript. The wrapper reads
the value's `message` or converts it to text when you first ask for the exception's message or
arguments. It keeps that result for later reads. This lets a context manager clean up and
propagate the original value without invoking its message getter. Engines with `Error.isError`
also classify a thrown proxy without asking it for its prototype.

<!-- example: node -->

```jac
with entry {
    try {
        raise 42 as any;
    } except any as value {
        print(value);  # 42
    }
}
```

```jac
def run(k: int) -> str {
    out: list[str] = [];
    try {
        out.append("try");
        if k == 1 {
            raise ValueError("bad");
        }
        if k == 2 {
            raise KeyError("key");
        }
    } except ValueError as e {
        out.append(f"except {e}");
    } else {
        out.append("else");
    } finally {
        out.append("finally");
    }
    return ",".join(out);
}

with entry {
    print(run(0));
    print(run(1));
    try {
        print(run(2));
    } except (KeyError, IndexError) as e {
        print("escaped:", repr(e));
    }
}
```

```output
try,else,finally
try,except bad,finally
escaped: KeyError('key')
```

The name a tuple of classes binds is of their nearest common base. A test that it is not one of
them narrows it to the other where the clause names two, so the other's members are there to
read: in `except (ValueError, OSError) as err`, the right of `isinstance(err, ValueError) or`
sees an `OSError`, with its `errno`. A clause that assigns the name is not narrowed.

```jac
def opened(path: str) -> str {
    try {
        if path == "" {
            raise ValueError("no path");
        }
        with open(path) as f {
            return f.read();
        }
    } except (ValueError, OSError) as err {
        if isinstance(err, ValueError) or err.errno == 2 {
            return "missing";
        }
        raise;
    }
}

with entry {
    print(opened(""), opened("/no/such/file"));
}
```

```output
missing missing
```

`finally` runs before a `return` from the `try` hands back its value:

```jac
def f -> int {
    try {
        return 1;
    } finally {
        print("finally runs");
    }
}

with entry {
    print(f());
}
```

```output
finally runs
1
```

- **Use `except Exception` for ordinary errors.**
  `except BaseException` also catches `SystemExit` and `KeyboardInterrupt`, which `Exception` does
  not.
- **Two clauses may bind the same fresh name to different classes.** Outside a cpython space,
  reusing a local as the `as` name is an error (E1453).
- **In a cpython space, a handler may rebind an existing variable.** The target can be a local
  or parameter, a module variable selected with `glob e;`, or an enclosing variable selected
  with `capture e;`. Its type must accept the exception. CPython clears the binding when the
  handler exits, even on a return or a raise, before an enclosing `finally` runs. Reading a
  cleared local raises `UnboundLocalError` until another assignment. A handler that never
  runs leaves the binding alone.
- **The class is checked**: one that is not an exception class is an error (E1206).
- `try ... awaiting { ... }`, which the grammar takes, is refused today (E5090).

### Exception groups in a cpython space

Use `except*` to handle the members of an exception group by type. CPython
passes each matching subgroup to its handler, keeping the nesting of the
original group. More than one handler can run. After the last handler,
CPython combines unhandled members with exceptions raised by the handlers
and propagates them.

<!-- example: cpython -->
```jac
def process(work: Callable) {
    try {
        work();
    } except* ValueError as invalid {
        print(invalid.exceptions);
    } except* TypeError as wrong_type {
        print(wrong_type.exceptions);
    }
}
```

Use either `except` or `except*` throughout one `try`. A `return`, `break` or
`continue` cannot leave an `except*` handler. A loop inside it can still
break or continue.

## `raise`

```ebnf
raise_stmt ::= "raise" expression? ("from" expression)? ";"
```

| Form | Meaning |
|---|---|
| `raise ValueError("msg");` | Raise an exception object. A class must be called: `raise ValueError;` is an error (E1090). |
| `raise;` | In an `except` clause, raise again the exception that clause is handling, even after a `try` inside the clause has handled another (E2125 outside a clause except in a cpython space) |
| `raise E("new") from e;` | Raise `E("new")`, recording `e` as its `__cause__` |
| `raise E("new") from None;` | Raise it with no cause |

In a cpython space, `raise;` uses the exception Python is handling when the statement
runs. A helper called from an `except` clause can re-raise that same exception. Calling
the helper with no active exception raises `RuntimeError`.

```jac
def again -> str {
    try {
        try {
            raise KeyError("k");
        } except KeyError {
            raise;
        }
    } except Exception as e {
        return f"{type(e).__name__}({e})";
    }
    return "";
}

with entry {
    print(again());
    try {
        try {
            raise KeyError("inner");
        } except KeyError as e {
            raise ValueError("outer") from e;
        }
    } except ValueError as e {
        print(e, "caused by", repr(e.__cause__));
    }
}
```

```output
KeyError('k')
outer caused by KeyError('inner')
```

An exception keeps its constructor's positional arguments as `e.args` (`()` for none), however
it is read: directly, through an `any`, or with `getattr`. `str(e)` is its one argument's text, or
the tuple of several; a `KeyError`'s one argument is shown as its `repr` (`str(KeyError("k"))` is
`'k'`, quotes included). A `*` spread is accepted in an exception's construction,
`ValueError(*parts)`, whatever the list's items are typed, as an exception class called through an
`any` is.

`e.add_note(text)` adds a line to what the exception says, as Python's does:

- **The notes are `e.__notes__`**, a `list[str]` in the order they were added. It exists once a
  note is: before the first, reading it raises `AttributeError` and `hasattr(e, "__notes__")` is
  `False`.
- **A note is a `str`.** Any other value raises `TypeError: add_note() argument must be str, not
  int`.
- **A traceback shows the notes**, each on a line of its own after the exception's message.

```jac
def checked(n: int) -> int {
    try {
        if n < 0 {
            raise ValueError(f"negative: {n}");
        }
        return n;
    } except ValueError as e {
        e.add_note(f"while checking item {n}");
        raise;
    }
}

with entry {
    e = KeyError("k");
    print(hasattr(e, "__notes__"));
    e.add_note("first");
    e.add_note("second");
    print(e.__notes__);
    try {
        e.add_note(3 as any);
    } except TypeError as t {
        print("TypeError:", t);
    }
    try {
        checked(-2);
    } except ValueError as v {
        print(v, v.__notes__);
    }
}
```

```output
False
['first', 'second']
TypeError: add_note() argument must be str, not int
negative: -2 ['while checking item -2']
```

Uncaught, `checked(-2)`'s traceback ends with the note under the message:

```text
ValueError: negative: -2
while checking item -2
```

## Defining exception classes

An exception class is an `obj` that derives from `Exception` or one of its subclasses. It is an
archetype like any other: it may have fields, methods, an `init` and a `__str__`.

- A class with no fields and no `init` takes any positional arguments, which become its `args`:
  `AppError("plain", 2).args` is `('plain', 2)`.
- A class with fields binds its arguments to them as any `obj` does, by keyword or by position,
  and keeps the positional ones as `args` too: for `obj Fielded(Exception) { has code: int = 0; }`,
  `Fielded(5).code` is `5` and `Fielded(5).args` is `(5,)`. Or write an `init` that sets the
  fields and passes the message on with `super.init(msg)`.
- `str(e)` is the class's own `__str__` when it has one, however `e` is typed (an `OSError`
  variable holding a subclass included). A class that defines only `__repr__` still prints its
  message.
- `except AppError` catches every subclass of `AppError`.

```jac
obj AppError(Exception) {}

obj HttpError(AppError) {
    has status: int,
        reason: str = "";

    def __str__ -> str {
        return f"{self.status} {self.reason}";
    }
}

obj Coded(AppError) {
    has code: int = 0;

    def init(msg: str, code: int) {
        super.init(msg);
        self.code = code;
    }
}

with entry {
    try {
        raise HttpError(status=404, reason="not found");
    } except AppError as e {
        print("caught:", e, type(e).__name__);
    }
    try {
        raise Coded("bad thing", 7);
    } except AppError as e {
        print(e, e.args);
    }
    parts = ["disk", "full"];
    print(AppError(*parts).args, ValueError(*parts));
}
```

```output
caught: 404 not found HttpError
bad thing ('bad thing',)
('disk', 'full') ('disk', 'full')
```

Construction, `init` and `super` are in [Archetypes](archetypes.md) and [Methods](methods.md).
`ExceptionGroup("several", [a, b])` prints as `several (2 sub-exceptions)`; the builtin classes
are listed in [Builtin exceptions](../library/exceptions.md) (`neojac docs builtin exceptions`).

## `assert`

```ebnf
assert_stmt ::= "comptime"? "assert" expression ("," expression)? ";"
```

`assert cond;` raises `AssertionError` when `cond` is false. `assert cond, msg;` gives the error
`msg` as its argument; `msg` is evaluated only when the assertion fails. The message is a str: a
tuple or a number there is refused (E1001), so write an f-string, `assert n == 1, f"{path}: {n}";`.
In a `test` block, a failed `assert` fails the test; see [Tests](tests.md). `comptime assert` is
checked while the program compiles; see `neojac docs comptime`.

```jac
with entry {
    x = 3;
    assert x > 0, "positive";
    try {
        assert x < 0, f"x is {x}";
    } except AssertionError as e {
        print("AssertionError:", e);
    }
}
```

```output
AssertionError: x is 3
```

## An exception nothing catches

When an exception leaves the program's entry code, the program prints a traceback on its standard
error and exits with status 1. The traceback lists the calls the exception passed through, the
outermost first, by file, line and function, and ends with the exception's class and message:

- Each frame appears once, at the line of the call or statement the exception left it from. A
  `try` whose handlers did not match adds nothing but that frame's line.
- Under each frame is its source line, as CPython shows it, when the program can read the file
  from where it runs; a program run elsewhere shows the frames alone.
- Module code is named `<module>`. The runtime's own frames are left out.
- An exception raised `from` another is shown after the one it was raised from, with Python's
  line between them ("The above exception was the direct cause of the following exception:").

```jac
def inner(n: int) -> int {
    if n > 1 {
        raise ValueError(f"too big: {n}");
    }
    return n;
}

def middle(n: int) -> int {
    try {
        x = inner(n);
    } except KeyError {
        x = 0;
    }
    return x;
}

def outer(n: int) -> int {
    return middle(n) + 1;
}

with entry {
    print(outer(5));
}
```

```text
Traceback (most recent call last):
  File "main.jac", line 22, in <module>
    print(outer(5));
  File "main.jac", line 18, in outer
    return middle(n) + 1;
  File "main.jac", line 10, in middle
    x = inner(n);
  File "main.jac", line 3, in inner
    raise ValueError(f"too big: {n}");
ValueError: too big: 5
```

`SystemExit` is the exception: an uncaught `SystemExit(n)`, which `sys.exit(n)` raises, ends the
program with status `n` and prints nothing.

## What is rejected

| Code | Condition |
|---|---|
| E1090 | `raise` of something that is not an exception object (`raise 5;`, `raise ValueError;`) |
| E1206 | `except` naming something that is not an exception class |
| E1161 | `from` with something that is neither an exception nor `None` |
| E0150 | `raise from e;` with nothing to raise |
| E2125 | A bare `raise;` outside an `except` clause on a host other than cpython |
| E1453 | `except ... as name` where `name` is already a local outside a cpython space |
| E5090 | `try ... awaiting` |

```jac
# expect: E1090, E1206, E2125
obj NotAnError {}

with entry {
    try {
        raise 5;
    } except NotAnError {
        print(1);
    }
    raise;
}
```

```jac
# expect: E1161, E1453
with entry {
    e = 1;
    try {
        raise ValueError("x") from 5;
    } except ValueError as e {
        print(e);
    }
}
```

## Differences from Python

- Write `except any` in a CPython space for Python’s bare `except:`.
- `raise ValueError` without a call is refused; write `raise ValueError()`.
- Outside a cpython space, `except ... as e` cannot reuse the name of a local.
- An uncaught exception's traceback leaves out the runtime's own frames, and shows a source line
  only where the program can read its file from where it runs. An exception raised while another
  was being handled, with no `from`, is shown alone: Python would show the one being handled first
  ("During handling of the above exception, another exception occurred:").
