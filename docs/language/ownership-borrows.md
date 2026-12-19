---
description: Borrowing with & and &mut (shared and mutable borrows, how long a borrow lives, field splitting, reference loops, views) and places that own what they hold (owned fields and containers, take and swap).
keywords: &, &mut, borrow, borrowing, shared borrow, mutable borrow, reference loop, view, take, swap, owned field
---
# Borrows and owned places

A borrow lends a value without giving it up: `&x` lends it shared, to read,
and `&mut x` lends it mutably, to change. The owner keeps the value, and the
checker proves that no borrow outlives it. A field or a container may be the
owner of what it holds. See [Ownership](ownership.md) for the states and for
moves.

## Borrows

- **A borrow lives while it is used.** An owner may be moved once its
  borrows have ended, and is kept alive while a borrow of it lives. An
  `own` view (one that owns what ends by running code, below) uses what it
  borrows where its block ends.
- **A borrow cannot outlive its owner** (E1304). A later use requires the
  owner to remain in scope and any transfer of ownership to preserve the
  borrowed object. A value that
  carries a borrow borrows as the borrow does: the result of a call that
  returns a borrow, a view (below), a container a borrow is put in, a
  closure that captures one, an iterator made from one. A tuple with a `&` among its items borrows
  too: `def pick(b: &Buffer) -> tuple[&Buffer, int]` lends its result
  what it was lent, and each item unpacked from it that the annotation
  marks `&` borrows (`(k, n) = pick(&a)`, then `finish(a)` while `k` is
  used later is E1304).
- **A borrow local holds the object it refers to for as long as it lives.** A value no place
  holds, such as what a property's getter makes (a C++ class's field read through its getter is
  a new handle of the field each time), is kept by the borrow, not dropped at the end of its
  statement: `r: &Position = c.made;` holds the `Position` the getter made, and
  `r: &std_vector[i32] = shelf.items;` the handle of the C++ field. The borrow's loans are
  judged as any borrow's.
- **`del` of an owner ends it as a move does.** While a borrow of it is
  held (by a local, a closure that captures it, a struct or a view made from
  it, a task it was lent to), `del p` is E1304, and reading `p` after it is
  E1301 until it is assigned again. Taking an owner with `take(w.p)` or
  `take(x)` while it or its container is borrowed is E1304 too, except for
  the transfer into a fresh list described below. A declared
  field always exists. Clearing an optional owned field with `w.p = None`
  drops its old value at the assignment. A live shared borrow of the
  field prevents that write (E1303).
- **A direct borrow can follow a managed object into a fresh local list.**
  Given `item: own Job | None` and `view: &Job | None = &item` (or a
  mutable borrow), the statement `jobs.append(take(item))` transfers
  ownership to `jobs`. The list must come from a local list literal with
  no earlier aliases or escapes. Until the last use of `view`, access
  the object through that view. Growing the list with `append` or
  `reserve` preserves the separately allocated object. A borrow of a
  list slot such as `&jobs[0]` still prevents growth. Removing or
  replacing an item, clearing the list and passing it to another
  consumer all require the view's last use to have passed.

  A helper may perform the transfer. For example, this function takes
  the owner and appends it to its caller's list.

  ```jac
  def enqueue(jobs: &mut list[own Job | None], item: own Job | None) {
      jobs.append(take(item));
  }
  ```

  The compiler follows the transfer through functions that directly
  forward those arguments, including across modules. Before or after
  that call, a helper may reserve a literal capacity on the destination
  or append `None`. A helper can branch on a Boolean parameter if
  every normal return transfers the same owner to the same list.
  For example, it can raise an exception on failure and call `enqueue`
  on success. A plain `return;` before the transfer breaks this
  guarantee, even inside a `do` block computing the exception.
  A helper that may discard the owner, clear the destination or let
  the list escape has no such guarantee.
  If the caller makes the append conditional, both `item` and `jobs`
  must remain valid after the branches join. A transfer whose failure
  can resume inside the function is refused.
  Each assignment to the view must borrow directly from a local owner.
  A view that also borrows a managed temporary or an unowned local cannot
  follow the move.

  A method can also use `self.jobs.append(take(item))` when the class
  declares `has jobs: own list[own Job | None] = [];`. The method may
  call another method that appends the owner to that field. It can also
  grow the field with `self.jobs.reserve(8);` or acquire a separate
  `own std_mutex` field with `std_lock_guard[std_mutex].make_std_mutex`.
  A borrow of the job survives the end of that guard's scope because
  the list keeps the job alive. The compiler checks each statement in
  that scope. A helper that clears the list while holding the mutex
  still invalidates the borrow. The compiler checks the caller too.
  Construct the receiver in an `own` local with the default constructor,
  give no arguments and call the method directly before sharing or
  otherwise using that local. This keeps another reference from clearing
  the field while the view is live. A bound method value cannot carry
  this requirement.

  A private C++ vector of unique pointers can stay native. Before a
  function returns a stored object's `label.c_str()`, the compiler
  checks every append and lookup in the module. A fresh
  `std::make_unique` result can go straight into the vector or move
  there from a local owner. With an implicit default constructor the
  caller can set the string before the move. The compiler checks the
  defaults of the other fields too. Empty standard vectors and unique
  pointers with their usual allocator or deleter, mutexes and standard
  strings can sit beside the label. For nested objects, the compiler
  checks each default initializer and follows direct constructor and
  helper calls to make sure they do not publish a pointer to the object
  or one of its fields.

  A private helper can assign the string and return an owned result,
  such as an error message, to a local.
  The caller and helper may also initialize a separate field when the
  compiler can prove that access leaves the string alone.

  A later lookup may update a separate field such as `seen`. The
  compiler checks which fields a method or a helper taking a mutable
  reference touches. A module-private pointer initially set to null
  can remember a lookup result when all its uses test for null or
  operate only on those separate fields. Copying that pointer into
  another global prevents the loan.

  An internal C++ class can hold that reference in a private field.
  For example, a factory can forward a packet to a viewer whose methods
  update only its counter. Clang must establish that the factory hands
  its argument straight to the constructor. The compiler checks that
  the constructor uses it only for that field, then checks every use
  of the field. A factory that also saves the argument elsewhere cannot
  provide this guarantee. Dynamic attribute lookup hides private
  and protected native fields and their generated accessors.

  Publishing the object during construction, saving another pointer
  before the move, clearing the vector or resetting a stored pointer
  prevents the proof. So does a second lookup that
  could change the string (E1306).

  A final [owned LLVM thread pool](../interop/c-modules.md) can also take
  a worker that reads the view. The pool joins at scope exit before the
  list releases its items. Submitting the task ends the caller's access
  to the receiver.
- **A borrow counts from where it is made.** What a local holds at a use
  is what the bindings that reach that use lent: a local bound to one
  borrow before a loop and to another after it holds the first in the first
  loop and the second in the second, so a change to the owner between
  them is no conflict. Where paths join, it holds what either lent: after
  an `if` whose branches each bind `r`, `r` borrows both owners, and a
  binding late in a loop's body is what a use earlier in the next turn
  holds.
- **A consuming method requires ownership.** Calling a method declared
  with `self: own Self` or `self: lin Self` through a shared or mutable
  borrow is E1306. Call it on the owner after the last use of the borrow.
- **A borrow of a local is not returned** (E1306), an `own` value's, a
  struct's (`return &mut p;` of a struct local `p`) or a parameter's taken by
  value (`p: own Buffer`, a struct `p: Spot`). A function may return a borrow
  it was lent: `def lend_back(b: &Buffer) -> &Buffer`.
  When a function returns a struct by borrow, each possible result must
  lend a place that survives the call. This includes both branches of a
  conditional, the final expression of a `do` block and a value carried by
  `break` to that block. A shared borrow can only lend a shared result.
  Writing through an `&mut` result changes the original struct.
  A shared loan can also select a struct at a fixed tuple position.
  For example, `def second(row: &tuple[int, Spot]) -> &Spot { return &row[1]; }`
  lends the stored item. Replacing or deleting the tuple while the
  result is live gives E1303 or E1304. Tuple items cannot be lent mutably.
- **A result that borrows from an argument is as long-lived as what was
  lent.** `return lend_back(&p)` of an `own` local `p` returns a borrow of
  `p`, and is E1306 as `return &p` is; so is a chain of such calls
  (`lend_back(lend_back(&p))`), a method whose receiver is lent
  (`return d.get()` with `def get(self: &mut Den) -> &mut Bag`), and the
  result held in a local first. A function lent `x` may return
  `lend_back(x)` or `x.get()`: what it lends on, it was lent. Which
  arguments lend a call's result is a fact of the function called: for
  one with a Jac body, its receiver and every parameter whose mode is `&`
  or `&mut` or whose type carries a borrow; for one a
  [Rust crate](../interop/rust-modules.md) gives, the inputs whose
  lifetimes the result's are, as rustc resolved the signature
  (`get(&self, k: &Did) -> Option<&V>` by the receiver alone,
  `out_of<'a>(&self, of: &'a Table<V>, k: &Did) -> Option<&'a V>` by `of`
  alone).
