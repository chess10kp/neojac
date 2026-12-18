---
description: Declaring a function, method, ability or accessor without a body and giving the body in an impl block, in the same module or in an impl annex file; an impl whose body is the target's instructions, an asm body, one for each calling convention; what an asm body chooses and repeats as the program compiles; and asm templates, instructions with a name that an asm body expands.
keywords: impl, impl block, .impl.jac, declaration, forward declaration, asm, asm body, assembly, instructions, calling convention, sysv, win64, aapcs, asm template, masked, zeroed, broadcast
grammar: impl_def, conformance_list, conformed_builtin, impl_target_name, asm_block, asm_stmt, asm_if, asm_elif, asm_else, asm_for, asm_use, asm_operand, asm_template
---
# Impl blocks

A function or method may be declared without a body, as its signature and
a `;`. An `impl` block then gives the body, in the same module or in an
annex file beside it. A module written this way reads as an interface: the
declarations and their docstrings in one file, the code in another.

## Syntax

```ebnf
impl_def ::= decorators "impl" (conformed_builtin | impl_target_name ("." impl_target_name)*) ("[" type_params "]")? (func_signature | "(" conformance_list? ")" | event_sig)? ("asm" NAME asm_block | "{" ((NAME (":" pipe)? ("=" expression)? ",")* "}" | block_rest) | "by" expression ";")

conformance_list ::= atomic_chain ("," atomic_chain)* ","?

conformed_builtin ::=
    "f64"
    | "f32"
    | "u128"
    | "i128"
    | "usize"
    | "isize"
    | "u64"
    | "i64"
    | "u32"
    | "i32"
    | "u16"
    | "i16"
    | "u8"
    | "i8"
    | "bytes"
    | "bool"
    | "str"
    | "int"
    | "float"

impl_target_name ::=
    PRIVATE_NAME
    | NAME
    | "init"
    | "postinit"
    | "entry"
    | "exit"
    | "default"
    | "getter"
    | "setter"
    | "deleter"
    | "return"
```

`impl_target_name` is a name, or one of the listed keywords where it names
part of a declaration (`init`, `getter`). The same names are the path of a
[`sem`](by-and-sem.md) declaration. `conformed_builtin` is a builtin value
type an impl conforms to an interface, `impl int(Shown) { ... }`.

The forms neojac compiles:

| Declaration | Its impl |
|---|---|
| `def area(unit: str) -> float;` at module level | `impl area(unit: str) -> float { ... }` |
| `def area -> float;` in archetype `Circle` | `impl Circle.area -> float { ... }` |
| `def init(r: float);`, `def postinit;` in `Circle` | `impl Circle.init(r: float) { ... }`, `impl Circle.postinit { ... }` |
| `static def unit -> Circle;` in `Circle` | `impl Circle.unit -> Circle { ... }` |
| `can tally with Room entry;` in walker `Count` | `impl Count.tally with Room entry { ... }` |
| `getter;` or `setter(v: float);` in property `diameter` of `Circle` | `impl Circle.diameter.getter { ... }`, `impl Circle.diameter.setter(v: float) { ... }` |

