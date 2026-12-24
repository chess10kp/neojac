---
description: Components in a browser or hermes space - JSX in Jac, props as keyword arguments, state with has, derived values, effects, refs, hooks, and the rules that keep a component's meaning the same under every UI library; and JSX in a native space, which can build HTML or call typed factories.
keywords: component, components, jsx, JSX, JsxElement, Ref, state, effect, effects, hook, props, children, key, new, Markup
grammar: jsx_element, jsx_children, jsx_child, jsx_tag_name, jsx_attributes
---
# Components and JSX

A component is a function that returns a `JsxElement` and accepts its parameters by name.
It computes what part of a page shows from its parameters (its **props**) and its own **state**.
Components are written in the modules of a
`browser` or `hermes` space, and of a module no space holds that such a space imports
([the archwire](archwire.md)).

The language says what a component means; a space's **`ui` plugin** says which library it becomes
(React by default in a browser, React Native on hermes;
[UI plugins and bundlers](ui-bindings.md), `neojac docs apps/ui-bindings`). The same component
means the same under each.

A native space produces [HTML by default](#jsx-in-a-native-space-markup). Select a
[native UI plugin](ui-bindings.md#native-jsx-factories) to make JSX call typed Jac
functions instead. In a cpython space JSX is refused (E5090).

## A component

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def Counter(step: int = 1, label: str = "count") -> JsxElement {
    has count: int = 0;

    doubled = count * 2;

    can with [count] entry {
        document.title = f"{label}: {count}";
    }

    return <button onClick={lambda { count = count + step; }}>{label}: {count} (doubled {doubled})
    </button>;
}
```

`<Counter step={5} />` shows a button reading `count: 0 (doubled 0)`; each click adds 5 to
`count`, the text follows, and the page's title says the count.

- `has count: int = 0;` is state: a value the component keeps between the times it is shown.
- `doubled` is derived from it, and stays current.
- `can with [count] entry` is an effect: code that runs after the component has shown, and again
  whenever `count` changes.
- The `return` is what it shows.

A component that sometimes shows nothing returns `JsxElement | None`, and `None` where it shows
nothing, as a React component returns `null`. One that reaches its end without a `return` gives
`None` too.

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def Hint(text: str) -> JsxElement | None {
    if text == "" {
        return None;
    }
    return <i>{text}</i>;
}
```

`<Hint text="" />` shows nothing, and `<Hint text="!" />` an italic `!`. Under a fine-grained
`ui` plugin, which takes no `return` before the end (below), write it as one expression:
`return <i>{text}</i> if text != "" else None;`.

## Helpers that return JSX

A function with a positional-only parameter or a positional rest parameter takes
ordinary arguments even when it returns a `JsxElement`. Use `/` after the
positional parameters of a helper you call inside a JSX expression.

<!-- example: not checked: a helper in a browser space with JSX -->
```jac
def label(active: bool, /) -> JsxElement {
    if active {
        return <b>Active</b>;
    }
    return <i>Off</i>;
}

def Status(active: bool) -> JsxElement {
    return <div>{label(active)}</div>;
}
```

Here `<Status active={True} />` gives `Status` the named prop `active`, and
`label(active)` passes its value directly.

## JSX

```ebnf
jsx_element ::=
    "<>" jsx_children "</>"
    | JSX_OPEN ("@" ("{" expression "}" | JSX_NAME ("." JSX_NAME)*) | jsx_tag_name) jsx_attributes ("/>" | JSX_TAG_END jsx_children "</" ("@" ("{" expression "}" | jsx_tag_name) | jsx_tag_name) JSX_TAG_END)

jsx_children ::= (jsx_child | JSX_TEXT)*

jsx_tag_name ::= JSX_NAME ("." JSX_NAME)*

jsx_attributes ::= (JSX_NAME ("=" ("{" expression "}" | STRING)?)? | "{" ("**" | "...")? expression "}")*

jsx_child ::=
    JSX_TEXT
    | JSX_COMMENT
    | "{" (stmts "}" | expression (";" stmts "}" | "}"))
    | jsx_element
```

A JSX element is an expression of type `JsxElement`, written wherever an expression may be.

| Form | Means |
|---|---|
| `<p>text</p>`, `<input />` | An element of the host, by a lowercase name |
| `<Counter step={5} />` | A component: a function in scope, by its name |
| `<@Tag label="x" />`, `<@{expr}>...</@{expr}>` | An element whose tag is a value: a component held in a variable, or a host element's name as a `str` (`tag = "em"; <@tag>text</@tag>`). It may stand wherever an element may, as a child too |
| `<>...</>` | A fragment: its children, with no element around them |
| `name="text"` | An attribute whose value is a string |
| `name={expr}` | An attribute whose value is an expression |
| `name` alone | The attribute `True` (`<input readOnly />`) |
| `{name}` | Short for `name={name}` |
| `{...props}` | Every entry of a dict as an attribute (`{**props}` is the same; `neojac fmt` writes `...`) |
| `{expr}` as a child | The value: text, a number, an element, a list of elements, or `None` for nothing |
| `{#* note *#}` as a child | A comment, which shows nothing |
| Text as a child | JSX's text: each line trimmed, the empty ones dropped and the rest joined by one space; a character reference is the character it names (`Tom &amp; Jerry` shows `Tom & Jerry`), and a `>` is text |
| `{for ... { ... }}` as a child | A block of statements: each element written as a statement in it is a child, in order |

The compiler lowers JSX itself, as the space's `ui` plugin says ([UI plugins and
bundlers](ui-bindings.md#a-projects-own-ui-plugin)): under React and Preact an element is a call
of the library's `jsx` (`<b key={k}>hi</b>` is `jsx("b", { children: "hi" }, k)`), its text a
string as the rules above make it, and no bundler or TypeScript step reads JSX. Under Solid, the
compiler writes JSX for Solid's own compiler, each text as a string. Under `dom`, the compiler
makes each element with the DOM's own calls, and keeps current only the parts whose code reads
state ([UI plugins and bundlers](ui-bindings.md#dom)). Attribute names are passed to the library
as written: under React, `className`, `onClick`, `readOnly`; under `dom`, HTML's, `class`,
`onClick`, `readonly`, and React's `className`, `htmlFor` and `onDoubleClick` are refused (E5273).

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def Badge(label: str, tone: str = "info") -> JsxElement {
    return <span className={"badge " + tone}>{label}</span>;
}

def Panel(title: str, children: any) -> JsxElement {
    return <section><h2>{title}</h2>{children}</section>;
}

def:pub page -> JsxPage {
    items = ["a", "b", "c"];
    label = "shorthand";
    extra = {"tone": "warn"};
    return <>
        <Panel title="forms">
            {#* a comment, which renders nothing *#}
            <Badge label="plain" />
            <Badge {label} />
            <Badge label="spread" {...extra} />
            <input disabled />
        </Panel>
        <ul>{[<li key={x}>{x}</li> for x in items]}</ul>
        <ol>
            {
                for x in items {
                    if x != "b" {
                        <li key={x}>{x}</li>
                    }
                }
            }
        </ol>
        {<b>yes</b> if len(items) > 2 else <i>no</i>}
    </>;
}
```

renders:

```html
<section><h2>forms</h2><span class="badge info">plain</span><span class="badge info">shorthand</span><span class="badge warn">spread</span><input disabled=""></section><ul><li>a</li><li>b</li><li>c</li></ul><ol><li>a</li><li>c</li></ol><b>yes</b>
```

### Props

A component's parameters are its props, and its attributes are passed as keyword arguments, so a
tag is checked as a call is:

| Mistake | Code |
|---|---|
| `<Badge label={3} />` with `label: str` | E1053 (`Badge()'s parameter 'label' expects str, found int`) |
| `<Badge name="x" />` | E1052 (`Badge() takes no keyword argument 'name'`) |
| `<Badge />` | E1050 (`Badge() is missing 1 required keyword argument: 'label'`) |
| `<Row onPick={save} />`, `save` an `async def`, with `onPick: Callable[[int], None]` | E1053 (`Row()'s parameter 'onPick' expects Callable[[int], None], found Callable[[int], Coroutine[any, any, None]]`): a function that makes a coroutine is not one that gives nothing, whose caller would drop the coroutine |

What is written between a component's tags is its `children` parameter.

Props keep their Jac types: a `dict` passed as a prop is a `dict` in the component, since
between Jac and Jac nothing is handed over. A component an npm package gives is JavaScript's, and
its props are handed to it as an argument is, a `dict` as a plain object
([JavaScript in a browser space](browser-js.md#what-is-handed-to-the-browser)). A function passed as a prop is one JavaScript can call too (a library that
calls what it finds on an element calls it), and an `async` one passed where
`Callable[[str], Coroutine[any, any, None]]` is declared runs its coroutine when called.

A `**` parameter collects the props no other parameter takes, as a dict, and `{...rest}` spreads
it on to an element:

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def Row(label: str, **rest: any) -> JsxElement {
    return <li {...rest}>{label}</li>;
}

def:pub page -> JsxPage {
    return <ul><Row label="first" className="pick" title="the first row" /></ul>;
}
```

renders `<ul><li class="pick" title="the first row">first</li></ul>`.

### Lists and keys

A list of elements is shown in order. Give each a `key` that names its row
(`<li key={x}>`), so that the library keeps each row's state with its row when the list changes.
`key` is the language's and never a prop or an attribute of the element: a rerender library is
given it, and a fine-grained one, whose keyed list keeps each row by the item it shows, is not
([UI plugins and bundlers](ui-bindings.md#what-each-model-does-with-a-component)).

## State

`has` in a function's body declares state:

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def:pub page -> JsxPage {
    has items: list[str] = [];

    return <div>
        <button onClick={lambda { items = items + ["x" + str(len(items))]; }}>add</button>
        <ul>{[<li key={x}>{x}</li> for x in items]}</ul>
    </div>;
}
```

- **Its initial value** is evaluated the first time the component is shown.
- **Assigning it** (`items = ...`) changes it, and the component shows the new value.
- **A read after an assignment gives what was assigned**, in the function or the entry effect
  that assigned it and in whatever runs after it, before the component has shown again too:
  after `count = count + 1;` a handler's `print(count);` prints the new count,
  `ok = await signed_in(); if ok { ... }` tests what was awaited, and
  `for x in picked { items = items + [x]; }` adds every `x`.
- **Changing it in place** (`items.append(x)`, `d[k] = v`, `obj.field = v`) is E1217: nothing sees
  such a change. Assign a new value instead: `items = items + [x]`.
- **It belongs at the top of the body.** `has` inside an `if`, a loop or another block is E1215.
- A function made in the component (a `lambda`, or a `def` in its body or in one of its effects)
  sees the state as it is when it reads it, whenever it is called: what the component last
  showed, or what has been assigned since. That holds for an event handler (`lambda { ... }`, or
  a function of the component passed as `onClick={f}`), and for a callback an effect handed to a
  timer long before. An `async def` in the component may be a handler; what it assigns after an
  `await` is shown when it assigns it, and what it reads after one is the state as it is then.

## Derived values

A local computed from state or props, `doubled = count * 2;`, stays current: it is the value for
the state the component shows. A component's body is setup and derivations; it cannot depend on
how many times it runs. So the only statements its body may hold are:

- `has`, effects (`can with ...`) and a final `return`;
- assignments;
- calls of hooks (below), and calls of functions of the packages its `ui` plugin owns.

A ported method call such as `js_method(React, "useEffect", run, deps)` counts as setup
when `React` names an import from a package the plugin owns. The method name must be a
string literal. Aliasing the import keeps this behavior. A parameter with the same name
is a different binding.

Other statements, such as `print("rendering");`, belong in an effect (E1216).

A function that assigns state and then reads a local derived from it does not read the same
value under every `ui` plugin: under a rerender plugin the local is still the one for the state
the component last showed, and under a fine-grained one it is the one for the state as it is.
After `count = count + 1;` in a function, write `count * 2`, not `doubled`.

## Effects

An ability in a component's body is an effect: code that runs after the component has shown, never
while it is being worked out.

| Form | Runs |
|---|---|
| `can with entry { ... }` | Once, after the component is first shown |
| `can with [a, b] entry { ... }` | After it is first shown, and after each time `a` or `b` changes |
| `can with exit { ... }` | When the component is removed |
| `can with [a] exit { ... }` | Before the `[a]` entry runs again, and when the component is removed |
| `async can with entry { ... }` | As `can with entry`, its body a coroutine that may `await` |

The list says what the effect depends on, and must name every piece of state the effect's body
reads: an effect reading state its list leaves out is E1225. A function the effect makes
(a timer's callback) is not its body: it reads the state as it is when it is called, and
what it reads is not listed.

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def Watch(n: int) -> JsxElement {
    can with [n] entry {
        print("start", n);
    }

    can with [n] exit {
        print("stop", n);
    }

    return <p>watching {n}</p>;
}
```

Shown with `n` 0, then changed to 1, then removed, it prints (to the browser's console):

```text
start 0
stop 0
start 1
stop 1
```

An exit sees what its list names as it was when its entry last ran, and any other state as it is
when the exit runs: `can with exit { save(draft); }` saves the draft as it is when the component
is removed.

An entry effect's own body reads the state as it is at each read: the state the component showed
when the effect ran, what the effect has assigned since, and after an `await` whatever the state
is by then. A function the effect makes is called later, and reads the state as it is then, so a
timer started once counts on, under every `ui` plugin:

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def Clock -> JsxElement {
    has ticks: int = 0;
    has timer: Ref[any] = Ref(None);

    can with entry {
        timer.current = setInterval(lambda { ticks = ticks + 1; }, 100);
    }

    can with exit {
        clearInterval(timer.current);
    }

    return <p>ticks {ticks}</p>;
}
```

## Refs

A `Ref[T]` holds a value across the times a component is shown without being state: changing
`.current` shows nothing new. Declare it with `has`:

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
def:pub page -> JsxPage {
    has count: int = 0;
    has runs: Ref[int] = Ref(0);

    can with [count] entry {
        runs.current = runs.current + 1;
        print("count is", count, "effect runs", runs.current);
    }

    return <button onClick={lambda { count = count + 1; }}>{count}</button>;
}
```

`current` is a `T | None`: `runs.current = "x";` is E1001 for a `Ref[int]`, and a `Ref()` made
with no value holds `None` until one is set, as a ref an element fills does
(`has box: Ref[HTMLDivElement] = Ref();`, `<div ref={box}>`). A `Ref[any]` holds anything.

## Hooks

A function that holds state (`has`) and does not return a `JsxElement` is a **hook**: state a
component borrows. It returns a typed object built with keywords, whose fields stay current where
the component reads them:

<!-- example: not checked: a component is a module of a browser space, with JSX -->
```jac
obj Tally {
    has total: int,
        bump: Callable[[int], None];
}

def use_tally(start: int) -> Tally {
    has total: int = start;

    return Tally(total=total, bump=lambda (n: int) { total = total + n; });
}

def:pub page -> JsxPage {
    tally = use_tally(10);

    return <button onClick={lambda { tally.bump(5) }}>tally {tally.total}</button>;
}
```

The button reads `tally 10`, then `tally 15` after a click. A hook is called in a component's body,
as an assignment or a statement of its own.

## Forms and events

A form's fields are state that each field shows and its event handler assigns: `value={title}`
with `onInput={lambda (e: any) { title = e.target.value; }}`, and `onSubmit` with
`e.preventDefault()`. [Forms and events](components-forms.md) (`neojac docs form`) has a complete
form, the event's type, and handlers that await the server.

## Calling JavaScript

The host's globals are typed from its declarations: `document`, `window`, `setTimeout`,
`console`. A name that is neither the program's nor a declared global (`windw.alert(n)`) is W2001,
reported as an error ([Pages](pages.md#npm-packages-and-style-sheets)). `new(cls, *args)` is JavaScript's `new`: `new(Date, 86400000).toISOString()` gives
`"1970-01-02T00:00:00.000Z"`. An npm package's functions are imported by its name in a string
([Pages](pages.md#npm-packages-and-style-sheets)).

[JavaScript in a browser space](browser-js.md) (`neojac docs apps/browser-js`) is the browser
from a module: what a `dict` becomes where it is handed over, `window`, `math`, promises and
`asyncio`, a frame loop and listeners.

`print` writes to the browser's console.

## Rules a ui plugin adds

A fine-grained `ui` plugin (Solid, `dom`) runs a component's body once and updates only what
changed, so under such a `ui` plugin a body must also say outright which locals follow state:

| Under a fine-grained `ui` plugin | Code |
|---|---|
| A `return` before the end of the body, or inside a block | E1222 |
| A block (an `if`, a loop) that reads state or props | E1222 |
| A local that follows state assigned more than once, or a prop assigned | E1224 |
| A hook whose last statement is not `return T(field=..., ...)` | E1223 |

Write such code as one expression instead: `return <p>big</p> if count > 3 else <p>{count}</p>;`.
Code that keeps these rules runs the same under every `ui` plugin.

React Native has no lowercase elements and shows no bare text in a `View`:

| Under `react_native` | Code |
|---|---|
| `<div>` or another lowercase tag | E1221 |
| Text directly inside `<View>`, `<ScrollView>` or `<Pressable>` | E1220: put it in a `<Text>` |

Under the `none` plugin, `has` and effects in a function are E1218: the library's own functions
are used instead ([UI plugins and bundlers](ui-bindings.md)).

## What is rejected

Each of these is reported by `neojac check --space <space>` and by the build, with its file and
line:

```text
pages/index.jac:4:38: error[E1217]: 'items' is state, and append changes it in place without anyone seeing: assign a new value
```

| Code | Cause |
|---|---|
| E1215 | `has` inside a block of a function |
| E1216 | A statement in a component's body other than setup and derivations |
| E1217 | State changed in place |
| E1218 | `has` or an effect under the `none` plugin |
| E1220 | Text directly in an element that shows none (React Native) |
| E1221 | A lowercase tag under a `ui` plugin with none (React Native) |
| E1222 | A `return` before the end, or a block reading state, under a fine-grained `ui` plugin |
| E1223 | A hook not returning a typed object built with keywords, under a fine-grained `ui` plugin |
| E1224 | A local following state assigned twice, or a prop assigned, under a fine-grained `ui` plugin |
| E1225 | An effect reading state its list does not name |
| E1050, E1052, E1053 | A component's tag missing a prop, with an unknown one, or with one of the wrong type |
| E2018 | `JsxElement` in a native space without a binding that supplies it |

## JSX in a native space: Markup

In an unbound `native` space, and in a program with no archwire, a JSX element is a `Markup`: HTML text,
made once, as the element is evaluated. A function that returns one is a page or a part of one,
and a server sends it as it is ([A path of its own](server.md#a-path-of-its-own-restspec)).
`Markup` and `unsafe_html` are known there without an import.

```jac
def Card(title: str, children: Markup | None = None) -> Markup {
    return <section class="card"><h2>{title}</h2>{children}</section>;
}

with entry {
    name = "Tom & <Jerry>";
    page = <html lang="en">
        <body><Card title={name}><p>Hi {name}</p><br /></Card>{[<i>{n}</i> for n in [1, 2]]}</body>
    </html>;
    print(page);
}
```

```output
<!doctype html><html lang="en"><body><section class="card"><h2>Tom &amp; &lt;Jerry&gt;</h2><p>Hi Tom &amp; &lt;Jerry&gt;</p><br></section><i>1</i><i>2</i></body></html>
```

| Written | Is written as |
|---|---|
| Text as a child | JSX's text, as in a UI space (each line trimmed, the empty ones dropped, the rest joined by a space, character references decoded), with `&`, `<` and `>` escaped |
| `{s}`, a `str` | `s`, with `&`, `<` and `>` escaped |
| `{m}`, a `Markup` | `m`, as it is |
| `{None}`, `{True}`, `{False}` | Nothing |
| `{n}`, an `int` or a `float` | Its digits |
| `{items}`, a `list` | Each item, by these rules |
| `name="text"`, `name={s}` | `name="text"`, with `&`, `<`, `>`, `"` and `'` escaped. A string attribute is a Jac string: a character reference in it is not decoded |
| `name` alone, `name={True}` | The bare attribute, `name` |
| `name={False}`, `name={None}` | No attribute |
| `name={n}`, a number | `name="n"` |
| `{...d}`, a `dict[str, ...]` | Each entry as an attribute, by these rules. Each name is checked as it is written: an empty one, or one holding whitespace, a control character, `"`, `'`, `<`, `>`, `/` or `=`, raises `ValueError` |
| `<Card title="x">...</Card>` | The call `Card(title="x", children=...)`, its children one `Markup`; with none, no `children` argument |
| `<br />`, `<img ...>`: HTML's void elements (`area`, `base`, `br`, `col`, `embed`, `hr`, `img`, `input`, `link`, `meta`, `source`, `track`, `wbr`) | No end tag |
| Any other element | An end tag, written `<path />` or not: a standalone SVG is well-formed XML |
| `<script>`, `<style>` | Their children unescaped. One that holds `</script` (`</style`), in any case, raises `ValueError` |
| `<html>` | `<!doctype html>`, then the element |
| `<>...</>` | Its children |

`str(m)` is the HTML, as `m.text` is, and an f-string or `print` writes it.
`unsafe_html(text)` is a `Markup` of HTML already made, written unescaped: the one way to put text
into markup as it is. Use it only on HTML the program controls.

What a value is decides how it is written, by its type as the program compiles: a child or an
attribute of a type markup has no form for (a `dict`, a function, an object other than a `Markup`)
is E1053, and a value typed `any` that turns out to be one raises `TypeError` as it is written.

Markup is text, so what a component of a UI space does as it lives is not in it: an event
handler (`onClick`), `ref` and `key` are E1644, on an element and on a component; children of a
void element are E1645; `has` and effects in a function are E5090, as in any native function. A
tag that is a value (`<@{tag}>`) and a block of statements among the children (`{for ...}`) are
refused (E5090): a list comprehension makes a list of children.

## Where it differs from React

- In React a component calls `useState`, `useEffect` and `useRef`; here it writes `has`,
  `can with [deps] entry` and `has r: Ref[T]`, and the space's `ui` plugin chooses the functions. The same
  source runs under Solid, where the body runs once.
- A state change is an assignment, never a setter call, and changing state in place is a compile
  error rather than a change nothing shows.
- An effect's dependency list is checked against what its body reads (E1225).