- **A borrow starts at a local, a parameter, `self` or another borrow**,
  never at a temporary, which ends with its statement, nor at a module's
  `glob` that is not `comptime`, which anything may assign (E1323). The
  local it starts at is under the borrow's loan while the borrow is used: a
  managed local (`b = Buf(n=1); r: &Buf = &b;`) is not assigned or grown
  while `r` lives (E1303, and E1302 under a `&mut` borrow), nor deleted
  (E1304), and `r` is not returned, kept in a global or a container that
  outlives it, or captured by a closure that does (E1306). A struct in a
  local is the frame's own, so a borrow of it is judged as one of an `own`
  value is: changing the local while a mutable borrow of it is live is
  E1302, keeping the borrow past the local's block E1304, and returning it
  E1306.
- **One mutable borrow at a time** (E1302), and no change through the owner
  while a shared borrow is live (E1303). **While a `&mut` borrow lives, what
  it lends is reached through it alone**: reading the owner, lending it by
  `&`, giving it as a `self: &` receiver or to a `&` parameter meanwhile is
  E1302, whether the borrow is written out (`r = &mut t; n = t.total();
  r.a.n = 1`), a method's `&mut` result, a loan of its whole receiver
  (with `def slot(self: &mut Tray, k: int) -> &mut Slot`, `s = t.slot(0);
  n = t.a.n; s.bump(1)`), a view a method of a `&mut` receiver lends whose
  Rust type holds a `&mut` (`v = q.front_mut()`), or a value whose type holds
  a `&mut` (a struct with a `&mut` field, at any depth: `l = Lens(b=&mut p);
  n = p.x; l.b.x += 1.0`). A struct that holds only `&` borrows is no `&mut`
  borrow, though it is given by value: with `obj Cursor { has src: &str; }`,
  `s = Span(start=e, end=d); print(e.peek(), s.start.pos)` passes. A field
  that was not lent stays free (`s = &mut t.left; n = t.right.n;`), and what
  the call that makes the borrow reads of the owner is read before it
  (`s = t.slot(t.k)`). A borrow's last use is its holder's last use; the
  holder's scope end counts as one only where its end can reach the borrow:
  where the holder's own type has an end of its own (a `__del__`) or owns a
  part that holds the `&mut` and has one. That one answer holds for every use of the owner: a read, a write
  and a second `&mut` after the holder's last use pass alike. `v: own Lending =
  Lending(tag=Tag(n=1), buf=&mut b); v.buf.n += 1; print(b.n); b.n = 5;
  m = &mut b; m.n += 1` passes: `Tag`'s `__del__` runs where `v`'s scope ends
  and does not reach `b`. With
  `obj Pen { has at: &mut Buffer; def __del__ { self.at.n += 1; } }`, after
  `w: own Pen = Pen(at=&mut b); w.at.n = 2;` each of `return b.n`, `b.n = 3`
  and `m = &mut b` is E1302: `w`'s end writes through the borrow after it. A `&mut x` argument and a call of a
  method whose receiver is `self: &mut` lend `x` mutably for the call, so
  `r = &a; bump(&mut a); print(r.n)` is E1302. A borrow a call returns
  counts as one written out: with `def lent(self: &Counter) -> &Counter`,
  `r = c.lent(); c.poke(); print(r.n)` is E1302 where `poke` takes
  `self: &mut Counter`, though no `&` is written. `neojac check` judges
  what a call or an index returns as `neojac build` does. A loan made
  through a borrow a local holds is a reborrow of what that borrow lends,
  not a second loan of its owner, and does not conflict with the borrow's
  own: a range `for` over a C++ container whose `begin()` lends begins its
  two iterators through its `&mut` range, and both live.
- A method may update its receiver and return an exclusive view of a field.
  The returned loan starts after the update. Packing the view in an enum and
  extracting it in a pattern continues the same loan. While the extracted view
  is in use, the original owner and intermediate views are still off limits.
- Evaluation order matters at the last use. Suppose `view.item` exclusively
  borrows `data`. If the last use of `view` is in the left operand of
  `view.item.n == 0 and data.n == 0`, the right operand can read `data`.
  Reversing the operands is E1302 because the view can still be used after
  the read. The two arms of a conditional expression are mutually exclusive.
- **The loans one call's arguments make are held together for the call**,
  and conflict as any two loans do: `both(&a, &mut a)`, two `&mut a`, or a
  closure that captures `a` beside `&mut a` (or one that writes `a` beside
  `&a`) is E1302, whether the closure is written there or held in a local
  first (`bump = lambda { a.n += 1; }; run_beside(bump, &a)`), and so is a
  struct with a borrow field held in a local; the receiver is one of the loans, so `a.merge(&mut a)` is
  E1302 and a method that writes its object called as `a.copy_from(&a)` is
  E1303; an owner given to an `own` parameter after a loan of it in the same
  call (`take(&a, a)`) is E1304. Loans of different fields
  (`f(&mut t.left, &t.right)`) do not conflict.
  When a parameter takes `&mut T` and the argument is a local name, the
  call reserves that local while it evaluates the remaining arguments.
  For example, `set_value(s, s.n + s.items[0])` can read the old values
  before the function gets exclusive access to `s`. A later argument
  cannot change or move `s`, or keep another borrow of it into the call.
  Writing `&mut s` explicitly starts exclusive access immediately, so
  `set_value(&mut s, s.n)` is E1302.
  The same rule applies to a mutable receiver passed as an argument.
  In a method, `set_value(self, self.n)` reads the old value before
  the call, while `set_value(&mut self, self.n)` is E1302.
  An explicit borrow stays live while later arguments run.
  For example, `read_after(&a, a.change())` is E1302 when `change` takes
  a mutable receiver. In `read_after(n=a.change(), r=&a)` the change
  finishes before the borrow begins. Keyword arguments run in source order.
  A borrow returned by a call on the way to a method's receiver is
  already live when its arguments run. If `p.inner_mut()` lends
  `&mut p.inner`, then `p.inner_mut().set_value(p.inner.n)` conflicts
  with that loan. Reading a disjoint field like `p.other.n` is allowed
  when the method lends only `inner`. A direct call on an owned field
  can read it to compute the argument (`p.inner.set_value(p.inner.n + 1)`).
  The argument cannot replace that field or move its owner.
- **What is lent for a call is alive for the call.** Where what a call is
  lent, `f(&home.tag)`, `f(&xs[0])`, `f(&shown)` or a method's receiver, is
  read from a place the callee may assign another way (a field or an item of
  an object it can reach, a module's `glob`), the caller holds the value
  until its statement ends: the callee may assign the field, clear the list or
  assign the global, and still reads what it was lent, which ends after the
  call.
- **A shared borrow only reads.** Through `&x`, a `self: &T` receiver or
  the element a shared `flow for` lends, assigning a field is E1320 and
  calling a method that may change the object is E1318. A method called on
  an object may be any class's override of it, so what it may do to the
  object is what its declaration says: one whose receiver is written
  `self: &T` only reads it, and its body is held to that; one that does
  not say so may change it. A method of a struct, and one called through
  its class (`Counter.get(c)`), is the one method, and is judged by its
  body: it changes its object when it assigns the object's fields, changes
  a builtin container the object holds (`append`, `pop`, `clear`, ...), or
  calls a method that does.
- **What a borrow reads through stays put.** While `cur = &head.next` is
  live, writing the field `next` is E1321: on `head`, on an
  alias of it, or on any other object of its type, which may be `head`.
  A call that may write that field is E1322. What a function writes is
  found from its body and the functions it calls; a call through a
  `Callable` may write anything, as may a call of a method on an object,
  which may be an override of it, and a builtin method that removes items
  (`pop`) writes them: the items of the container it is given, by that
  container's type. A borrow read through an item of another container
  is written by it only where the two containers' types can be one
  container's (the same type, or either `any`, a union that holds the
  other, or a type parameter).
  A struct field declared `&T` passes on the original borrow. For
  example, if `view.item` holds a shared reference to a `Link`, a local
  `item: &Link = view.item;` can stay live across a callback. A borrow of
  `item.next` still prevents a call that could replace `next`.
- **Borrows split by field**: while `&p.name` is held, `p.score` may be
  written.
- **A borrow may walk through managed values**: `cur = &cur.next` in a
  loop, while another field of the managed root is written.
- **A `&` parameter is a borrow in the function too.** A list, a dict, a
  `Callable`, an iterator or an object a function is lent may be read,
  iterated, called, held in a local and lent on: to a `&` parameter, to a
  builtin that consumes it, to a raw address intrinsic (`__addr_obj`), to a
  C, C++ or Rust function (a foreign function's parameter borrows for the
  call unless it is declared `own` or `lin`, or its interface gives it as a
  callable the library keeps: each function of a C++ library, a template's
  instance among them, is foreign), to a function of another
  space's module (what crosses is copied), and to `flow for v in &xs`, whose
  iterations are joined at its closing
  brace. Stored in a field, a global or a container, returned (unless the
  function declares its result a borrow), given by value to a parameter
  that may keep it, given to `hold`, whose reference C keeps until it is
  released, or given for a C++ library's `std::function` parameter, which
  the library keeps past the call, it is E1306, and so is a closure or an
  iterator that captures it. A call through a union of classes lends where every member's
  method takes the parameter as `&`; a call through `any`, or a value given
  through a cast, gives it by value. A `str` or `bytes` that is lent and kept
  is kept as a copy, which no program can tell from the string itself, and
  is no E1306.
- **A borrowing parameter takes a borrow or a bare name**: `peek(&a)` and
  `peek(a)` both lend `a` to `def peek(b: &Buffer)`. Lending `&a` to a
  `&mut` parameter is E1328: write `&mut a`.
- **A function value's parameter lends as a def's does**:
  `lambda (x: &Buffer) -> int { ... }` takes `x` as `def f(x: &Buffer) -> int`
  does, and its type is `Callable[[&Buffer], int]`; a lambda given where that
  type is wanted takes its unannotated parameter the same way. A call through
  a value of the type, `f(&b)` or `f(b)`, lends `b` for the call, and
  `f(&mut b)` to a `Callable[[&mut Buffer], None]` lends it mutably (`f(&b)`
  there is E1328). Storing the parameter beyond the call or returning it
  by value raises E1306. A function that takes its argument by value cannot
  satisfy this signature (E1053).
- **A callable can return a borrow.** A function or lambda of type
  `Callable[[&Buffer], &Buffer]` can return its input. For example,
  `lambda (b: &Buffer) -> &Buffer { return b; }` has this type. The result
  must stay within the lifetime of the borrowed inputs and any loans the
  callable captures. Returning a reference to a local owner through such
  a callback raises E1306. Keep the result's `&` or `&mut` in the signature
  when passing the callable on.
- **A shared borrow is not lent on mutably** (E1331): with `b: &Buffer`,
  `bump(&mut b)` and `bump(b)` to `def bump(b: &mut Buffer)` would change
  what `b` was lent to read.
- **A native reference member keeps its own loan.** Suppose a class declares
  `has open: &mut Source;` where `Source` is a class imported from C++.
  Through `self: &Inputs`, a direct call such as `self.open.next()` can
  update that native object if the method returns a number, a Boolean or
  no value. The field stays bound to the same object. Taking a new mutable
  reference through the shared receiver is still E1331. A live reference
  to the same native object conflicts with the update (E1302).
  A second managed handle to that object follows the same rule. Rebinding
  the second handle to a fresh native object lets you use it independently.
- **A borrow read where its value is wanted is a copy**: a `&int`, a
  `&ptr[T]` or a `&` of a struct (`def n_of(s: &Slots) -> &int`) given to a
  parameter of that type taken by value (`plus_one(n_of(s))`), returned as
  the value (`return n_of(s)` from a function declared `-> int`), stored in a
  field, put in a list, a dict or a tuple, is a copy, which carries what the
  type carries: nothing, for plain data, so it may be kept there.
- **A local declared `&T` of a type that is copied where it goes is the
  value**: a number, a `bool` or a `str`, written so (`n: &str`) or
  reached at a generic's instance (`n: &N` where `N` is `int`). It may be given
  any value of the type, a managed list's item among them
  (`for el in xs { n: &str = el; }`), lends nothing, and is no borrow for any
  rule: no E1323, and what it was read from may be moved or ended while it is
  used. A `&` local of a struct, a fixed array, an object or a pointer borrows it.
- **A field that borrows holds the reference: what it is given is lent**,
  whatever the field's type. The rule above is about a place that holds the
  value, a local; `has src: &str;` holds the text it is given, and
  `Cursor(src=&text)` (or `Cursor(src=text)`) of a text made when the program
  runs lends `text` to the struct, which carries it as it would an object
  ([A struct that holds a borrow](#a-struct-that-holds-a-borrow)). While the
  struct is used, `text` is not assigned, grown (`text += "x"`) or deleted
  (E1303, E1304), and the struct is not returned or kept past it (E1306). A
  struct made inside a loop over a text made in the same turn, and used in
  that turn, is accepted. A text literal or a compile-time constant lives as
  long as the program, so a struct made of one carries nothing. A temporary
  (`Cursor(src=&("ab" * n))`) ends with its statement: the struct is used where
  it stands, or given to a call, and bound to a local it is E1323. So is a
  module's `glob` that is not `comptime`, a text or an object, given to such a
  field by `&` or by name, or lent to a function or a generator whose result
  keeps it (`cursor_of(&shown)`): anything may assign a global, and nothing
  bounds how long its value lives. A local is the remedy: `t = shown;` holds
  the value, and the struct borrows `t`. A field of a
  number or a `bool` (`has n: &int;`) holds a copy of the value, which nothing
  ends.
- **A mutable borrow reaches storage**: `&mut x` of an `int` local is E1330,
  since a scalar is copied. Lend what holds it (an object, a list, a struct
  variable).
- **A fixed array can be borrowed as a whole.** A parameter, local or result
  of type `&array[u8, 4]` reads the original array. A shared field can hold
  that borrow too. While the borrow is live the array cannot be changed.
  Use `&mut array[u8, 4]` for a parameter, local or result that writes the
  caller's elements or replaces the whole array. Assigning the result to
  an ordinary local makes an independent copy. The array must outlive every
  borrow. A field of type `&mut array[u8, 4]` remains unsupported (E5090).
- **A borrow of a struct is its place**: a local declared `&mut P` and a
  function declared `-> &mut P` reach the struct they lend, and change it,
  rather than a copy ([Places](structs.md#places)).
  A lambda or nested `def` can carry a borrow of a struct or fixed array
  through `self`, a borrowed parameter or a borrowed local. It sees the
  original storage. Writes through a mutable borrow change that storage.
  You can call the closure, keep it in a local or lend it to a `&Callable`
  parameter. The closure may never be returned,
  stored in a field, a global or a container, or given to a parameter that
  takes a `Callable` by value, which could keep it (E1306), and neither may
  a closure that holds it. A closure made inside a closure is judged as the
  outer one is, to any depth: a closure that returns, stores or gives by
  value one that carries the borrow is E1306 there. An iterator made from
  such a struct carries the borrow the same way (below), and a generator
  expression inside a closure and a closure inside a generator expression
  are judged alike.
- **A type parameter's value may be borrowed**: `def larger[T: Measure](a:
  &T, b: &T)` lends what each call gives, and `def grow[T: Measure](a: &mut
  T)` reaches it: a class's object, or the struct a variable holds. A borrowed
  parameter of a type that is no type parameter and no reference, `n: &int`,
  is E1159; lending `&mut` of a scalar to a `&mut T` is E1330 at the call,
  as it is anywhere. When a generic class is copied for a scalar type,
  a method that would return `&mut T` cannot be called or taken as a
  value on that copy (E1330). Other methods remain available. On a copy
  for a struct, the same method can still lend its field for mutation.

```jac
obj Player {
    has name: str = "",
        score: int = 0;
}