An impl with a base list, `impl Meters(Shown) { ... }`, conforms a type to an
interface: see [Interfaces](interfaces.md#conforming-apart-from-the-type). Its
body holds the methods and compile-time members the interface requires. Of a
generic type, the brackets restate its type parameters only to bound them,
`impl Duo[T: Shown](Shown) { ... }` (see
[Generic types](interfaces.md#generic-types)). An
impl whose parentheses hold bare names reads as one of a function where its
target is a function whose parameters have no types, as a `cpython` space
allows (`def twice(n);` and `impl twice(n) { ... }`), and as a conformance
where its target is a type.

The other forms the grammar has are refused for now with E5090: an impl of
an enum's members (`impl Color { RED = 1, }`), a target of more than three
names, and an impl with a `by` body. An archetype cannot be declared without
a body (`obj A;` is E5090), so there is no impl of a whole archetype.

## Declaring and implementing

```jac
obj Stack {
    has items: list[int] = [];

    """Put `x` on top."""
    def push(x: int);

    """Take the top item off."""
    def pop -> int;

    def peek(fallback: int = -1) -> int;
}

def filled(*xs: int) -> Stack;

impl Stack.push(x: int) {
    self.items.append(x);
}

impl Stack.pop -> int {
    return self.items.pop();
}

impl Stack.peek(fallback: int = -1) -> int {
    return self.items[-1] if self.items else fallback;
}

impl filled(*xs: int) -> Stack {
    s = Stack();
    for x in xs {
        s.push(x);
    }
    return s;
}

with entry {
    s = filled(1, 2, 3);
    print(s.pop(), s.peek(), Stack().peek(), s);
}
```

```output
3 2 -1 Stack(items=[1, 2])
```

- **The declaration is the signature.** Callers, the type checker and
  documentation read it. Docstrings, decorators and access tags go on the
  declaration.
- **The impl is the body.** Inside a method's impl, `self` is the instance,
  exactly as in a body written inline.
- **A declaration has exactly one body.** A declaration that no impl
  completes is E2087, an impl for a declaration that already has an inline
  body is E2016, and a second impl is E2017.
- **An impl names a declaration that exists.** Otherwise it is E2009. An
  impl cannot add a method to an archetype.
- **The impl's body reads the names of the module it is written in.** An
  impl may give the body of a function or a method that another module
  declares, where its own module names the declaration (by an import, or
  by a wire in a project): its body sees its own module's globals,
  functions, classes, imports and wires, as any code written there does.
  The declaration gives it its signature and its `self`, and nothing of
  the declaring module's scope: a name both modules have is the impl's
  module's, and a name only the declaring module has is unknown in the
  body until an import or a wire brings it (E2346 where a wire would).

## What an impl restates

An impl restates its declaration's signature, and the two must agree
exactly. Any difference is an error (W3010) that says what differs:

| The impl must have | W3010 says |
|---|---|
| The same parameter names, in the same order, with the same `*` and `**` | `its parameters are (k), the declaration's (factor)` |
| The same `/` and bare `*` markers | `it places '/' or '*' differently` |
| The same type for each parameter | `its parameter 'unit' has another type` |
| The same default for each parameter | `its parameter 'step' has another default` |
| The same return type | `its return type differs` |
| The same type parameters | `its type parameters differ` |
| For an ability, the same event | `its event differs` |

An impl with no signature at all is accepted only for a declaration with no
parameters and no return type. A property accessor's impl has the
accessor's own signature (`setter(v: float)`), which names the setter's
parameter.

```jac
# expect: W3010 x3
obj Shape {
    def scale(factor: int) -> int;
    def grow(step: int = 1) -> int;
    def name -> str;
}

impl Shape.scale(k: int) -> int {
    return k;
}

impl Shape.grow(step: int = 2) -> int {
    return step;
}

impl Shape.name {
    return "shape";
}
```

## Inline assembly

Inside a native function, an `asm` statement runs instructions at that point and
then continues with the next statement. The compiler checks each instruction
with the target assembler. A block can be empty.

The [statement grammar](lexical-structure.md) uses `"asm" asm_block`. The compiler
checks the restrictions on inline instructions after parsing the block.

```jac
def wait_step {
    asm {
        nop;
    }
}
```

The compiler treats the block as a side effect that may read or change memory.
An empty `asm {}` is a compiler memory barrier. It emits no processor fence.
Use [atomic operations](numbers-atomics.md) for synchronization between threads.

A block may use one explicit memory operand. Put a pointer expression in
brackets. Jac evaluates it once before the block and passes the pointer in a
register. For example, on x86-64 this reads the x87 control word.

```jac
def control_word -> u16 {
    cw: u16 = 0;
    asm {
        fnstcw [addressof(cw)];
    }
    return cw;
}
```

Choose an instruction whose access fits the pointed-to storage. Width qualifiers,
address updates and explicit register operands belong in asm bodies. You must
preserve the surrounding code's registers and stack and allow control to fall
through. The block declares a memory clobber and the target's implicit condition
clobbers. Use a target guard for instructions specific to one processor.
For a function that manages its own calling convention and return, see
[asm bodies](#asm-bodies).

## Asm bodies

An impl whose signature is followed by `asm` and a calling convention has a body of the
target's instructions in place of statements. The function is declared, called and checked as
any other; only its body is written for the processor.

```ebnf
asm_block ::= "{" asm_stmt* "}"

asm_stmt ::=
    NAME ":"
    | asm_if
    | asm_for
    | asm_use
    | any_word ("." any_word)* (asm_operand ("," asm_operand)*)? ";"

asm_if ::= "comptime" "if" expression asm_block (asm_elif | asm_else)?

asm_elif ::= "elif" expression asm_block (asm_elif | asm_else)?

asm_else ::= "else" asm_block

asm_for ::= "comptime" "for" atomic_chain "in" expression asm_block

asm_use ::= NAME "(" (asm_operand ("," asm_operand)*)? ")" ";"

asm_operand ::= ("int" | "float" | "i8" | "u8" | "i16" | "u16" | "i32" | "u32" | "i64" | "u64" | "i128" | "u128" | "f16" | "f32" | "f64" | "simd" "[" ("int" | "float" | "i8" | "u8" | "i16" | "u16" | "i32" | "u32" | "i64" | "u64" | "i128" | "u128" | "f16" | "f32" | "f64") "," INT "]")? ("[" expression (("+=" | "-=") expression)? "]" | expression)
```

```jac
def total(n: int) -> int;

impl total(n: int) -> int asm sysv {
    xor eax, eax;
    test rdi, rdi;
    jz done;
again:
    add rax, rdi;
    dec rdi;
    jnz again;
done:
    ret;
}

impl total(n: int) -> int asm aapcs {
    mov x1, x0;
    mov x0, 0;
    cbz x1, done;
again:
    add x0, x0, x1;
    subs x1, x1, 1;
    b.ne again;
done:
    ret;
}

impl total(n: int) -> int {
    s = 0;
    for i in range(n) {
        s += i + 1;
    }
    return s;
}

with entry {
    print(total(10), total(0));
}
```

```output
55 0
```

**The convention** is where the body finds its arguments and leaves its result: `sysv` is
x86-64's on Linux and macOS, `win64` x86-64's on Windows, and `aapcs` AArch64's. A function
takes one asm impl for each convention and one plain impl beside them. A build takes the impl
written for its platform's convention, else one written for its processor, which it calls
through an adapter, else the plain impl; a function with none of them for the build has no body
(E2087). The plain impl is what makes the function one of every target.

**The body is the whole function.** Nothing is emitted around it: it reads its arguments from
the convention's registers, keeps the registers the convention says a function keeps, and
returns with its own `ret`.

**A statement** is one of four things:

- a label, a name and a colon;
- an instruction: its name, its operands between commas, and a `;`. An instruction's name may
  have a word before it joined by a dot, a prefix on x86-64 (`rep.stosb`, `lock.inc`) or what
  AArch64 writes that way (`b.ne`). `align 16;` is no instruction: it places what follows at a
  multiple of 16 bytes, a power of two;
- a `comptime if` or a `comptime for`, which keep and repeat statements as the program
  compiles ([below](#statements-chosen-as-the-program-compiles));
- a use of an [asm template](#asm-templates): its name, and its operands in parentheses.

**An operand** is a Jac expression, written one way for both processors:

- a register of the target (`rax`, `xmm0`, `x0`, `w1`, `v0.s4`);
- a number of 64 bits known as the program compiles, signed or unsigned: a literal
  (`0x9e3779b97f4a7c15`), a `comptime` constant of the module, of any integer type, arithmetic
  on them (`-LANES`), and `sizeof(T)` and `offsetof(T, "field")` of
  [`jaclang.comptime`](compile-time-values.md#offsetof). One that needs more than 64 bits is
  E1126;
- a label of the body, for a jump;
- a function, to call or jump to: another asm function, a C function, or a plain function of
  Jac whose parameters and result are numbers and pointers, which the body calls as the
  convention it is written for calls a function. A function reached by its address (`ptr(f)`,
  in a register) is called as the platform calls it, the address being the function's own: on
  Windows and UEFI x86-64 that is a `win64` body's call, whatever convention names the function;
- a global of the module, read and written where it is: `[rip + calls]` on x86-64, and on
  AArch64 its page and the rest of its address, `adrp x1, calls;` then
  `add x1, x1, lo12(calls);`;
- memory, as an address in brackets: a register, plus an index times its scale, plus an int
  (`[rdi + rax * 4]`, `[x0 + x3 * 4]`). On x86-64 a type before the brackets says how wide the
  memory is where the instruction does not (`f32 [rdi + rax * 4]`, `simd[f32, 4] [rsi]`,
  `int [rip + calls]`), and a segment register is the address's first term (`[fs + 40]`); on
  AArch64 the instruction's register says the width, `[sp -= 16]` is the address that steps its
  register first, and memory and then an amount (`[x0], 1`) the one that steps it afterwards.
  AArch64's shifted and extended registers are written around what they shift: `lsl(x3, 2)`,
  `uxtw(w1)`;
- on x86-64, what AVX-512 writes beside an operand, written around it: `masked(zmm0, k1)` is
  the operand under the mask `k1`, `zeroed(zmm0, k1)` the same with the other lanes made 0,
  and `broadcast(f32 [rax], 16)` one element of memory in each of 16 lanes. `masked` takes
  memory too, for a store under a mask: `masked([rdi], k1)`. `st(1)` is a register of the x87
  stack.

**Every asm impl is assembled on every build**, by its target's own assembler, whichever impl
the build takes: a body written for another processor than the machine's is held to that
processor's instructions, registers and encodings as the program is checked, and the plain
impl is checked as a function of its own.

What is refused:

| Code | Refused |
|---|---|
| [E2348](../reference/diagnostics/e22-4.md#e2348) | A word after `asm` that is no calling convention |
| [E2349](../reference/diagnostics/e22-4.md#e2349) | An asm impl of a generic, async or comptime function, or of a member of an archetype |
| [E2350](../reference/diagnostics/e22-4.md#e2350) | A label placed twice in one body |
| [E2351](../reference/diagnostics/e22-4.md#e2351) | What the target's assembly has no form for, as an asm body writes it |
| [E5274](../reference/diagnostics/e51-2.md#e5274) | A statement the target's assembler does not take |
| [E5275](../reference/diagnostics/e51-2.md#e5275) | A name that is no register, no label of the body and no name of the module |
| E2016, E2017 | An asm impl of a function written with its body, and a second one for a convention |
| [E2362](../reference/diagnostics/e22-4.md#e2362) | A name and parentheses, as a statement, that names no asm template |
| [E2363](../reference/diagnostics/e22-4.md#e2363) | A template given more or fewer operands than it takes |
| [E2364](../reference/diagnostics/e22-4.md#e2364) | A template that expands itself |
| [E2365](../reference/diagnostics/e22-4.md#e2365) | A template named where a value is |
| E1126 | An operand that is a number of more than 64 bits |
| E0108 | A `comptime if` whose condition is no compile-time `bool`, a `comptime for` over what is no compile-time list |
| E5090 | A function of Jac named in an asm body that takes or gives what is no number and no pointer: a `str`, a list, an object |
| E1540 | A call of an asm function in a kernel or a parallel loop, whose device runs no instructions of the processor's |

### Statements chosen as the program compiles

An assembler's preprocessor chooses and repeats instructions before any is assembled. An asm
body does the same with the two statements Jac already has for it:

- `comptime if` keeps the statements of the branch its condition picks, and nothing of the
  others. Its condition is a compile-time `bool`: a `comptime` constant, a comparison of them,
  `target().os == "linux"`.
- `comptime for` is unrolled: its statements are written once for each item of a compile-time
  list or `range`, and the loop's name is that item, a number an operand may compute with.

A label placed in a `comptime for`'s body is each turn's own, so the body's jumps reach their
own turn's label, and the body around the loop has no label of that name.

```jac
comptime ROUNDS: int = 3;
comptime WIDE: bool = True;

def unrolled(x: int) -> int;

impl unrolled(x: int) -> int asm sysv {
    mov eax, 1;
    comptime for k in range(ROUNDS) {
        imul rax, rdi;
        add rax, k * 10 + 1;
    }
    comptime if WIDE {
        add rax, 100;
    } else {
        add rax, 7;
    }
    ret;
}

impl unrolled(x: int) -> int asm aapcs {
    mov x1, x0;
    mov x0, 1;
    comptime for k in range(ROUNDS) {
        mul x0, x0, x1;
        add x0, x0, k * 10 + 1;
    }
    comptime if WIDE {
        add x0, x0, 100;
    } else {
        add x0, x0, 7;
    }
    ret;
}

with entry {
    print(unrolled(2), unrolled(-1));
}
```

```output
155 110
```

### Asm templates

An asm template is instructions with a name: a declaration of a module, written `asm`, the
name, its parameters and a body of asm statements. An asm body expands it where it names it as
a statement, with an operand for each parameter.

```ebnf
asm_template ::= "asm" access_tag NAME "(" (NAME ("," NAME)*)? ")" asm_block
```

```jac
asm count_x86(reg, acc) {
again:
    add acc, reg;
    dec reg;
    jnz again;
}

asm count_arm(reg, acc) {
again:
    add acc, acc, reg;
    subs reg, reg, 1;
    b.ne again;
}

asm unless_zero_x86(reg, to) {
    test reg, reg;
    jz to;
}

def counted(n: int) -> int;

impl counted(n: int) -> int asm sysv {
    xor eax, eax;
    unless_zero_x86(rdi, done);
    mov rcx, rdi;
    count_x86(rdi, rax);
    count_x86(rcx, rax);
done:
    ret;
}

impl counted(n: int) -> int asm aapcs {
    mov x2, x0;
    mov x0, 0;
    cbz x2, done;
    mov x3, x2;
    count_arm(x2, x0);
    count_arm(x3, x0);
done:
    ret;
}

with entry {
    print(counted(4), counted(1), counted(0));
}
```

```output
20 2 0
```

- **A parameter is an operand**, whatever the body that expands the template gives for it: a
  register, a number, memory written whole (`int [rip + base]`), or a label of that body,
  which the template then jumps to (`to` above). A register given for a parameter may be part
  of an address the template writes (`[at + 8]`); memory given for one may not (E2351).
- **A template's labels are its own in each expansion.** `again` above is placed twice in
  `counted`, once for each use, and each use's `jnz` reaches its own.
- **What a template names besides its parameters is its own module's**: a `comptime` constant,
  a global, a function, another template. Which module expands it changes nothing of that.
- **A template is wired and imported as a module's other names are**, and takes an access tag
  as they do (`asm:pub step(acc, x) { ... }`). It may expand other templates, and hold
  `comptime if` and `comptime for`; one that comes to expand itself is E2364.
- **A template is no value**: it is not called, assigned or passed (E2365). It has no code of
  its own; a body that expands it holds its instructions.

A template is written for one processor, as an asm impl is, and is assembled where it is
expanded: one that no body expands is read, and held to nothing more.

## Impl annexes

An annex is a file of impls that belongs to a module. The compiler loads it
with the module, as part of it: an annex sees the module's imports and
declarations with no import of its own, and what an annex declares is
visible in the module. For a module `geo.jac`, the annexes are, in the
order they load:

| Place | Files |
|---|---|
| The `impl/` directory beside the module | `impl/geo.impl.jac`, then `impl/geo.<part>.impl.jac` in sorted order |
| Beside the module | `geo.impl.jac`, then `geo.<part>.impl.jac` |
| The module's own `geo.impl/` directory | `geo.impl/geo.impl.jac`, then `geo.impl/geo.<part>.impl.jac` |

A part name splits a large module's impls across files:
`check.generic.impl.jac` and `check.struct.impl.jac` are both annexes of
`check.jac`. A file belongs to the module its longest dotted prefix names,
so `fs.windows.impl.jac` is the annex of `fs.windows.jac` when that module
exists, and a part of `fs.jac` when it does not.

The module:

<!-- example: not checked: one program in two files, geo.jac and impl/geo.impl.jac -->
```jac
import math;

obj Circle {
    has r: float = 1.0;

    def area -> float;
    def grow(k: float = 2.0) -> Circle;

    has diameter: float {
        getter;
        setter(v: float);
    }
}

def unit -> Circle;

with entry {
    c = unit().grow();
    c.diameter = 6.0;
    print(c, round(c.area(), 2));
}
```

Its annex, `impl/geo.impl.jac`, which uses the module's `import math`:

<!-- example: not checked: the annex of the module above -->
```jac
impl Circle.area -> float {
    return math.pi * self.r ** 2;
}

impl Circle.grow(k: float = 2.0) -> Circle {
    return Circle(r=self.r * k);
}

impl Circle.diameter.getter {
    return self.r * 2;
}

impl Circle.diameter.setter(v: float) {
    self.r = v / 2;
}

impl unit -> Circle {
    return Circle();
}
```

```sh
neojac build geo.jac -o geo && ./geo
```

```text
Circle(r=3.0) 28.27
```

Only the module is named on the command line or in an `import`; an annex is
never imported.

## Lint rules for impls

Two rules of the `clean` group, which every project keeps, make the split a
policy.

| Rule | Code | Reports |
|---|---|---|
| `separate-impls` | W3055 | A body written inline that an `impl` could hold |
| `impls-in-annex` | W3056 | An `impl` in its module's own file, or an annex beside its module rather than in `impl/` |

`neojac fmt --fix` applies both: it moves each body or impl into
`impl/<module>.impl.jac`. The comments inside it are removed, as every comment
of a project's source is, or kept in the module's notes annex,
`notes/<module>.md`, where `jac.toml`'s `[fmt]` says `notes = true`. In every project it
writes the declaration's signature into an impl that restates it with
another type, default or return type (W3010), wherever the impl is; it
leaves an impl whose parameter names differ from its declaration's for its
author.
See `neojac docs separate-impls`.

## What is rejected

| Code | When |
|---|---|
| W3010 | An impl whose signature differs from its declaration's |
| E2009 | An impl that matches no declaration |
| E2016 | An impl of a declaration that has an inline body |
| E2017 | A second impl of one declaration |
| E2087 | A declaration with no body and no impl |
| E0047 | An impl with neither a `{ ... }` body nor `by` |
| E1496 | A decorator before an impl; write it before the declaration |
| E5090 | An impl of an enum, a `by` body, a target of more than three names |

```jac
# expect: E2009, E2016, E2017
def whole -> int {
    return 1;
}

impl whole -> int {
    return 2;
}

def half -> int;

impl half -> int {
    return 1;
}

impl half -> int {
    return 2;
}

impl missing -> int {
    return 0;
}
```

```jac
# expect: E2087 x2
def never(x: int) -> int;

obj Shape {
    def area -> float;
}

with entry {
    print(never(1), Shape().area());
}
```

## Differences from Python and from the reference design

- **Python has no counterpart.** A Python stub file (`.pyi`) declares types
  for code written elsewhere, but is not part of the program; here the
  declaration and its impl are one definition.
- **In the reference design an impl may leave its signature out, and one whose types
  disagree with the declaration's is accepted; here it must match exactly**
  (W3010).
- **In the reference design `impl` also fills in archetypes and enums declared without a
  body; neojac refuses those forms for now** (E5090). **An impl with a base list conforms a
  type to an interface in neojac**, which the reference design has no form for.

## See also

- [Methods](methods.md) and [Fields](fields.md): what is declared.
- [Abilities](abilities.md): the event clause an ability's impl restates.
- [By and sem](by-and-sem.md): `sem` targets use the same dotted names.