obj Link {
    has v: int = 0,
        next: Link | None = None;
}

obj Chain {
    has head: Link | None = None,
        steps: int = 0;
}

def find(c: Chain, want: int) -> Link | None {
    cur: &Link | None = &c.head;
    while cur is not None {
        c.steps += 1;
        if cur.v == want {
            return cur;
        }
        cur = &cur.next;
    }
    return None;
}

def lend_back(b: &Player) -> &Player {
    return b;
}

def bump(b: &mut Player) {
    b.score += 1;
}

def rebound -> int {
    p: own Player = Player(score=4);
    bump(&mut p);
    x = lend_back(&p);
    total = 0;
    for i in range(2) {
        t = lend_back(x);
        total += t.score;
    }
    bump(&mut p);
    y = lend_back(&p);
    for i in range(2) {
        t = lend_back(y);
        total += t.score;
    }
    return total;
}

with entry {
    p: own Player = Player(name="ada");
    name: &str = &p.name;
    p.score = 3;
    print(name, p.score, lend_back(&p).name);
    c = Chain(head=Link(v=1, next=Link(v=2, next=Link(v=3))));
    hit = find(c, 3);
    print(hit.v if hit is not None else None, c.steps, rebound());
}
```

```output
ada 3 ada
3 3 22
```

In `rebound`, `t` is bound in both loops; the second `bump` changes `p`
while no borrow of it that reaches there is used later: `x` is not used
after the first loop, and `y` is made after the `bump`.

### Reference loops

`for x in &xs` lends each element shared and `for m in &mut xs` lends each
mutably, so a write through `m` changes the list's element. The list
cannot grow while it is lent mutably (E1302). For a list of
[structs](structs.md) the loop variable is the element itself; see
[Packed lists](packed-lists.md).

```jac
obj Buffer {
    has n: int = 0;
}

with entry {
    xs: own list[Buffer] = [Buffer(n=1), Buffer(n=2), Buffer(n=3)];
    t = 0;
    for x in &xs {
        t += x.n;
    }
    for m in &mut xs {
        m.n = m.n * 10;
    }
    print(t, [x.n for x in xs]);
}
```

```output
6 [10, 20, 30]
```

### Interior mutability

A shared borrow can call a method marked `@interior` to update the
private number or Boolean stored in a struct. The struct holds that scalar
inline. Two borrows see changes to the same location, while copying the
struct gives the copy its own location.

```jac
import from jaclang.comptime { interior }

struct Sample[T] {
    has:priv last: T;

    @interior
    def replace(self: &Sample[T], value: T) -> T {
        before = self.last;
        self.last = value;
        return before;
    }

    def read(self: &Sample[T]) -> T {
        return self.last;
    }
}

def update(a: &Sample[i32], b: &Sample[i32]) {
    print(a.replace(i32(3)), b.read());
}

with entry {
    sample = Sample[i32](i32(2));
    copied = sample;
    update(&sample, &sample);
    print(copied.read());
}
```

```output
2 3
2
```

The contract applies to a synchronous method with a shared receiver in
native or wasm code. Its struct must have exactly one `has:priv` field
of a numeric or Boolean type. The compiler checks each concrete type argument
against this rule. Arguments and a return value, if present, have that same type
(E1492). The method may use `self` only for direct reads and assignments
of that field (E1655). Ordinary shared borrowers still cannot assign to
the field.

This operation provides no synchronization. A call can change shared
storage, including when reached through another function. The same
restrictions as for other shared writes apply to `@reads` and parallel
work. An object containing such a cell cannot be frozen with `imm`
(E1311).

### Pointers

A pointer is not followed: a `ptr[T]` is an address, as C has it, and the rules
follow owners and borrows. A pointer a C++ class's member gives into its object
(`s.data()`, `s.c_str()`) is a loan of the object
([A pointer into an object](../interop/c-modules.md#a-pointer-into-an-object)).
Held in a local, it keeps the object lent while the local is used, so moving
the owner meanwhile is E1304; returned from the function that owns the object,
or stored in a global or a field, it is E1306. Given by value to a parameter
whose type is a pointer, it lends the object for the call and no longer,
whatever function takes it, Jac's or foreign: the owner may be moved once the
call returns.

What a function does with a pointer it was given is not followed. One that
stores it where it outlives the call has made C's mistake, and nothing refuses
it: below, `last` points into a string that `noted` has ended.

<!-- example: not checked: it reads freed memory, which is what it shows nothing refuses -->
```jac
import from libcxx { std_string }

glob last: ptr[i8] = ptr[i8]("");

def remember(t: ptr[i8]) {
    last = t;
}

def noted {
    s: own std_string = std_string.make_ptr_i8(ptr[i8]("a string of its own"));
    remember(s.c_str());
}
```

## Values that carry a borrow

A value carries a borrow when its type says so. A type carries a borrow if
it is:

- `&T` or `&mut T`;
- a class the import marks as lending (a Rust type with a lifetime); one whose
  Rust type holds a `&mut` (the `Option<&mut T>` that `VecDeque.front_mut`
  gives) lends mutably, so while it is used it is a `&mut` borrow of what it
  was lent from: `v = q.front_mut(); n = q.len(); print(v.is_some(), n)` is
  E1302;
- a closure or an iterator made from a borrow (`&Callable[...]`,
  `&Iterator[T]`, a lambda or a generator expression that names one), and a
  closure that captures a place bound `own` (below);
- a struct or an object with a field of such a type (`has src: &str;`);
- a list, set, dict, tuple or union whose item type carries.

One rule holds for every such value: **it never reaches a place that
outlives what it borrows** (E1306). It may be held in a local, read, called,
iterated, lent on (`&c`, `&mut c`, to a `&` parameter) and given by value to
a parameter whose type carries too, which is then lent what it carries for
the call and is held to the same rule. It is returned only by a function
whose result carries, and only when what it borrows was lent to that
function. It is not stored in a field of a type that carries nothing, a
module global or a container that is not a local of its own, not given to a
parameter that may keep it, not captured by a closure that escapes, and
yielded only by a generator whose items carry, and only when what it borrows
was lent to the generator ([What a generator yields](#what-a-generator-yields)).
Each of the cases above (a borrow of a local, a closure, an iterator, a `&`
parameter, a borrowed result) is that rule.

A function that stores what one parameter lends in another parameter's container or field
(`def keep(d: &mut VecDeque[&Ipv4Addr], a: &Ipv4Addr) { d.push_back(a); }`) keeps that borrow in
the other parameter, and says so to its callers, whatever crate or module they are in: a call of it
is judged as the store itself would be where the call stands. `keep(d, &a)` is E1306 at the call
when `a` ends before `d` does (an `own` local of the caller, given to a `d` the caller was lent), and
is no error when `d` lives no longer than `a`. A function that keeps it by calling another that
keeps it (to any depth, through a ring of functions that call each other too) keeps it the same
way. A method reached through a virtual call does not say so, since its caller cannot know which
override runs: its body is judged as any other's, and a store there is E1306.

A closure is to what it captures what a function is to its arguments. One
that captures a value that carries may return it where its result's type
carries (`lambda -> Lens { return l; }`), and a call of a closure that carries
gives a result that carries what the closure carries: `x = c()` lives no
longer than what `c` borrows, and a function lent the closure
(`f: &Callable[[], Lens]`) gives back, from `f()`, a result that carries it
with its other arguments.

A value made from a borrow (a class's constructor given a `&` field, a
tuple, another crate's `Option[&T].Some(b)`) borrows what that borrow
borrows, wherever the borrow was taken: `found: &Position = ps[k]; return
Pinned(at=found);` returns what `ps` lends, and is accepted where the
function's signature says `ps` lends its result
(`ps: &list[Position] -> Pinned`); made from an item of a parameter taken by
value, or of a local, it is E1306.

The checker follows every value that carries a borrow, however it was made:
a `&x` held in a local, the result of any call that borrows from what it was
given (a `&` result, or a result whose type carries), a struct made with a
borrow, a literal that holds one, and what a borrow field holds, read from
the value that has it (`w.seen` of a view, `l.b` of a struct). A place whose type cannot say that it
carries a borrow (an `any`, a container whose item type carries none, a
module global, a field of a type that carries none) is one it does not
reach: `k = lend_back(b); kept.append(k)` and `a: any = Lens(b=b)` then kept
are E1306 where they are stored. A literal that holds one is judged where it
stands: given to `print` or iterated, it is consumed there.

```jac
# expect: E1306 x3
obj Buf {
    has n: int = 0;
}

struct Lens {
    has b: &Buf;
}

glob kept: list[any] = [];

def lend_back(b: &Buf) -> &Buf {
    return b;
}

def through_a_call(b: &Buf) {
    k = lend_back(b);
    kept.append(k);
}

def through_any(b: &Buf) {
    a: any = Lens(b=b);
    kept.append(a);
}

def borrow_of_an_owner {
    p: own Buf = Buf(n=5);
    x: &Buf = &p;
    kept.append(x);
}
```

No lifetime has a name. A result whose type carries a borrow carries what
every argument that carries one gives (and a lent receiver), and no form says
that it borrows from one argument alone. So a program that is sound can be
refused: `first_of` returns a borrow of its first argument, but its result is
taken to borrow `short` too, which may not be moved while `got` is used.

```jac
# expect: E1304
obj Buf {
    has n: int = 0;
}

def first_of(a: &Buf, b: &Buf) -> &Buf {
    return a;
}

def finish(b: own Buf) {
    print(b.n);
}

with entry {
    long: own Buf = Buf(n=1);
    short: own Buf = Buf(n=2);
    got = first_of(&long, &short);
    finish(short);
    print(got.n);
}
```

### A match's subject

A `match`, and a `switch`, lends its subject to the statement, as an `if`
reads its condition where it stands: `match t` of a `t: &Thing` reads what
`t` lends, and gives nothing of it away. A name a case binds carries what it
is bound from carries, by the same rule:

- a capture of the subject itself (`case Thing() as x`, `case x`) carries
  what the subject carries: it is read, called and lent on in the case, and
  returned by value, stored in a global or captured by a closure that
  escapes, it is E1306;
- a field a case binds carries what reading it through the subject would: a
  borrow field (`case Window(seen=s)`) carries the borrow, a managed field
  carries nothing, and a number, a pointer or a struct is a copy;
- an owner matched by name (`match p` of `p: own Thing`) is lent shared to
  the statement: moved, deleted or replaced while a name bound from it is
  read after, it is E1304 or E1303, as with `x = &p`.

```jac
obj Thing {
    has n: int = 0;
}

obj Window {
    has seen: &Thing;
}

def peek(t: &Thing) -> int {
    return t.n;
}

def seen_twice(w: &Window) -> int {
    match w {
        case Window(seen=s):
            return peek(s) + s.n;
    }
    return 0;
}

with entry {
    t: own Thing = Thing(n=4);
    w = Window(seen=&t);
    print(seen_twice(w));
}
```

```output
8
```

```jac
# expect: E1306 x2, E1304
obj Thing {
    has n: int = 0;
}

obj Window {
    has seen: &Thing;
}

glob kept: list[Thing] = [];

def finish(t: own Thing) -> int {
    return t.n;
}

def kept_from(w: &Window) {
    match w {
        case Window(seen=s):
            kept.append(s);
    }
}

def returned(t: &Thing) -> Thing {
    match t {
        case Thing() as x:
            return x;
    }
    return Thing();
}

def moved -> int {
    p: own Thing = Thing(n=3);
    match p {
        case Thing() as x:
            finish(p);
            return x.n;
    }
    return 0;
}
```

### Closures over a borrowed struct

A lambda or a nested `def` that names a struct the function borrows carries
the borrow: `self.n += 1` in `add` changes the struct `counted` was called
on, and `step` changes the `Meter` the caller lent `stepped`.

```jac
struct Meter {
    has n: int = 0;

    def counted -> int {
        add = lambda -> int {
            self.n += 1;
            return self.n;
        };
        add();
        return add();
    }
}

def twice(f: &Callable[[], None]) {
    f();
    f();
}

def stepped(m: &mut Meter) {
    step = lambda { m.n += 10; };
    twice(step);
}

with entry {
    m = Meter();
    print(m.counted(), m.n);
    stepped(&mut m);
    print(m.n);
}
```

```output
2 2
22
```

A closure that captures a borrowed local holds that binding until its
last use. For example, after `at: &Meter = &first` and
`read = lambda -> int { return at.n; };`, you can bind `at` to `&second`
after the last call to `read()`. Rebinding earlier conflicts with the
closure's loan (E1303 for a shared loan, E1302 for a mutable one).

The closure lives no longer than the borrow: returning it, storing it in a
field, a global or a container, giving it to a parameter that takes a
`Callable` by value, or lending it to C with `hold`, which keeps it
([A callable C keeps](../interop/pointers-and-native-memory.md#a-callable-c-keeps)),
is E1306, and so is returning it from a closure it was made in
(`made_inside`), however deep.

```jac
# expect: E1306 x4
struct Meter {
    has n: int = 0;
}

def keep(f: Callable[[], None]) {
    f();
}

def given_back(m: &mut Meter) -> Callable[[], None] {
    return lambda { m.n += 1; };
}

def listed(m: &mut Meter) -> int {
    fs: list[Callable[[], None]] = [];
    step = lambda { m.n += 1; };
    fs.append(step);
    return len(fs);
}

def handed(m: &mut Meter) {
    keep(lambda { m.n += 1; });
}

def made_inside(m: &mut Meter) {
    outer = lambda -> Callable[[], None] {
        return lambda { m.n += 1; };
    };
    outer()();
}
```

A builtin or a function of the standard library that calls what it is given
only before it returns takes it as a `&Callable`, so a closure that carries a
borrow is given to it: the `key` of `sorted`, `min`, `max` and `list.sort`;
`functools.reduce`; the `key` of `bisect`'s functions and of `heapq.nlargest`
and `heapq.nsmallest`; the replacement of `re.sub` and `re.subn` (a
`Pattern`'s too); `threading.Condition.wait_for`; `textwrap.indent`;
`locale.atof`; `contextvars.Context.run`; `difflib.IS_LINE_JUNK`; the
functions `shutil.copytree`, `shutil.rmtree` and `shutil.move` call; the
callback of `ftplib`'s transfers; `smtplib.SMTP.auth`; and the encoder of the
`email.mime` classes. A lazy one (`map`, `filter`, `itertools`' functions,
`heapq.merge`) takes its callable as a `&Callable` too, and its result carries
the borrow on, as an iterator does (below). One that keeps what it is given
(`itertools.repeat`, `itertools.groupby`, `itertools.tee`, a thread, a
handler it registers) takes it by value. In a cpython space the standard
library is CPython's, whose functions take a `Callable` by value.

```jac
struct Meter {
    has n: int = 0;
}

def nearest(m: &Meter, xs: list[int]) -> list[int] {
    return sorted(xs, key=lambda (x: int) -> int { return abs(x - m.n); });
}

with entry {
    print(nearest(Meter(n=10), [3, 12, 8, 20]));
}
```

```output
[12, 8, 3, 20]
```

### Closures over an owner

A closure that captures a place bound `own`, a local or a parameter, borrows
it: it reads the place when it is called, and the value is ended where its
owner ends or is moved. So the closure carries that borrow. While it is held
(in a local, for as long as the local is used; given to a `&Callable`
parameter, for the call; given to a task, written at the `flow` or held in a
local first, until the task is waited for, the local being the task's
meanwhile, so that calling it while the task runs is E1302 where it writes)
the owner is not moved (E1304), and is lent as a `&` of it is, or as a `&mut` of
it where the closure writes the place: writing the owner meanwhile is E1303
for a closure that only reads it and E1302 for one that writes it, and a
`&mut` of it, or a `&` while a closure that writes it is held, is E1302. It
never reaches a place that outlives the owner: returned, stored in a field, a
global or a container, or given to a parameter that takes a `Callable` by
value, it is E1306. A task's own `flow` is not such a closure: `flow
consume(a)` moves `a` into the task.

A nested `def` is such a closure: it borrows what a lambda with its body
would, by the same rules, whether it is called by its name, held in another
local, given to a task or called by another nested function. One that calls
another nested function, or captures a local that is given a closure later,
carries what that one carries, whichever is written first; and a nested
generator function's generator holds what the function borrows. A default
argument is read when the function is called, so a function whose default
names the owner (`def step(k: int = s.n)`) borrows it as one whose body
reads it does.

A closure does not give up what it captured. Inside it, moving the owner
(giving it to an `own`, `lin` or unannotated parameter, returning it, `take`
of it, storing it in a container or a field, calling a method of it that
keeps `self`) is E1304 where it is written, whether the closure is called
once or many times: the closure only borrows the owner. A function that is
to consume a value takes it as a parameter.

```jac
obj Spot {
    has x: float = 0.0;
}

def settled(s: own Spot) -> float {
    return s.x * 2.0;
}

def read_through(f: &Callable[[], float]) -> float {
    return f();
}

def run -> str {
    s: own Spot = Spot(x=1.5);
    grow = lambda { s.x += 1.0; };
    grow();
    read = lambda -> float { return s.x; };
    got = f"{read()} {read_through(read)}";
    t = flow read_through(lambda -> float { return s.x * 10.0; });
    sent = wait t;
    return f"{got} {sent} {settled(s)}";
}

with entry {
    print(run());
}
```

```output
2.5 2.5 25.0 5.0
```

```jac
# expect: E1304 x2, E1306
obj Spot {
    has x: float = 0.0;
}

def settled(s: own Spot) -> float {
    return s.x * 2.0;
}

def read_after_the_move -> float {
    s: own Spot = Spot(x=1.5);
    read = lambda -> float { return s.x; };
    settled(s);
    return read();
}

def nested_after_the_move -> float {
    s: own Spot = Spot(x=1.5);
    def read -> float {
        return s.x;
    }
    settled(s);
    return read();
}

def returned -> Callable[[], float] {
    s: own Spot = Spot(x=1.5);
    return lambda -> float { return s.x; };
}
```

### Generators over an owner

A generator holds what its call lends it: a generator function or method
called with `&p` (or on an owner `p`, its receiver lent), and a call through
a function value whose result is a generator or an iterator, holds the loan
of `p` for as long as the generator is used, whatever it yields. A generator
expression that reads an owner borrows it as a closure does. An iterator a
builtin makes of an owner (`iter(xs)`, `enumerate(xs)`, `zip(xs, ys)`,
`map(f, xs)`, `filter(f, xs)`), a generator expression over one
(`(x * 2 for x in xs)`) and a `memoryview(b)` of one borrow it the same way,
as `&xs` would. So while the generator is still used, moving or deleting the
owner is E1304 and writing it E1303 (E1302 for a generator lent `&mut p`),
and the generator never outlives the owner (E1306). A `for` over such a
generator holds its loan for the loop. A generator's body is checked as any
function's: a borrow held across a `yield` stays held, and moving its owner
meanwhile is E1304.

```jac
obj Spot {
    has x: float = 0.0;
}

def settled(s: own Spot) -> float {
    return s.x * 2.0;
}

def values(s: &Spot) -> Generator[float, None, None] {
    yield s.x;
    yield s.x + 1.0;
}

with entry {
    s: own Spot = Spot(x=1.5);
    g = values(&s);
    first = next(g);
    second = next(g);
    scaled = list(s.x * float(k) for k in range(3));
    print(first, second, scaled, settled(s));
}
```

```output
1.5 2.5 [0.0, 1.5, 3.0] 3.0
```

```jac
# expect: E1304, E1303
obj Spot {
    has x: float = 0.0;
}

def settled(s: own Spot) -> float {
    return s.x * 2.0;
}

def values(s: &Spot) -> Generator[float, None, None] {
    yield s.x;
    yield s.x + 1.0;
}

def moved_while_read -> float {
    s: own Spot = Spot(x=1.5);
    g = values(&s);
    settled(s);
    return next(g);
}

def written_while_read -> float {
    s: own Spot = Spot(x=1.5);
    g = (s.x + float(k) for k in range(2));
    s.x = 4.0;
    return next(g);
}
```

### What a generator yields

A generator holds what its call lends it, so it may yield a value that
carries what its arguments, or a lent receiver, carry, where its items can
carry (a class that carries, or a function): `cursors` below yields structs
that borrow the text it is lent, and `readers` closures over the struct it is
lent. Each item carries what the call was lent, and a `for` loop, `next` or a
comprehension that takes one holds it to the same rule. `yield from` gives on
another iterable's items the same way, only what the generator was lent. A
generator that yields a borrow of its own local, or a closure over its own
owner, by `yield` or by `yield from`, is E1306: the local ends with the
generator, and an item taken from it would outlive it.

```jac
struct Cursor {
    has src: &str;
    has pos: int = 0;
}

def cursors(text: &str) -> Iterator[Cursor] {
    for k in range(len(text)) {
        yield Cursor(src=text, pos=k);
    }
}

def again(text: &str) -> Iterator[Cursor] {
    yield from cursors(text);
}

struct Meter {
    has n: int = 0;
}

def readers(m: &Meter) -> Iterator[Callable[[], int]] {
    yield lambda -> int { return m.n; };
    yield lambda -> int { return m.n * 10; };
}

with entry {
    text = "abc";
    print([c.src[c.pos] for c in cursors(&text)], [c.pos for c in again(&text)]);
    m = Meter(n=4);
    print([f() for f in readers(&m)]);
}
```

```output
['a', 'b', 'c'] [0, 1, 2]
[4, 40]
```

```jac
# expect: E1306 x3
obj Buf {
    has n: int = 0;
}

struct Lens {
    has b: &Buf;
}

glob kept: list[Lens] = [];

def lenses(b: &Buf) -> Iterator[Lens] {
    yield Lens(b=b);
}

def kept_by_a_loop(b: &Buf) {
    for l in lenses(b) {
        kept.append(l);
    }
}

def of_its_own -> Iterator[Lens] {
    a: own Buf = Buf(n=2);
    yield Lens(b=&a);
}

def of_its_own_given_on -> Iterator[Lens] {
    a: own Buf = Buf(n=2);
    yield from (Lens(b=&a) for _ in range(2));
}
```

### A method that keeps its receiver

A receiver with no ownership written is taken as the method's body uses
`self`: read, written, or kept. A method keeps `self` when it returns it (or
something it makes that holds it: a tuple, a list, an object), stores it in a
global, a field or a container that outlives the call, gives it to a
parameter that keeps what it is given, captures it in a closure or a
generator that outlives the call, or calls a method of `self` that keeps it.
Called on an owner, such a method takes the owner as a parameter with no
ownership written takes one: into managed storage, so the call is the owner's
last use, and reading the owner after it is E1301. Called on a managed object,
it shares the object, as any method does. A method called through an
interface keeps its receiver, since its body is not known. A receiver declared
`&` or `&mut` is lent for the call, and its body may not keep it (E1306).

```jac
obj Meter {
    has n: int = 0;

    def me -> Meter {
        return self;
    }

    def reader -> Callable[[], int] {
        return lambda -> int { return self.n; };
    }

    def peek(self: &Meter) -> int {
        return self.n;
    }
}

with entry {
    a = Meter(n=1);
    b = a.me();
    b.n += 1;
    m: own Meter = Meter(n=3);
    seen = m.peek() + m.peek();
    r = m.reader();
    print(a.n, seen, r());
}
```

```output
2 6 3
```

```jac
# expect: E1301, E1306
obj Meter {
    has n: int = 0;

    def me -> Meter {
        return self;
    }

    def lent_back(self: &Meter) -> Meter {
        return self;
    }
}

def read_after_kept -> int {
    m: own Meter = Meter(n=3);
    kept = m.me();
    return m.n + kept.n;
}
```

### Iterators over a borrowed struct

An iterator made from a borrowed struct carries the borrow, as a closure
does: a generator expression that names it, the generator a `yield` function
makes when it is lent the struct (a `&` or `&mut` parameter, or a struct's
`self`), and the result of a lazy builtin over either. A generator lent a
struct has the struct, not a copy: `counted` below changes the `Meter` the
caller lent, and the struct's own generator `raised` changes the struct it is
called on.

The iterator is consumed where it stands: by a `for`, a comprehension, a
builtin that takes its iterable only for the call (`list`, `tuple`, `set`,
`dict`, `frozenset`, `sum`, `min`, `max`, `any`, `all`, `sorted`, `len`,
`next`, `bytes`, `bytearray`, `str.join`, `bytes.join`, `list.extend`,
`set.update` and `set`'s other operations, `dict.update`), unpacking
(`f(*it)`), and a function that takes its iterable as `&`, as
`summed_in` does. A lazy builtin (`map`, `filter`, `enumerate`, `zip`,
`reversed`, `iter`) gives an iterator that carries what its arguments carry,
and so does a function of the standard library that is lazy (`itertools`'
functions, `heapq.merge`, `codecs.iterencode`), which takes its iterable and
its callable as `&` and is a generator or declares its result `&Iterator[T]`.
A function that consumes its iterable before it returns takes it as `&`:
`statistics`' functions, `functools.reduce`, `heapq.nlargest`,
`collections.Counter` and `deque`, `random.choice`, `fnmatch.filter`,
`shlex.join`, a file's `writelines` and their like.

```jac
struct Meter {
    has n: int = 0;

    def raised(xs: list[int]) -> Generator[int, None, None] {
        for x in xs {
            self.n += x;
            yield self.n;
        }
    }
}

def counted(m: &mut Meter, xs: list[int]) -> Generator[int, None, None] {
    for x in xs {
        m.n += 1;
        yield x + m.n;
    }
}

def summed_in(xs: &Iterable[int]) -> int {
    t = 0;
    for x in xs {
        t += x;
    }
    return t;
}

def offsets(m: &Meter, xs: list[int]) -> str {
    near = sorted(abs(x - m.n) for x in xs);
    scaled = list(map(lambda (x: int) -> int { return x * m.n; }, xs));
    return f"{near} {scaled} {summed_in(x + m.n for x in xs)}";
}

with entry {
    m = Meter(n=10);
    print(offsets(m, [3, 12, 8]));
    print(list(counted(&mut m, [1, 2])), m.n);
    print(list(m.raised([1, 2])), m.n);
}
```

```output
[2, 2, 7] [30, 120, 80] 53
[12, 14] 12
[13, 15] 15
```

The iterator lives no longer than the borrow: returned, stored in a field, a
global or a container, given to a parameter that takes it by value, or
yielded by another iterator, it is E1306. An iterator of carriers is itself a
carrier: a generator expression that yields closures carrying the borrow is
accepted where it is consumed, and `list(...)` of it (or `tuple`, `set`,
`frozenset`, `sorted`) is a list that carries the borrow, held in a local and
refused where it would escape. An item that a `for` loop, `next`, a
comprehension, an unpacking or a `match` takes from an iterable that carries,
and whose type can carry a borrow (a class that carries, or a function),
carries what the iterable carries: kept past what it borrows it is E1306, and
read after its owner is moved, E1304. So does a list, set or dict
comprehension of such items. For example, `items: list[&Buffer] = [buffers[i]
for i in range(n)];` keeps the owner borrowed when `buffers[i]` returns a
reference. This also applies to references stored as dictionary keys or
values and set members. An item whose type cannot carry (a number, a text,
an `any`) carries nothing, and neither does a comprehension of them.

```jac
struct Meter {
    has n: int = 0;
}

def stepped(m: &mut Meter, xs: list[int]) -> int {
    steps = list(lambda { m.n += 1; } for _ in xs);
    for step in steps {
        step();
    }
    return len(steps);
}

with entry {
    m = Meter();
    print(stepped(&mut m, [1, 2, 3]), m.n);
}
```

```output
3 3
```

```jac
# expect: E1306 x4
struct Meter {
    has n: int = 0;
}

glob kept: list[Iterator[int]] = [];

def keep(it: Iterator[int]) -> int {
    return len(list(it));
}

def given_back(m: &Meter, xs: list[int]) -> Iterator[int] {
    return (x + m.n for x in xs);
}

def stored(m: &Meter, xs: list[int]) {
    kept.append(map(lambda (x: int) -> int { return x + m.n; }, xs));
}

def handed(m: &Meter, xs: list[int]) -> int {
    return keep(x + m.n for x in xs);
}

def listed(m: &mut Meter, xs: list[int]) -> list[Callable[[], None]] {
    return list(lambda { m.n += 1; } for _ in xs);
}
```

### A struct that holds a borrow

A struct's field may be a borrow: `has src: &str;`. The field's type shows
it, and the struct then carries what the field borrows. It is made from what
it is lent (`Cursor(src=&text)`, or `Cursor(src=text)` of a `text` that is
itself a `&` parameter), its fields are read and its methods called as any
struct's, and a copy carries the same borrow.

If the field borrows a struct, reading it through a borrow reaches the
original struct. Reading it by value makes a copy. The same rule applies
to a generic field once its type parameter is known.

```jac
struct Meter {
    has n: int;
}

struct Reading[T] {
    has item: &T;
}

def projected[T](v: &T) -> &T {
    r = Reading[T](item=v);
    return r.item;
}

with entry {
    m = Meter(n=11);
    a: &Meter = projected[Meter](&m);
    print(a.n);
}
```

Here `r.item` lends the caller's meter. Returning `&r` would lend a local
and is refused (E1306). A shared borrow permits reading the meter. Assigning
`r.item.n` is E1320, calling a method that changes the meter is E1318, and
lending it as `&mut` is E1331. Assigning `r.item = &another;` on a writable
`r` changes which meter it borrows. Every source a value borrows must live
until its last use, including a borrow held in a later field or stored
through another name for the same object.

A field that borrows has no default, since there is nothing to borrow.
Omitting the argument in `Cursor()` is E1050. An object field borrowing
a struct must also be given a place to borrow. A default such as
`has item: &Meter = Meter(n=1);` is E1323. Arrays require plain data and
cannot hold structs that borrow (E1420). A `&mut` field of a
struct type is not built yet (E5090), and nor is any other place that would
hold a borrow of a struct as a copy of the value, where a write through it
would change the copy: a `&mut` field of a struct type in an object, and a `&`
or `&mut` of a struct as a list's, a set's or a dict's item, a tuple's item, in
a union or an optional, in an `any`, or as a type argument (`Box[&mut Gauge]`). Nor is a struct's
field that borrows a function (`has f: &Callable[[], int];`): a struct holds a function as a
[C function pointer](structs.md#c-function-pointers), and not as the closure it would be lent
(E5090); an object's field may (`obj Keeps { has f: &Callable[[], int]; }`). Natively and on wasm32 the field is the
reference it was lent, which no memory model counts; in a node and a cpython
space a struct is an object and the field holds the object it was lent. The
same programs are accepted and refused on every host, and print the same.

```jac
struct Cursor {
    has src: &str;
    has pos: int = 0;

    def peek -> str {
        return self.src[self.pos];
    }

    def step {
        self.pos += 1;
    }
}

struct Span {
    has start: Cursor;
    has end: Cursor;
}

def cursor_of(text: &str) -> Cursor {
    return Cursor(src=text);
}

def rest(c: Cursor) -> str {
    out = "";
    while c.pos < len(c.src) {
        out += c.peek();
        c.step();
    }
    return out;
}

with entry {
    text = "hello";
    c = cursor_of(&text);
    c.step();
    d = c;
    d.step();
    s = Span(start=c, end=d);
    print(c.peek(), d.peek(), rest(c), c.pos, s.end.pos);
}
```

```output
e l ello 1 2
```

A text a borrow field is given is lent, as an object is
([above](#borrows)): `words` makes a struct over a text made in each turn of
its loop and uses it there, and `fixed` returns one made of a literal, which
carries nothing.

```jac
struct Cursor {
    has src: &str;
    has pos: int = 0;
}

def words(n: int) -> list[str] {
    out: list[str] = [];
    for k in range(n) {
        word = "ab" * (k + 1);
        c = Cursor(src=&word);
        out.append(c.src);
    }
    return out;
}

def fixed -> Cursor {
    return Cursor(src="abc");
}

glob shown: str = "cd" * 2;

def through_a_local -> str {
    t = shown;
    c = Cursor(src=&t);
    shown = "x";
    return c.src;
}

with entry {
    print(words(3), fixed().src, through_a_local());
}
```

```output
['ab', 'abab', 'ababab'] abc cdcd
```

```jac
# expect: E1306, E1303, E1323 x2
struct Cursor {
    has src: &str;
}

glob shown: str = "ab" * 2;

def returned(n: int) -> Cursor {
    text = "ab" * n;
    return Cursor(src=&text);
}

def grown(n: int) -> str {
    text = "ab" * n;
    c = Cursor(src=&text);
    text += "x";
    return c.src;
}

def temporary(n: int) -> str {
    c = Cursor(src=&("ab" * n));
    return c.src;
}

def from_a_global -> str {
    c = Cursor(src=&shown);
    return c.src;
}
```

A list, a dict, a tuple or an optional of such structs carries what its
items carry, under the same rule: `cs: list[Cursor]` is held in a local,
grown, iterated and lent, and a function lent `text` returns
`[Cursor(src=text)]` as a `list[Cursor]`; extending a global list with it, or
putting one in a global dict or tuple, is E1306. A container of bare borrows is a type
of its own: `list[&Buf]`, `dict[str, &Buf]`, `set[&Buf]` and `tuple[&Buf, int]` hold borrows, and
carry what they borrow as a struct with a borrow field does. `xs: list[&Buf] = [a, b]` of `&`
parameters, a field `bufs: list[&Buf]` grown by a callee lent the owner, and a local list grown
and walked are each held no longer than their lenders (E1304 where the owner ends first, E1306
where the list is returned or kept past it). An item read from one is the value it borrows
(`xs[0].n`, `for b in xs`). A display takes the declared type: `ds: dict[str, &Buf] = {"a": p}`
and `ss: set[&Tag] = {p}` hold borrows as `xs: list[&Buf] = [p]` does. A `list[Buf]` is given or assigned where a `list[&Buf]` is declared
(its values are lent); a `list[&Buf]` given or assigned where a `list[Buf]` is declared is
E1306. A generic over each is two instances (`first(xs)` is `first[&Buf]`).

What it borrows bounds where it goes, as for any borrow: the owner is not
moved or changed while it is used (E1304, E1302, E1303), and it is not kept
past what it borrows (E1306).

```jac
# expect: E1306 x4, E1304
obj Buf {
    has n: int = 0;
}

struct Lens {
    has b: &Buf;
}

obj Shelf {
    has lens: Lens | None = None;
}

glob kept: list[Lens] = [];

def finish(b: own Buf) {
    print(b.n);
}

def stored(b: &Buf) {
    kept.append(Lens(b=b));
}

def shelved(s: Shelf, b: &Buf) {
    s.lens = Lens(b=b);
}

def leaves_a_local(s: Shelf) {
    b: own Buf = Buf(n=1);
    shelved(s, &b);
}

def returned -> Lens {
    b: own Buf = Buf(n=1);
    return Lens(b=&b);
}

def given(l: Lens) {
    kept.append(l);
}

def moved_while_held {
    b: own Buf = Buf(n=1);
    l = Lens(b=&b);
    finish(b);
    print(l.b.n);
}
```

### Views

An object with a borrow field (`has position: &Position`) is a view. It
carries what the field borrows, under the same rule, and is never bound
`own` (E1315), unless it also owns a value whose end runs code: then an
`own` local of it ends where its block ends, in the order of the block's
`own` locals, and that end is a use of what it borrows, so its lender moved
or deleted before the block's end is E1304.

```jac
obj Position {
    has x: float = 0.0;
}

obj RenderView {
    has position: &Position;
}

def open_view(p: &Position) -> RenderView {
    return RenderView(position=p);
}

def settle_at(p: own Position) -> float {
    return p.x * 4.0;
}

with entry {
    p: own Position = Position(x=1.5);
    v = open_view(&p);
    views: list[RenderView] = [RenderView(position=&p)];
    print(v.position.x, len(views));
    print(settle_at(p));
}
```

```output
1.5 1
6.0
```

## Owned fields and containers

- **A field may own its value**: `has next: own Cell | None`. A value is
  moved out of an owned field only by `take(place)`, which gives the value
  and leaves `None` there (E1316 otherwise), and two places are exchanged by
  `swap(&mut a, &mut b)`. The two places must agree in type and ownership.
  Both operations evaluate each field receiver once, in source order.
  If your module defines its own `swap`, use
  `import from jaclang.ownership { swap as exchange }` and call
  `exchange(&mut a, &mut b)` with the same type and ownership checks.
  The place `take` empties must be able to hold
  `None`: `take(c.v)` of an `int` field is E1319.
- **A container may own its elements**: `list[own T]`, `dict[str, own T]`.
  Overwriting an entry drops the old value at once, `pop` moves one out,
  and the rest drop with the container. On native targets the remaining
  elements drop from the last slot to the first, including when a generic
  field holds the collection. Each element releases its own fields before
  the next element drops. Reading an element leaves it in its slot, so
  moving it into another owner requires removing it first (E1317).
- **An owned container's items drop with it**: `xs: own list[Buf]` drops
  each `Buf` it holds where `xs` is dropped, and an owned object's fields go
  with it the same way, unless something else still holds them.
- **A field or a local with no ownership annotation is a managed place**, as
  a managed container's item is: storing an owner there seals it into managed
  storage, from where it is counted, as any managed value is, and dropped when
  its last reference goes. So is a value whose drop runs code (a Rust
  `HashSet`, a C++ `std::vector`): such a field or local need not be `own`,
  and an `own` binding does not take it back out of one, nor out of a call
  that may give one's value (E1637). `o.f = None`
  ends the field's value at once ([Ownership](ownership.md#values-whose-drop-runs-code-dropped-where-their-scope-ends)).
- A [packed list](packed-lists.md) of structs or narrow numbers stores each
  element inline. If `P` names a struct, write `list[P]`. Writing `list[own P]`
  gives E1521. A generic `list[own T]` can take either kind of list. For
  example, `items.pop()` moves out an owned class instance when `T` is a
  class and returns the stored value when `T` is a struct.

```jac
obj Cell {
    has v: int = 0,
        next: own Cell | None = None;
}

obj Stack {
    has head: own Cell | None = None;
}

def push(s: &mut Stack, v: int) {
    s.head = Cell(v=v, next=take(s.head));
}

def values(s: &Stack) -> list[int] {
    out: list[int] = [];
    cur: &Cell | None = &s.head;
    while cur is not None {
        out.append(cur.v);
        cur = &cur.next;
    }
    return out;
}

with entry {
    s: own Stack = Stack();
    for i in range(4) {
        push(&mut s, i);
    }
    t: own Stack = Stack();
    push(&mut t, 9);
    swap(&mut s.head, &mut t.head);
    print(values(&s), values(&t));
}
```

```output
[9] [3, 2, 1, 0]
```

`take` and `swap` work on any place, owned or not: `take(o.item)` of an
optional field, `swap(&mut p.a, &mut p.b)` of two fields,
`swap(&mut x, &mut y)` of two locals.

## What is rejected

```jac
# expect: E1302 x5, E1304 x2, E1306 x4, E1316, E1318, E1319, E1320, E1321, E1322, E1328
obj Buffer {
    has n: int = 0;
}

obj Pair {
    has inner: own Buffer = Buffer();
}

obj Link {
    has v: int = 0,
        next: Link | None = None;
}

def finish(b: own Buffer) {
    print(b.n);
}

def bump(b: &mut Buffer) {
    b.n += 1;
}

def two_mutable {
    a: own Buffer = Buffer();
    e1: &mut Buffer = &mut a;
    e2: &mut Buffer = &mut a;
    print(e1.n, e2.n);
}

def lent_mutably_while_shared {
    a: own Buffer = Buffer();
    r = &a;
    bump(&mut a);
    print(r.n);
}

def lend_back(b: &Buffer) -> &Buffer {
    return b;
}

def lent_mutably_after_a_join(flag: bool) {
    a: own Buffer = Buffer();
    b: own Buffer = Buffer();
    if flag {
        r = lend_back(&a);
    } else {
        r = lend_back(&b);
    }
    bump(&mut a);
    print(r.n);
}

def lent_mutably_while_an_earlier_turn_holds {
    a: own Buffer = Buffer();
    b: own Buffer = Buffer();
    r = lend_back(&a);
    for i in range(2) {
        bump(&mut b);
        print(r.n);
        r = lend_back(&b);
    }
}

def moved_while_borrowed {
    a: own Buffer = Buffer();
    r = &a;
    finish(a);
    print(r.n);
}

def both(r: &Buffer, m: &mut Buffer) {
    m.n = r.n + 1;
}

def lent_twice_in_one_call {
    a: own Buffer = Buffer();
    both(&a, &mut a);
}

def deleted_while_borrowed {
    a: own Buffer = Buffer();
    r = &a;
    del a;
    print(r.n);
}

def borrow_returned -> Buffer {
    a: own Buffer = Buffer();
    v: &Buffer = &a;
    return v;
}

def returned_through_a_call -> Buffer {
    a: own Buffer = Buffer();
    return lend_back(&a);
}

glob held: list[Buffer] = [];

def lent_kept(b: &Buffer) {
    held.append(b);
}

def field_moved(p: own Pair) -> own Buffer {
    b: own Buffer = p.inner;
    return b;
}

def from_managed -> Link | None {
    head = Link(v=1);
    cur: &Link | None = &head.next;
    return cur;
}

def shared_to_mut {
    a: own Buffer = Buffer();
    bump(&a);
}

obj Counter {
    has n: int = 0;

    def inc {
        self.n += 1;
    }
}

def unlink(l: Link) {
    l.next = None;
}

def bumped(c: &Counter) {
    c.inc();
}

def taken(l: &mut Link) {
    v = take(l.v);
    print(v);
}

def assigned(l: &Link) {
    l.v = 3;
}

def cut(head: Link) -> Link | None {
    cur: &Link | None = &head.next;
    head.next = None;
    return cur;
}

def cut_by_call(head: Link, other: Link) -> Link | None {
    cur: &Link | None = &head.next;
    unlink(other);
    return cur;
}
```

| Code | Meaning |
|---|---|
| E1302 | A second mutable borrow while one is live (made on any path that reaches it), a read of what a live `&mut` borrow lends other than through it, or a change to what a `&mut` loop lends. |
| E1303 | The owner is changed while a shared borrow of it is live. |
| E1304 | A borrow is used after its owner went out of scope, was moved or was deleted. |
| E1306 | A value that carries a borrow reaches a place that outlives what it borrows: returned or yielded (but what it was lent, from a function whose result or items carry), stored outside its function's locals, or given to a parameter that may keep it. |
| E1315 | A view that owns nothing whose end runs code is bound `own`. |
| E1316 | An owned field is moved out without `take()`. |
| E1317 | An owned container element is moved into another owner in place. |
| E1318 | A method that changes its object is called through a shared borrow. |
| E1319 | `take()` of a place that cannot hold `None`. |
| E1320 | A field is assigned through a shared borrow. |
| E1321 | A field is written while a borrow reads through it. |
| E1322 | A call may write a field while a borrow reads through it. |
| E1323 | A borrow starts at what nothing holds while it is used: a temporary, or a global that can change. |
| E1328 | `&x` is lent to a `&mut` parameter. |
| E1330 | `&mut` of a scalar, which is copied. |
| E1331 | A shared borrow is lent on mutably. |

## Differences from Python and the reference design

- Python has no borrows: passing an object passes a counted reference, which
  is what passing an unmarked binding does here.
- A prefix `&` is always a borrow, however it is spaced (`& x`, `&(x)`).
