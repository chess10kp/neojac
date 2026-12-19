---
description: What neojac port makes of each C++ construct - the Jac it becomes, and what remains to translate.
keywords: port c++, porting C++, C++ to Jac
---
# Porting C++

`neojac port` translates a C++ source file into a Jac module that behaves as the file does.
This page is what port translates of C++ beyond
[C](port-c.md), whose mapping a C++ file's functions, statements and expressions follow. It is
printed from the table the translation itself reads (`neojac port --mapping c++`).

For unsupported constructs, [port](../toolchain/port.md) keeps the source in place
and writes a draft where it can. Each unresolved marker blocks compilation (E4057).
Use `--strict` to refuse incomplete translations without writing drafts.

| C++ | Jac |
|---|---|
| `template<class T> concept Small = sizeof(T) <= 4;`, `template<Small T> int f(T);` | Clang checks the constraint and selects the function for each call. The concept declaration needs no runtime binding. |
| `Small<int>` or `Small<T>` in an instantiated function | The boolean Clang computed for the type on that target. |
| `requires(T v) { v.size(); }` in an instantiated function | Clang's boolean result for those requirements. The expressions are never run. |
| `sizeof...(args)` in a function template | The number of arguments in the pack for this specialization, as computed by Clang |
| `struct Cursor { enum Direction { forward, reverse }; Direction dir; };` | `comptime Cursor_Direction_forward: u32 = 0;`, `comptime Cursor_Direction_reverse: u32 = 1;` with the underlying integer type Clang assigns. Each use names the same declaration, including when another class or a scoped enum reuses the name. |
| `std::set<Peg *, ByRank> pegs;` and `std::vector<Peg *> loose;` of the file's own classes, `ByRank` a comparator class: `pegs.insert(p)`, `pegs.insert(pegs.end(), p)`, `pegs.erase(p)`, `pegs.find(p) != pegs.end()`, `pegs.count(p)`, `loose.push_back(p)`, `size()`, `empty()`, `clear()`, `new std::vector<Peg *>()` | A Jac list, `has pegs: list[Peg] = [];`; a set's list kept sorted by its comparator's function, using `jaclang.ordered` with fresh import names as needed (`sorted_put(self.pegs, p, ByRank);`, `sorted_drop`, `sorted_has`), a vector's the list's own (`loose.append(p)`, `len(loose)`, `loose.clear()`); a pointer or a reference to one is the list. An iterator of a set used other than against `end()`, a copy, and every other member are refused |
| `std::vector<bool> bits(6, false);`, `bits[3] = true;` | The element proxy has its public type `std_vector_reference[bool]` and writes through to the packed bit. Copies borrow the same vector. Jac rejects saving a proxy from a temporary vector or clearing the vector before the proxy's last use. A braced initializer list of booleans has contiguous `bool` storage. |
| `std::vector<Entry> es;` of a class of the file held by value: `es.reserve(n)`, `es.push_back(Entry(3))`, `ms.push_back({"ab", 3})`, `es.push_back(std::move(e))`, `es[0].key`, `for (Entry &e : es)`, `es.size()` | The class is an `obj` of the run and the vector a list of its objects, `es: list[Entry] = [];`. `es.reserve(int(n))` makes room without changing its length. `es.append(Entry(3))` where the object is made as it is added, a braced list that initialises a record of the file as an aggregate, bare or named by its class (`ms.push_back(Mark{"ab", 3})`), or names a constructor that is not `explicit` included (`ms.append(Mark(tag=std_string.make_ptr_i8(ptr[i8]("ab")), key=3, on=True))` of `struct Mark { std::string tag; int key; bool on = true; }`, a member the list leaves out given its initializer). For `frames.emplace_back(rows, n);`, Jac writes `frames.append(Frame(rows, n));` when Clang confirms that the local constructor takes those integers or pointers by value and the arguments have no side effects. The call `es.append(e)` transfers a local on its last use. For an aggregate with an implicit move and destructor whose fields are scalars, standard strings or vectors with their default policies, the vector becomes `list[own Entry]` and the element keeps its owned fields alive. A later use of the source or of a reference to one of its fields prevents the transfer. A loop must make a fresh source on each iteration. The remaining operations become `es[0].key`, `for e in es`, `len(es)`. An item added other than as an object made there or a local moved there, any other braced list, a loop variable that copies the item, `std::find` over it and a copy of the vector are refused |
| `std::deque<Turn> ts;` of a class of the file, as a vector of them: `ts.push_front(Turn("c", 3))`, `ts.front()`, `ts.back()`, `ts.pop_front()`, `ts.pop_back()`, `other.swap(ts)` | A list, as a vector's: `ts.insert(0, Turn(ptr[i8]("c"), 3));`, `ts[0]`, `ts[len(ts) - 1]`, `ts.pop(0);`, `ts.pop();`, `swap(&mut other, &mut ts);`; the vector's members as the vector's rows say. `front` and `back` of a list an expression with side effects gives, and a swap in a file that names `swap`, are refused |
| `std::vector<Peg *>::iterator it = std::find(v.begin(), v.end(), p); if (it != v.end()) v.erase(it);` | The iterator is an index found by identity, `it: int = found_at(v, p); if it != len(v) { v.pop(it); }`: it names the element the iterator does wherever C++ keeps the iterator valid |
| `std::unique_ptr<Lot> a = std::make_unique<Lot>(k);` of a class the file declares, whatever it holds (`std::unique_ptr<Job> p(new Job{k});`, or `new Job(k)` as C++20 makes an aggregate, of a struct with no destructor too): `a->count()`, `(*a).n`, `a.reset()`, `a.reset(new Lot(4))`, `a == nullptr`, `if (a)`, `Lot *seen = a.get();`, `std::move(b.lot)`, `std::unique_ptr<Lot> d(c.lot.release());`, a member `std::unique_ptr<Lot> lot;`, a parameter `const std::unique_ptr<Lot> &p`, `std::unique_ptr<Lot> &p` and `std::unique_ptr<Lot> p`, a result `std::unique_ptr<Lot>` | The object's one owner or None, `a: own Lot \| None = Lot.make(k);` (`std::make_unique` of a class that declares no constructor its literal, the values in its fields' order and the fields left out given theirs, `p: own Job \| None = Job(unit=k);`): `a.count()`, `a.n`, `a = None;`, `a = Lot.make(4);`, `a is None`, `if a is not None`, `seen: &mut Lot \| None = &mut a;` (a borrow, which owns nothing), `take(b.lot)` (which leaves None), `d: own Lot \| None = take(c.lot);`, `has lot: own Lot \| None = None;`, `p: &Lot \| None`, `p: &mut Lot \| None` (given `&b.lot`, `&mut b.lot`) and `p: own Lot \| None`, `-> Lot \| None`. A deleter of its own, one given to a function that stays C++, one a reference parameter reaches moved, released, assigned or reset (the owner is the caller's), `swap`, `get_deleter`, `release()` whose pointer no `std::unique_ptr` takes, and an assignment, a comparison or a `reset` other than those are refused. Where `get()` exposes the pointer of a static owner, including an item in a global vector, the class and its owner stay native. A Jac borrow cannot start at mutable global storage |
| `std::unique_ptr<Base> p = std::make_unique<Mine>(n);` or the same conversion as a function argument, where the source defines Mine and a header declares Base | The constructor of `std_unique_ptr[Base]` that takes ownership receives `Mine(n)`. The native owner keeps the Jac subclass alive for virtual calls and destroys it once. Both pointers must use their default deleters |
| `std::vector<std::unique_ptr<Job>> v;` of a class the file declares: `v.push_back(std::move(p))`, `v.push_back(std::make_unique<Job>(k))`, `v.size()`, `for (auto &j : v) s += j->unit;`, `v[1]->unit` | A list of the objects' owners, `v: list[Job \| None] = [];`: `v.append(take(p));`, `v.append(Job(unit=k));`, `len(v)`, `for j in v { s += j.unit; }`, `v[1].unit`. An item added other than another owner moved, a `new`, a `release()` or `nullptr` is refused. A view from `p.get()` can follow its object into a fresh vector or a receiver's owned vector field. A helper may forward the move if its definition proves that it appends the owner. Growing the vector preserves that view, but may invalidate a reference to a vector slot. An opaque call that takes an owner has no such proof and leaves an unresolved site, or a refusal with `--strict` |
| `return item->label.c_str();` from an object held by a private vector of unique owners | A borrowed `&ptr[i8]` can outlive the lookup when all appends transfer independent owners and nothing can change the string or remove its owner. A private exit hook may clear the vector if its sole use registers it with C's `atexit` at startup. Another call, an escaped hook or an earlier clear invalidates that proof. Each conditional result needs its own lifetime proof. A mutable global's `name.c_str()[0]` can be read immediately. Saving the pointer in a local or returning it is refused because Jac cannot guarantee the borrow ends before the next mutation. |
| `for (Peg *p : pegs) { }` over a set or a vector port writes as a list | `for p in sorted_walk(pegs, ByRank) { }`, each step the next after `p` in the order, as a set's iterator goes on past an element inserted or erased while it walks; `for p in loose { }` over a vector's |
| `auto all = [this] { return done == count; }; moved.wait(held, all);` on a standard condition variable | The waiting thread calls the Jac predicate through `std::function<bool()>`. Clang selects the matching wait overload. The predicate takes no arguments and returns `bool`. Its closure must be trivially copyable, with a const call operator and a trivial destructor. A mutable predicate is refused because sharing its state would change the effect of copying it |
| `for (Job &job : jobs) { pool.async([&] { ... }); }` just after a local `llvm::StdThreadPool` is constructed, immediately before `pool.wait()` or the block ends | A synchronous batch on that pool takes the task on loan. A vector of objects supplies an index for each task. For a loop copying a plain item from an `llvm::SmallVector`, `pool.async([&, item] { ... })` copies the item at submission. The callback runs on a worker and the submitting thread releases Jac until all workers finish. Only sources built without C++ exceptions can use this binding. |
| `class C { int n; public: C(int n) : n(n) { } int get() { return n; } };` | `struct C { has n: i32 = 0; static def make(n: i32) -> C { made: C = C(); made.n = n; return made; } def get -> i32 { return self.n; } }`: a C++ object is a value, as a Jac struct is, and a struct is made from its fields |
| `int C::get() { return n; }`, defined outside its class | `def get -> i32;` in the struct, and `impl C.get -> i32 { return self.n; }`. Ordinary methods named `init` and `postinit` use escaped member names. A method named `make` keeps its own overloads. The generated constructor uses a free name. |
| `Bin::Bin(int n) : room(n) { }`, a constructor defined outside its class | `static def make(n: i32) -> Bin;` in the struct and `impl Bin.make(n: i32) -> Bin { ... }`; of a class written as an `obj`, `def init(n: i32);` and `impl Bin.init(n: i32) { ... }` |
| `Money operator+(Money o) const`, `bool operator==(Money o) const`, `int operator[](int i) const`, `int operator()(int k) const`, `explicit operator bool() const`, of a class of the file; `a + b`, `-a`, `a == b`, `b < a`, `c[0]`, `a(3)`, `if (a)` | `def __add__(o: Money) -> Money`, `def __eq__(o: Money) -> bool`, `def __getitem__(i: i32) -> i32`, `def __call__(k: i32) -> i32`, `def __bool__ -> bool`; `a + b`, `-a`, `a == b`, `b < a`, `c[0]`, `a(3)`, `if bool(a)`: a member operator is the Jac operator method of its meaning (`+ - * / %`, `== != < <= > >=`, `& \| ^ << >>`, unary `- + ~`, `[]`, `()`, `bool`). One whose result is a reference a caller may write through, one the class overloads, and `->`, unary `*` and `&`, `=`, `++`, `--`, `!`, `+=` and the other compound assignments, a conversion to what is no `bool` and `new` are refused |
| `inline constexpr Opt operator\|(Opt a, Opt b) { ... }` and `static Pt operator+(Pt a, Pt b)` outside any class, of the file; `o \| Opt::Wide`, `a + b` | `def op_or_u32_u32(a: u32, b: u32) -> u32 { ... }`, `def op_add_Pt_Pt(a: Pt, b: Pt) -> Pt`; `op_or_u32_u32(o, Wide)`, `op_add_Pt_Pt(a, b)`: an operator that is no member is a function, named as the interface names a library's operator, `op_` and the operator's word, then each parameter's type, and each use of it a call; one a header of the module defines, which stays C++, is called by the name its interface binds |
| `if (Item *it = find(k)) { ... }`, `if (int n = count(); n > 2) { ... }`, `switch (int s = next(); s) { ... }`, `while (int v = next()) { ... }`, `for (int i = 0; int v = at(i); ++i) { ... }` | `do { it: Item \| None = find(k); if it is not None { ... } }`, `do { n: i32 = count(); if n > 2 { ... } }`, `do { s: i32 = next(); switch s { ... } }`: what the statement declares, in a block of its own around it that ends where the statement ends, as C++ ends its scope; a `while`'s, in the loop's block, made again on each pass, `while True { v: i32 = next(); if not v != 0 { break; } ... }`. A `for` test declares its variable on each pass too and keeps it in scope through the step, including after `continue`. |
| `auto [a, b] = s;`, `auto &[x, y] = s;` of a struct, `for (auto &[k, v] : pairs)` over `std::pair`s | `a_b: Corner = s;` and `a_b.x` wherever `a` is named, `x_y: ptr[Corner] = addressof(s);` and `x_y[0].y` for `y`, `k_v: std_pair[i32, i32] = __begin1.op_deref();` and `k_v.first`, `k_v.second`: a structured binding is a variable, named by its names, of what C++ binds, and each name the member it binds, as C++ names it. Taking its address or passing it by reference uses that member's storage, including for a pair or a class that stays in C++. For `std::tuple`, `auto &[x, y] = t;` refers to elements of `t` through `std::get<0>` and `std::get<1>`. With `auto [x, y] = t;`, the names refer to elements of the copy. A user-defined `get<N>` might have side effects, so a binding that would repeat its call is refused. |
| `for (int sq : tally::Steps(3)) { ... }` over a library's class whose iterator is a class, `for (const int &v : row) { ... }` over one whose `begin()` and `end()` are pointers, `for (auto &ch : reason) { ... }` over a `std::string` | `__range1: Steps = ...; __begin1: own iterator = __range1.begin(); __end1: own iterator = __range1.end(); for __begin1 = __begin1 while __begin1 != __end1 with __begin1.op_inc() { sq: i32 = __begin1.op_deref(); ... }` and `__end1: ptr[i32] = __range1.end(); for __begin1 = __range1.begin() while __begin1 != __end1 with __begin1 += 1 { v: ptr[i32] = __begin1; ... }`: the loop C++ defines a range `for` as, the range bound once, its begin and end, owners of a library's iterator class, the iterator's own `!=` (the operator, which check binds to the function C++ calls), `*` and `++` as the interface binds them, or a pointer's; over a `std::string` or a standard container (a `std::set<Node *>` field of a class that stays C++'s, `Node` a struct of a namespace), the iterator is the public member type of the container libc++ makes it for, `std_set_iterator[ptr[Node]]`, a `std::string`'s the one class a vector of its characters has, `std_vector_iterator[i8]`, and a variable that is a reference is the item's place, `ch: ptr[i8] = __begin1.op_deref_at();`, through which `ch = '_'` writes `ch[0] = 95`; a range port writes as a list or an array is the loop above |
| `for (int s : {next(), next()}) { ... }` over a temporary initializer list of integers, floating point values, booleans or raw data pointers | Jac initializes one fixed array in source order before the first iteration. Its pointers delimit the range. Clang's loop variable reads, converts or takes a reference to each item. |
| `for (const Entry *p : {gate.when, gate.also}) { ... }` over pointers to a class that stays in C++ | Jac evaluates each pointer once in source order before entering the loop. The loop visits those saved pointers, including nulls, even if its body changes the original fields. |
| `static const int steps[] = {1, 2, 3}; for (int s : steps) { ... }`, a range `for` over an array | `for was_1 = 0 while was_1 < 3 with was_1 += 1 { s: i32 = steps[was_1]; ... }`: an index over the array, each pass's variable its item, as C++ steps a pointer from the first item to past the last; a variable that is a reference through which the body may write the item is refused |
| `auto it = items.find(Piece(x)); if (it != items.end()) items.erase(it);` on a native `std::set<Piece, Before>` | The iterator borrows the set. The temporary lookup key can be destroyed before the comparison. Erase can be the iterator's last use. Jac rejects later reads through the erased iterator or its copies. A cursor proven to be on an earlier node remains valid. |
| `for (auto it = m.begin(); it != m.end(); ++it) { ... }` over a `std::unordered_map<std::string, int>` | `it: own std_unordered_map_iterator[std_string, i32] = m.begin_(); while it != m.end_() { ... it.op_inc(); }`: a local a `for`'s init declares is written as a statement's local is, so an iterator of a class the standard library keeps to itself is the public member type the container names it by |
| `tally::Peg ps[3] = {tally::Peg(1), tally::Peg(2), tally::Peg(3)};`, `ps[1] = tally::Peg(5);`, `tally::Peg one = ps[2];`, `tally::Maybe<int> ms[3] = {tally::Maybe<int>(true)};`, `ms[i].IsJust()`, of a library's class C++ copies and ends as plain bytes (trivially copyable and trivially destructible, as `v8::Local<v8::Value>` is) | `ps: array[Peg, 3] = array[Peg, 3](Peg.make(1), Peg.make(2), Peg.make(3));`, `ps[1] = Peg.make(5);`, `one: own Peg = ps[2].__copy__();`, `ms: array[Maybe[i32], 3] = array[Maybe[i32], 3](Maybe[i32].make_bool(True), Maybe[i32](), Maybe[i32]());`, `ms[i].IsJust()`: the objects' bytes held in place, as C++ lays them out; an item read is a copy of its bytes, a store copies the object's bytes in, and an item the source leaves to the default constructor is made by it |
| `int count __attribute__((guarded_by(mu)));` in a class or struct | A port notice names the guard Clang reads on `count`, including one supplied by a macro. A comment keeps it where the project keeps comments, or in the module's notes where `[fmt] notes = true`. The attributes `guarded_by`, `pt_guarded_by`, `guarded_var` and `pt_guarded_var` describe the locking discipline to Clang's static analysis. The same applies to capabilities on classes and to lock requirements, acquisitions and releases on their methods, constructors and destructors. Jac preserves the calls that acquire and release locks. It neither checks the locking discipline nor acquires a lock on the strength of a note. |
| `Piece row[3];` in a class written as an `obj`, each `Piece` owned by the array and constructed by default, with calls such as `row[i].add(2);` | `has row: list[own Piece];` with `self.row = [Piece.make() for _ in range(3)];` in the constructor, or `Piece()` for an implicit constructor. Each item is made once, in order, at the field's turn. `self.row[i].add(2);` calls the method on that item. At destruction, `while len(self.row) > 0 { self.row.pop(); }` ends the items in reverse order. A copy of the containing object, an explicit array initializer or a use other than an indexed method call is refused. For elements represented as Jac objects with native members, the field holds a list of distinct objects. Indexed field access is allowed and each object with a destructor receives `destroy()` in reverse order. |
| `Sink *slots[2] = {a, b}; replace(slots);` where a C++ function takes `Sink **` and `Sink` stays in a C++ header | `slots: array[ptr, 2]` holds the native addresses. `replace(addressof(slots));` gives the callee the same slots the caller reads and writes. A read after the call wraps the current pointer as a view of the object, or yields `None` for null. Pointer assignment leaves ownership of the objects unchanged. |
| `Spanned *ss[3] = {a, b, a};`, `ss[2] = c;`, `ss[i]->k`, `for (Spanned *s : ss)`, `Spanned *gaps[3]; gaps[1] = nullptr;`, `Spanned *short_[2] = {a};`, `static Spanned *kept[2];`, `Spanned *held[2];` in a class: a local, a global or a field of a class port writes as a Jac class, an array of pointers to objects of a class port writes as an `obj` | `ss: list[Spanned] = [a, b, a];`, `ss[2] = c;`, `ss[i].k`, a loop over its items, `gaps: list[Spanned \| None] = [None, None, None];`, `short_: list[Spanned \| None] = [a, None];`, `glob kept: list[Spanned \| None] = [None, None];`, `has held: list[Spanned \| None] = [None, None]`: a Jac list of the objects, its item `\| None` where it can hold a null as a pointer to an object can (declared with no value, a null or a short initializer, a null stored), where its every use is an index or a range `for`; one given to a function, whose address is taken or that `sizeof` sizes, and a field copied with its object, are refused, saying which |
| `tally::pegs_raise(&ps[1], 1, 10);`, `tally::pegs_raise(ps, 3, 1);`, `tally::pegs_total(3, ps)`, `tally::pegs_total(1, &ps[2])`, of an array of a library's class C++ copies and ends as plain bytes, where the library's function takes `Peg *` (`pegs_raise`) or `const Peg *` (`pegs_total`) | `pegs_raise(&mut ps[1], 1, 10);`, `pegs_raise(&mut ps[0], 3, 1);`, `pegs_total(3, &ps[0])`, `pegs_total(1, &ps[2])`: the address an array decays to is a borrow of its first item, and an item's address a borrow of that item, `&` where the pointer is to `const` and `&mut` otherwise; a borrow of an item is the object where it lies, with no copy, so the library reads the items that follow it and what it writes is in the array |
| `tally::Peg *first = ps;`, `tally::Peg *item = &ps[1];` when the array holds the objects in place | `first: Peg = addressof(ps[0]);`, `item: Peg = addressof(ps[1]);`. Each handle refers to the array slot, so a later `ps[1] = Peg.make(5);` is visible through `item`. The array must outlive the handle. |
| `std::size(ps)`, `tally::count_of(ps)` of a library's `template <class T, unsigned long N> constexpr unsigned long count_of(const T (&)[N])`, node's `arraysize(argv)`: a call Clang folds to an integer, given an array | `u64(3)`: the number at the call's type, as a folded `sizeof` is, and nothing of the call asked of the library's interface; a call Clang folds that is given no array, `f(2)`, stays the call |
| `x << n`, `x <<= n` with a signed left operand | `wrapping_shl(x, n)` shifts at the width of the promoted operand. In C++20, shifting into or past the sign bit wraps. A compound assignment converts the result back to the destination type. |
| `namespace geo { int sides(); }`, a namespace with no name, `using namespace geo;` | `def sides -> i32`: a namespace's declarations are the module's own names, as Clang resolved each use. `using` writes nothing. Classes, free functions and variables defined in different namespaces of one file can share a name. Port joins the parts of a qualified name with `_` and adds a number if that name is taken. Overloads in one namespace keep a common stem. A function or variable with C linkage keeps its unqualified name. An externally linked namespace variable keeps Clang's target symbol with `@link_name` on its `glob` in `import from c`. A mutable inline number or pointer with ordinary static storage stays in its header. The C++ interface takes its address so Jac and C++ share the same definition. For a mutable inline record, Jac uses its qualified C++ address or class reference. Each use of a `thread_local` record selects the calling thread's instance. Static and thread-local objects remain owned by C++. A constant read by value (`static const Kind first = put;`) keeps its header's name. For an enum the interface gives the underlying number and the read is `Kind(first)`. A static data member of a retained class with a new initializer outside its class (`int Poly::made = 0;`) is refused |
| `using Count = long;`, `typedef Tally Held;` at file scope, in a class or in a function | The type it names, as a typedef's: `Held t = {i};` is `t: Tally = Tally(count=i);`, and `Count total = 0;` is `total` of `long`'s type; the alias itself writes nothing |
| `struct Totals { struct Line { int count; }; };`, a nested class | `struct Line { ... }` before `struct Totals { ... }`: a record of the module by its own name |
| `struct Strip { int lo; int hi; };` declared in a function | `struct Strip { ... }` of the module, by its own name, before the function: C++ lets it name nothing of the function but types, statics and enumerators, so it captures nothing; one whose name the module already declares, another function's class among them, is refused, and so is its use of a `static` local or an enumerator of its function |
| `friend class Statement;` | Nothing: a Jac module's classes reach each other's members |
| `int size() const` on a class ported as an object | `def size(self: &Bag) -> i32`. The shared receiver lets another `const` method call it through a borrowed object |
| `virtual ~Shape() { ... }` of a class with virtual functions | `def destroy { ... }`, which ends with `super.destroy();` where the base declares a destructor: C++'s destructor, run where `delete` runs it |
| `Shape *s = new Square(2.0);` of a class with virtual functions, or of one the run makes with `new` anywhere; `int *xs = new int[n];`, `new int[n]()`, `new int[n]{}`; `std::tm *t = new std::tm;`, `int *n = new int(k * 2);` | `s: Shape = Square(2.0);` (`s: dyn Shape = Square(2.0);` where `Shape` is an interface): the object, which Jac counts and frees when nothing holds it; `xs: ptr[i32] = ptr[i32](op_new_array_items(u64.wrap(n), u64(4), False));` asks `libcxx` to check the array size before calling C++'s replaceable `operator new[]`. Empty parentheses and braces pass `True` to initialize each number or pointer to zero. Lists with explicit element initializers stay C++. `t: ptr[tm] = ptr[tm](op_new(u64(56)));`, `n: ptr[i32] = do { was_1: ptr[i32] = ptr[i32](op_new(u64(4))); was_1[0] = k * 2; was_1 };`: C++'s own `operator new`, for one number, pointer or C record, which a value given is stored in (a C record's initializer is refused) |
| `p->Box::~Box();` and `new (at) Box(n);` for a class a retained C++ header defines | `Box.__neojac_end_as(p);` ends the object without releasing its storage. `p->~Box();` calls `Box.__neojac_end_at(p);` and keeps virtual dispatch. For the standard placement operator, `destination: ptr = at;` precedes the constructor arguments. `disown(Box.make(n, __neojac_at=destination))` returns a borrowed view. The caller still controls storage and the replacement's lifetime. |
| `new (at) int[n]()`, `::new (at) Box[n]` with the standard placement operator | The count is evaluated before the address, each once. `op_place_array_i32(count, destination, True)` starts the lifetime of the integers in the caller's storage and zeroes them. `Box.__neojac_place_new_array(count, destination)` calls the retained C++ class's constructors in order. A throwing constructor destroys the earlier elements in reverse order. The caller owns the storage and ends the elements of a completed array. A flexible array of class objects at the end of a retained C++ class lends its address for this construction. The owner must have allocated room for every element. |
| `Box *items = new Box[n];`, `items[i].put(5);`, `delete[] items;` for a class a retained C++ header defines | `Box.__neojac_new_array(u64.wrap(n))` and `Box.__neojac_delete_array(items);`. Only the requested operations are bound. C++ allocates the array, initializes each element and destroys them in reverse order. `new Box[n]()` and `new Box[n]{}` keep value initialization, `::new` and `::delete[]` keep global allocation and deallocation, and an allocator that can return null gives `Box \| None` |
| `delete s;`, `delete[] xs;`, `delete t;` of a C record or a number | `s.destroy();` where the class or a base declares a destructor, and nothing where none does; `op_delete_array(ptr(xs));`, C++'s own `operator delete[]`; `op_delete(ptr(t));`, C++'s own `operator delete`, of one number, pointer or C record |
| `auto agent = new Legacy(); g_agent = agent; return std::unique_ptr<Agent, Agent::Deleter>(agent);` and `std::string *text = new std::string("four"); ... delete text;`, of a class that stays C++'s (a library's, or one a header of the module declares); `return std::make_unique<Data>(k, 2);` and `return std::unique_ptr<Data>(new Data(k, 2));` of such a class `Data`, in a function that gives a `std::unique_ptr<Base>` of its base | `agent: own Legacy = Legacy.make();`, `g_agent = addressof(agent);`, `return std_unique_ptr[Agent, Deleter].make_Agent(agent);` and `text: own std_string = std_string.make_ptr_i8(ptr[i8]("four")); ... del text;`: the object's one owner, never held. A pointer to it kept meanwhile is its handle, `addressof(agent)`, which owns nothing; a parameter that takes the object (a `std::unique_ptr`'s or a `std::shared_ptr`'s constructor from a pointer, `reset`, an `impl`'s `own`) is given the owner, and `delete` is `del`. `std::make_unique` of the class is the standard template's instance, imported from `libcxx` and made in the module's own unit, `std_make_unique_T1[Data, &mut i32, i32](addressof(k), 2)`, and the pointer given as its base's is the converting constructor's instance, `std_unique_ptr[Base].make[Data, std_default_delete[Data], None, None](std_unique_ptr[Data].make_Data(Data.make(k, 2)))` |
| `std::make_unique<Data>(n, mode)` where the local `mode` has type `enum class Mode : unsigned short` and the constructor takes `Mode&` | `mode: u16 = Mode.plain.value;` stores the underlying integer. The call passes `addressof(mode)` and a later read uses `Mode(mode)`, including any change the constructor made through the reference. |
| `template<class... Args, std::enable_if_t<(sizeof...(Args) == 2), int> = 0>` on a static member called with two const int references | `Setup.Build[&i32, &i32]` names the deduced arguments. Clang checks the trailing constraint when it instantiates the member. |
| `slot.reset(Factory::create(n));`, where a retained C++ function returns a class pointer by value and the receiving parameter takes ownership | `slot.reset(adopt(Factory.create(n)));` transfers the result directly, including a null pointer. A pointer returned by reference or tied to a receiver or argument by Clang's lifetime rules cannot be adopted this way. |
| `void Pool::save(Job *p) { if (reject) { delete p; p = nullptr; } slot = p; }` with a retained C++ class | A member taking a raw handle keeps it as `p: Job \| None` when ownership depends on the path. Only the rejecting path runs `adopt(p);` before clearing its local handle. An unconditional final delete takes an `own` parameter and uses `del`. |
| `Job *p = nullptr; make_copy(source, &p); delete p;` with a retained C++ function | Jac passes the address of the pointer slot. Clang follows writes through direct calls to helpers with visible bodies, including helpers taking `Job*&`. A qualified call such as `s.Source::make(out)` uses the named implementation, even if the object overrides it. When Clang proves which virtual method a concrete receiver calls, port uses that implementation's output contract both at the call site and inside a retained helper. A fresh allocation can be adopted even if the call borrows an input. A forwarded pointer keeps its original ownership. A pointer to static storage or a receiver field cannot be adopted (E1334). A body that only reads the slot preserves its previous ownership. If no body is available, dispatch is unresolved or the slot escapes, the pointer may borrow hidden storage. Jac rejects adoption even when the slot is the only argument. E1334 names the call that may have written a borrowed pointer into the slot. |
| `const Job *p = box.job; p->read(); delete p;` with a retained class pointer | `raw: Job \| None = box.job; p: &Job \| None = raw;` keeps const access for reads. Each assignment updates the raw handle and its view together. The delete runs `adopt(raw);` on that handle. An owner or a borrowed source cannot be adopted. |
| `delete this;` in a member, and `Job *d = taken(); delete d;`, of a class that stays C++'s, through a pointer that does not own its object | `adopt(self);` and `d: Job \| None = taken(); adopt(d);`: the owner `adopt` gives is kept by nothing, so the object ends at the end of the statement, by its destructor and deallocation, as C++'s `delete` ends it |
| `keep(new Res(4));`, `Res *r = new Res(5); keep(r);`, `new Wrap(env, obj);` and `return new Res(n);`, of a class that stays C++'s, where no path of the function ends the object or gives it to what takes it; `Allocated(buf.release(), n)`; `Sock *s = new Sock(k);` of a class whose destructor is not public, whatever takes its object, and `SockPtr(new Sock(k))` of a `std::unique_ptr<Sock, Closer>` that takes it | `keep(disown(Res.make(4)));`, `r: Res = disown(Res.make(5)); keep(r);`, `disown(Wrap.make(env, obj));` and `return disown(Res.make(n));`: the object is C++'s from its `new`, and the program has its handle, which owns nothing; `Allocated(disown(buf.release()), n)`: an owner a call gives up, given to a parameter that does not take its object, is given up there; `s: Sock = disown(Sock.make(k));`: an object no Jac owner can end is always C++'s from its `new`, and its class's own code ends it; `std_unique_ptr[Sock, Closer].make_Sock(disown(Sock.make(k)))`: a parameter that takes the object of such a class takes its handle, and what holds it ends it as C++ does |
| `static std::vector<int> *numbers = new std::vector<int>();`, of a class that stays C++'s, which no statement of the run assigns again, deletes, gives to what takes its object or takes the address of; `numbers->push_back(3)`, `return *numbers;` | `glob numbers: own std_vector[i32] = std_vector[i32].make_();`: the object's owner in a global, which nothing ends, as C++ ends nothing of it; `numbers.push_back(3)`, and `return addressof(numbers);` where it is read as a value, its handle |
| `class Big : public duo::Holder { explicit Big(int k) : Holder(k * 2) {} };`, a class port writes as an `obj` whose base is a library's class, of the module's header or of a header library | `super.init_i32(k * 2);` in its `init`: the base's constructor by the name the base's interface gives it, as a constructor a ported file defines for a class that stays C++'s names it; `super.init(...)` where the base is a class the file writes |
| `std::unique_ptr<Request>(new CallRequest(4))`, of a class of the file whose base is a library class, given to a parameter that takes its object | `std_unique_ptr[Request].make_Request(held[CallRequest](hold(CallRequest(4))))`: the object given as its hold, which C++'s `delete` of it lets go |
| `struct Slot { int tag; Inner *inner; };`, in memory C allocates, holding a pointer to an object of a class port writes as an `obj`: `s->inner = new Inner(5);`, `Inner *in = s->inner;`, `s->inner = NULL;` | `has inner: ptr = ptr();`: the address C holds the object at. `s[0].inner = held_at(held[Inner](hold(Inner(5))));`. Read the address once, then use `held[Inner](address) if not address.is_null() else None` (`held[Inner](s[0].inner)` where it is never null), `s[0].inner = ptr();`. The class is held from its `new` to its `delete`. The same lifetime applies to `struct State; State *state;` in a retained C++ class whose source defines `State`. The native class converts the address to its own opaque pointer type for field assignment and for a constructor or method taking `State *`. Passing the pointer preserves its identity and null value. The Jac implementation owns the object until `delete state;` destroys and releases it. |
| `struct Entry { Image *image; };`, where a C++ header defines `Image`. `Entry slot{&start};`, `slot.image = &other;`, `slot.image->update(12);` | `has image: ptr = ptr();`. The field stores the C++ address, as in `slot.image = addressof(other).__neojac_part();`. Each read takes the address once and borrows its object with `Image.__neojac_view(address)` or yields `None` for a null address. The field never owns the object. Inside a function-local `obj` an addressable field of this kind uses `array[ptr, 1]`. Passing the field to `Image *&` or `Image *const &` passes `addressof(slot.image[0])`, so the reference aliases the field across writes. |
| `struct Notifier { int total = 0; void (*on_post)(int) = nullptr; };` of a class port writes as an `obj`: `nt->on_post = posted;`, `nt->on_post = fn;` of a parameter `void (*fn)(int)`, `if (on_post != nullptr) on_post(total);` | `has total: i32 = 0, on_post: Callable[[i32], None] \| None = None;`, `nt.on_post = posted;`, `nt.on_post = fn;`, `if self.on_post is not None { self.on_post(self.total); }`: a C function pointer the object holds is the field a C record's is, `None` where it is null; a value of its type is given as it is, since both places are Jac's |
| `typedef void (*Callback)(void *); Callback fn_; void *arg_;` of a class that stays C++'s: `h.fn_(h.arg_)`, `h.fn_ = twice;`, `h.fn_ = nullptr;`, `h.fn_ != nullptr` | `h.fn_(h.arg_)`, `h.fn_ = twice;`, `h.fn_ = None;`, `h.fn_ is not None`. The field has type `Callable[[ptr], None] \| None`. Assigning a function passes its native address, including when a translated subclass inherits the field from a C++ base. A const function pointer can be called but cannot be reassigned. |
| `typedef int (*Step)(int); Step step(int which);` of a library's header: `Step f = step(0);`, `f(k)`, `step(1)(a)`, `step(2) == nullptr` | `f: Callable[[i32], i32] \| None = step(0);`, `f(k)`, `step(1)(a)`, `step(2) is None`: a function's result that points to a function is the function C++ gives, or `None` where it is null, as such a field's is |
| `run(Step{[](int k) { return k + 100; }}, n)`, `run(Step{twice}, n)`, `run(Step{}, n)`, `run(Step(), n)` of a pointer type `Step`, and `decltype(at){at}` of a pointer `at` | `run(lambda (k: i32) -> i32 { return k + 100; }, n)`, `run(twice, n)`, `run(None, n)`, `run(None, n)`, `at`: a pointer its type makes of one value in braces is that value, and one it makes of nothing, in braces or parentheses, is the null pointer |
| `std::thread::id thread;` of a class, `o->thread = std::this_thread::get_id();`, `std::this_thread::get_id() == o->thread`, `none != o->thread` | `has thread: own std_thread_id = std_thread_id();`, `o.thread.op_assign_move(std_this_thread_get_id());`, `std_this_thread_get_id() == o.thread.__copy__()`, `none.__copy__() != o.thread.__copy__()`: a class the standard library keeps to itself that a class of `std` names by a public member type is that name, its comparisons the operators, given copies as C++ gives them by value; a function of a namespace inside `std` is named by its path |
| `s.find('z') == std::string::npos`, a static constant of a library's class | `s.find_i8_uword(122) == std_string.npos`: the class's static field, as the interface has it |
| `++Counter::hits`, a mutable number or `bool` on a retained class | `Counter.__neojac_static_hits()[0] += 1`. The class supplies its address on each access, including through an object. A thread-local member uses the calling thread. |
| `Level::High`, a static member holding an object of a retained C++ class | `Level.__neojac_static_High()` gives a handle to the original object and keeps its const qualification. Initializing a separate value copies it. |
| `const int kit::Limits::count;` for an integral constant initialized in a retained header | `Limits.count` reads the constant. The Jac file's `static_members` lists `kit::Limits::count` so that C++ supplies its storage once. An inline member needs no out-of-class definition |
| `tally::Bag<int>::iterator i = s.begin();`, `*i`, `++i`, `s.insert(5).second`, where `iterator` is a public `using` of a private member class template `It<false>` of `Bag` | `i: own iterator_i32 = s.begin();`, `i.op_deref()`, `i.op_inc()`, `s.insert(5).second`: a class a library's class keeps to itself by its access and names by a public member type is the class the interface binds under that name, the first such member type its class declares, and an instance over it is the instance over that class; one no public member type names is refused |
| `unsigned table[4];` as a field of a class a header keeps, `table[i] = n;`, `fill(table);` | `self.table[i] = n;`, `fill(self.table);` where `table` lends a `ptr[u32]` into the class. A row of a multidimensional array keeps its declared size |
| `reinterpret_cast<Vt *>(this)` and `reinterpret_cast<Tab *>(vt)` of a class whose first member is a C record (`class Tab { Vt base; int n; };`) | `addressof(self.base)`: the member's own address, the record kept in the object; `held[Tab](base=vt)`: the `Tab` C holds whose member `base` is at `vt` (TypeError where C holds none). The class is held from its `new` to its `delete`. Only where the reading lays the member at offset 0; any other conversion between an object's pointer and a record's is refused |
| `struct State { bool busy; unsigned short turns; };` and `State *GetState() { return reinterpret_cast<State *>(&busy); }` in a class with the fields `busy` and `turns`: a record that views an object's own fields | `def GetState -> Gate { return self; }`: every `State *` is the object itself, and `state->turns` its field at that offset, `state.turns`; the record is not written. Only where every field of the record lies at the offset of a field of the object of the same type, by the reading's layouts; a view's pointer converted in any other way, deleted, or the record used by value, is refused |
| `Kid *k = new Kid(4); k->twice(); delete k;` of a class whose base is a library class (`class Kid : public tally::Keeper<Kid>`) | `k: Kid = held[Kid](hold(Kid(4)));`: the object, held for C++ from its `new` until its `delete`, which is `release(held_at(k));`: the C++ part ends there, and `destroy` runs with it; a pointer to it converted to its library base is the object (`base: Keeper[Kid] = k;`) |
| `C c(1);`, `C c;`, `C d = c;`, `c.get()`, `this->n`, `true` | `c: C = C.make(1);`, `c: C = C();`, `d: C = c;`, `c.get()`, `self.n`, `True` |
| `C(1, 2)` as a value | `C.make_i32_i32(1, 2)`: the constructor a library class's interface binds, or a ported class's `make` |
| `::operator new[](n * sizeof(T))`, `::operator delete[](p)`, `::operator new(n)`, `::operator delete(p)` | `op_new_array(n * u64(8))`, `op_delete_array(p)`, `op_new(n)`, `op_delete(p)`: C++'s replaceable allocation functions, from `libcxx`, so that memory a file that stays C++ allocates is freed by the port as C++ frees it, and the reverse; where C++ would throw `std::bad_alloc` they raise `MemoryError` |
| `template <class T> T *filled(size_t n, T v) { ... sizeof(T) ... }`, `filled<int>(3, 4)`, `filled(2, 0.5)` | `def filled[T](n: u64, v: T) -> ptr[T] { ... u64(sizeof(T)) ... }`, `filled[i32](3, 4)`, `filled[float](2, 0.5)`: a function template of the file is a Jac generic, written once from its pattern and checked for each instance the program calls, with the type arguments C++ deduced written at the call. A reference to a dependent type can have a different calling convention for each concrete type, so port writes the instances Clang made individually, even when the body never reads the reference |
| `Callback<int(const int &)>`, `Callback<int(*)(int)>` | `Callback[c_function[[&i32], i32]]`, `Callback[Callable[[i32], i32] \| None]`. A bare function type in a class template retains its exact signature, including references. A pointer to a function identifies a distinct instance. A variadic, qualified or noexcept raw function type is refused |
| `static int bump_by(Counter &c, int step) { ... }`, `hooks.on_bump(bump_by)`, `Apply(Bump, t, x)`, `t.Scaled(Inc, x)`, `each(&t, "named", named)` in a member of `Tag`: a function or a static member of the file given where a library's function, or one of the file's own C module, takes a pointer to a function, of C++ types or of C types alone | `def bump_by(c: &mut Counter, step: i32) -> i32 { ... }`, `hooks.on_bump(bump_by)`, `each(addressof(t), ptr[i8]("named"), Tag.named)`: the Jac function by its name, a static member by its class's, which the library keeps and calls as it called the C++ function; one a header declares, which the module's shim defines for C++, is given as that C++ function, so a pointer C++ keeps or compares is the function its header names; an exception it raises crosses back to the Jac caller of the library's call, and ends the program where the library is built without exceptions |
| `int Relay::apply(int (*fn)(int), int x) { return fn ? fn(x) : -x; }`: a function or member defined in the file, whose header stays in C++, taking a pointer to a function of C types | `fn: Callable[[i32], i32] \| None`: the function C++ gives the Jac definition, or `None` for a null pointer. `saved = fn` or `keep(fn)` forwards its original address to a field or function that stays C++ through `Callable[[i32], i32](fn)` |
| `int Relay::apply(int (*fn)(const Relay&), const Relay& v)`: a member defined in the file that receives a native function pointer taking a C++ class by reference | `fn: Callable[[&Relay], i32] \| None`: calling `fn(v)` gives C++ the referenced object. Passing `Callable[[&Relay], i32](fn)` to a retained C++ member forwards the same native function address or null. A function returned by C++ keeps its native address and calling convention too. For a C record parameter declared `const Raw&` or `Raw&`, Jac passes `ptr[Raw]` to the original record |
| `int Relay::run(int (*func)(Item*), Item* input)` defined outside its C++ class | `func: Callable[[&Item \| None], i32] \| None` in both the declaration and the implementation. The callback borrows the original object or receives `None` when `input` is null. The function pointer itself can also be null. |
| `int insert(const Key&, void*, Tap) override`, where `Tap` is `void (*)(const Key&, void*)` | `def insert(key: &Key, data: ptr, tap: Callable[[&Key, ptr], None] \| None) -> i32`. A virtual call from C++ gives the override a callable that passes the original object by reference, or `None` for a null pointer |
| `Item *(*fetch)(void *, const Item &)` passed from C++ into a ported function | `fetch: Callable[[ptr, &Item], Item \| None] \| None`. A call returns a handle to the original object. Its owner keeps responsibility for destruction. A null result is `None`, as is a null function pointer |
| `static int apply(llvm::function_ref<int(int)> f) { return f(2); }`, `apply([&](int n) { return n + offset; })` | `def:priv apply(f: &Callable[[i32], i32]) -> i32 { return f(2); }`. The function borrows a lambda of the exact signature for the call. Clang must identify the LLVM view and tie its lifetime to the temporary lambda. Storing, copying or capturing the view, or taking the receiving function's address, is refused |
| `void keep(std::function<int(Counter &, int)> &&f)`, `void set(int k, std::function<int(Counter &, int)> f = nullptr)`, `later.keep([](Counter &k, int step) { return k.bump(step * 3); })`, `later.set(2, bump_by)`, `later.set(5, nullptr)`, `later.set(4)`: a callable given where a library's function takes a `std::function` | `later.keep(lambda (k: &mut Counter, step: i32) -> i32 { return k.bump(step * 3); })`, `later.set(2, bump_by)`, `later.set(5, None)`, `later.set(4)`: the Jac callable, a lambda whose reference parameters are borrows where a function's are, or a function by its name, which the library keeps for as long as it keeps a copy of the `std::function`; `nullptr` is `None`, the empty function. A lambda that captures is the closure the lambda rows make of it. A member the ported file defines of a class that stays C++'s, to which C++ gives a `std::function` (`int Relay::through(std::function<int(int)> f, int v)`), takes the Jac callable of its signature, `f: Callable[[i32], i32]`, which keeps the `std::function` C++ gives by value and ends it when the callable ends. An empty one is `None` where the parameter is `\| None`. A `const std::function<...>&` parameter instead borrows the native callable for the duration of the call. Testing or calling it observes the original target's state |
| `std::function<int(int)> on_step;` in a class, `int twice(const std::function<int(int)> &f, int v)`, `std::function<int(int)> add = [k](int v) { return v + k; };`, `std::function<int(int)> none;`, `if (on_step)`, `if (!f)`, `f = nullptr;`, `f == nullptr`, `on_step(v)`: a `std::function` the file names, as a local, a global, a parameter or a member | `has on_step: Callable[[i32], i32] \| None = None;`, `def twice(f: Callable[[i32], i32], v: i32)`, `add: Callable[[i32], i32] = ...`, `none: Callable[[i32], i32] \| None = None;`, `if self.on_step is not None`, `if f is None`, `f = None;`, `f is None`, `self.on_step(v)`: a Jac callable of its signature, `\| None` where it can be empty as a pointer to an object can be null (made with nothing, given or assigned `nullptr` or an empty one, tested), a copy the same callable. A `mutable` lambda that captures by copy is refused wherever it is made into a `std::function` (`std::function<int()> a = [n]() mutable { return ++n; };`, an assignment, an argument to a parameter of that type): C++ copies its state with each copy of the `std::function`, and a Jac callable is shared. An object of a class with a call operator made into a `std::function` (`std::function<int()> f = t;`) is the copy C++ makes of it, field by field, and the copy's bound call, `Scale(k=t.k).__call__`; given as `std::move(t)` it is the object's own, `t.__call__`. It is refused where a copy of the `std::function` is told from it: its call operator is not `const`, or its class has a copy constructor or a destructor the program defines. As a standard library class's template argument (`std::map<int, std::function<void()>>`) it is refused |
| `std::function<int(int)> score = [&score, step, &offset](int n) { ... };` called directly from its own body and the declaring function | A nested `def score(n: i32) -> i32` refers to its own binding. A scalar copy of `step` is initialized once before the definition. The reference to `offset` sees subsequent writes. A different wrapper signature, replacement or escape of the callable, or a capture requiring a separate closure object is refused |
| `std::function<void()> tick_;` in a class that stays C++'s, `t->tick_()`, `scale_(n)` in a member the file defines: a `std::function` such a class holds, called | `t.tick_()`, `self.scale_(n)`: the function called where it stands, by the field's name. A test (`if (tick_)`, `!tick_`, `tick_ == nullptr`) checks the native field without copying its target. A local copy used only for calls (`auto held = tick_;` `held();`) copies the target in C++ and destroys it when its scope ends. Other uses of a copy are refused. Assigning a borrowed parameter of the same specialization copies the native target where the assignment occurs. Assigning `nullptr` clears it |
| `std::unordered_map<int, std::function<int()>> handlers;`, `handlers[key] = f;`, `it->second()` | `std_unordered_map[i32, Callable[[], i32]]`. The native subscript assigns a matching callback parameter directly. A by-value parameter has its own target on entry. The assignment copies that target once. Testing and invoking an iterator's second field operate on the stored target, so mutable state survives the next lookup |
| `class Drop : public Pool<Drop> { int plus(int x); ... }`, `Pool<Drop>::call(&Drop::plus, 5)`: a member function of the file's class given where a library takes a pointer to a member function | `Drop.call(Drop.plus, i32(5))`: the method by its class, which the library calls on the object it holds |
| `template <typename Callable> static int run(Callable cb, int start)`, `Hooks::run(bump_by, 2)`, `Box<int>::keep(3, bump_by)`: a library's member template whose template argument C++ deduces from the function given | `Hooks.run(bump_by, 2)`, `Box[i32].keep(3, bump_by)`: the template by its own name, with no type arguments: the instance is the one the function given makes |
| `template <typename T, typename OnClose> void CloseHandle(T *handle, OnClose callback)`, `env_->CloseHandle(&timer_, Closed)`: a library's member template with a template argument the function given does not make | `self.env_.CloseHandle[Handle](self.timer__at(), Timer.Closed)`: that argument in brackets, and the function's own still the one the function given makes |
| `template <typename LibFunction, typename... Args> int Dispatch(LibFunction fn, Args... args)`, `r.Dispatch(cpool_fill, name, sizeof(name), CPOOL_NO_TRUNCATE, Done)`: a library's member template with a pack, given a C library's function | `r.Dispatch[ptr[i8], u64, u32](cpool_fill, addressof(name), 4, 1, Filler.Done)`: the pack's types that no function makes in brackets; the instance is the one the C function's own C++ type makes, and C++ is given the function itself; a pointer to a number there is `ptr` of the number (`r.Dispatch(cpool_count, &count_, Counted)` with `int count_` is `r.Dispatch[ptr[i32]](cpool_count, self.count__at(), Counter.Counted)`). A lambda given there (`cpool_done{[](cpool_slot_t *slot, int status) { ... }}`) makes the instance by the types it writes, `lambda (slot: ptr[cpool_slot_s], status: i32) { ... }` |
| `template <typename... Given> static int made(int base, Given &&...given)`, `Setup::made(1, c, 2)`; `global.reset(box)` of a `Global<int>` whose base `Handle<int>` declares `template <class S> void reset(const Box<S> &from)`: a library's member template whose arguments C++ deduces from values | `Setup.made[&mut Counter, i32](1, c, 2)`, `global.reset[i32](box)`: the instance C++ deduced, every argument written: a pack's each where the pack stood, a reference `&mut T` or `&T`, and a base's template called through the object; the arguments are written up to the last one that differs from its parameter's default, as a class template's instance's are (`std_vector[i32]`) and a free template's: `c.widened()` of `template <class U = int> U widened() const` is `c.widened()`, a member of the class by its name alone, and `hundredfold<unsigned char>(k)` of `template <class U = int> U hundredfold(int k)` is `hundredfold[u8](k)` |
| `a == b`, `v[i]`, `s += t` on a class a library gives | `a == b`, `v.op_index(i)`, `s.op_iadd(t)`: a comparison is the operator, which check binds to the function C++ calls for it, as the reading of the class's module answers it; any other operator the member its interface binds for it, `op_` and the operator's name, a conversion `op_to_` and its type |
| `span = tally::span_of(k);` of a record C could declare (`struct Span { double id; double trigger; };`), `p = q;` of a struct of the file that writes no `operator=`: the assignment C++ declares for the class | `self.span = span_of(k);`, `p = q;`: Jac's assignment, the value's copy; a class that stays C++'s is assigned by the `op_assign` its interface binds, the one C++ declares as one it declares itself |
| `int()`, `bool()`, `double()`, `Mode()` of an enum; `return void();` | The type's zero, as an initializer C leaves out is: `0`, `False`, `0.0`, the enum's value 0. `void()` is `return;` where a function returns it and nothing as a statement; one used for a value is refused |
| `NULL` where C++ takes it as the integer it is (an argument of `...`) | `0`, of the type C++ gives it; where it becomes a pointer, `None` or the null address as C's `NULL` is |
| `u == nullptr` of a `std::unique_ptr` libcxx makes, `clear(nullptr)` of a parameter of `std::nullptr_t`, `reinterpret_cast<uint64_t>(nullptr)` | `None` where C++ takes `nullptr` as a `std::nullptr_t`, which is `None`'s type in a library's interface; `u64(0)` where C++ converts it to an integer |
| `tally::Shade dark = tally::darker(tally::Shade::Light);`, `static_cast<int>(dark)`, `static_cast<tally::Flag>(tally::FlagRead \| tally::FlagWrite)`, `dark < odd`, `switch (odd) { case tally::Shade::Dark: ... }` of a library's enum | `dark: Shade = darker(Shade.Light);`, `i32(dark.value)`, `Flag(u32.wrap(i32.wrap(Flag.FlagRead.value) \| i32.wrap(Flag.FlagWrite.value)))`, `dark.value < odd.value`, `switch odd { case Shade.Dark: ... default: }`: a library's enum is the open enum its interface declares, an enumerator its member, a conversion to an integer its `.value`. A cast from an integer first converts to the enum's declared width and sign, as in `Shade(u8.wrap(n))`. A `switch` over one has a `default` that does nothing where C++ has none, as C++ falls out of it for any other value. A `case` of a value no enumerator names, and an enum of the standard library, are refused |
| `Kind *p`, `Kind items[2]`, `&item`, `*p = Kind::First` for an enum with underlying type `unsigned char` | `ptr[u8]`, `array[u8, 2]`, `addressof(item)`, `p[0] = Kind.First.value`. A local or parameter whose address is taken uses the same storage as a C++ array element. Reading that storage constructs the enum, as in `Kind(p[0])`. |
| `static_cast<Crate *>(l)`, `static_cast<const Crate &>(r)` of a library's `Label *l` and `const Shelf &r`, where `class Crate : public Shelf, public Label` | `held[Crate](l)`, `held[Crate](r)`: the handle of the derived class for the object the base's handle is a part of, which C++ finds at another address from a second base; where the derived class is one of the file, the Jac object that derives the base, or the handle of one that stays C++'s, which is its base's handle too: `self` in its member's body, as `self.held()` calls its library base's method. A downcast preserves access and ownership. A shared base pointer allows reads of the derived object. A write through the cast needs a writable source. A borrowed pointer remains borrowed. |
| `reinterpret_cast<File *>(f)`, `reinterpret_cast<uintptr_t>(p)` | `ptr[File](f)`, `u64.wrap(int(p))`: C's cast of a pointer to another pointer or to an integer, and back; one of a reference or of a pointer to an object of a class with virtual functions is refused |
| `const_cast<int *>(p)`, `const_cast<Item &>(it)` | `p`, `it`: the same place at the type without `const`, which Jac's types do not carry |
| `total({1, 2, 3})`, `DefineClass(env, "Tally", {PrototypeMethod<Tally, &Tally::Add>("add")})`: a list in braces C++ makes an `std::initializer_list` of | `total([i32(1), i32(2), i32(3)])`: a Jac list of the items, which a library's interface takes where C++ takes an initializer list; of pointers to a library's objects, `counters_sum([addressof(first), None, addressof(second)])`, a list of the objects, `None` where C++ gives a null pointer. A local `std::initializer_list<int> xs{19, 23};` owns a native backing array through `std_initializer_list[i32].__neojac_from_items([i32(19), i32(23)])`. Copies and moves share that array. Reassignment and local lists with nontrivial element copies are refused. |
| `auto next = [&rd]() { return rd() << 1; };`, `next()` | `next: Callable[[], u32] = lambda -> u32 { return rd() << 1; };`, `next()`: a Jac closure, which shares the variables it names, as a capture by reference does. When a local closure is only called directly, a native object it changes by reference can be borrowed at each call. For example, `auto shift = [&](int n) { out[n] += 1; };` over an owned `std::string` takes an extra `&mut std_string` parameter, and `shift(i)` becomes `shift(i, out)`. A capture by copy, `[base](int k) { return base + k; }`, is the parameter of a function called where C++ evaluates the lambda, which gives the closure: `(lambda (base_copy: i32) -> Callable[[i32], i32] { return lambda (k: i32) -> i32 { return base_copy + k; }; })(base)`, so each lambda made, on each pass of a loop and where C++ makes it only sometimes, has its own copy, and a `mutable` lambda changes it. For a function pointer, both `[active]` and `[fn = active]` snapshot the current callable, including `None` for a null pointer. Assigning another function to `active` later leaves that capture unchanged. A pointer to a library object or an `obj`, `[shown]`, is carried so too: the parameter is the pointer, `Caption \| None`, and the closure shares the object it points at, as the C++ copy of the pointer does. An object of a library's class C++ copies and ends as plain bytes, `[&, file]` of an `llvm::StringRef`, is carried so too, the parameter given its copy: `(lambda (file_copy: StringRef) -> ... { ... })(file.__copy__())`. A capture by copy of an object a constructor copies, a string, a container or an object of a class port writes as a `struct` of C plain data is the class of the next row. A capture that makes a number or a pointer of its own, `[m = r.get() + k]`, is carried so too, the parameter given the value C++ initializes it with, `(r.get() + k)`; one that makes an object is the class of the next row. A capture by copy of the object `*this` or of what is none of these, and a lambda with `auto` parameters are refused. A parameter with no name is `_` and its place: `[](int x, int) { return x * 2; }` is `lambda (x: i32, _2: i32) -> i32 { return x * 2; }` |
| `Res r(k); auto f = [r](int x) { return r.get() + x; };` in `copied_object()`, `keeper.keep([s, v](int x) { ... })` of a `std::string` and a `std::vector<int>` in `kept_text()`, `[m = std::move(r)](int x) { ... }` in `moved_in()`, `[r, &tally, &seen](int x) { tally.bump(); ... }` in `ref_beside()`, `[l, c, &s](int x) { ... }` of classes with a destructor in `loud_closures()`, `[said, &total, &at, &other](int x) { ... }` of numbers and a pointer in `number_closures()`, `[said, &s](int x) { s.add(x); ... }` of a struct in `struct_closures()`, `[detail](int x) { ... }` of a struct its function declares in `struct_copied_later()` | `obj CopiedObjectFn { has r: own Res; def call(x: i32) -> i32; }`, `impl CopiedObjectFn.call(x: i32) -> i32 { return self.r.get() + x; }`, `f: own CopiedObjectFn = CopiedObjectFn(r=r.__copy__());`, `f(1)` as `f.call(1)`, `keeper.keep(KeptTextFn(s=s.__copy__(), v=v.__copy__()).call)`: a lambda that captures by copy an object of a class C++ copies by a constructor (the library's, or the file's that defines one), a string or a container is the class C++ makes of it, an `obj` named by the function it is in and `Fn` (`Fn2`, `Fn3` for a second and a third in it): a field for each capture, in the order C++ declares them (each the capture list writes, whether or not the body names it, and for a default capture, `[=]`, each the body names), made as C++ makes the member (the object's `__copy__()`, a Jac list's or dict's `copy()`, the value), and the method `call`, the lambda's body, which reads a capture as `self.r`. An object of a class port writes as a `struct` of C plain data, captured by copy, is a field of the struct's type given the local, `StructCopiedLaterFn(detail=detail)`: a Jac struct is a value, so the field is the copy C++'s trivial copy constructor makes, and the closure, run after its function returns, reads its own. `this` captured beside them, in a member of a class port writes as an `obj`, is the field `this`, the object's handle, and the body reads `x` of the object as `self.this.x`. A capture that makes a variable of its own is a field of the type C++ gives it, made by what C++ initializes it with: `[m = std::move(r)]` is `MovedInFn(m=Res.make_move(r))`, the move constructor's binding, `r` left as the move constructor leaves it, and `[t = made_res(k)]` the call's result. A capture by reference beside them is a borrow field, `&mut T` where the body assigns the variable, calls a member of it that is not `const` or gives it to a reference that is not `const`, `&T` otherwise: `RefBesideFn(r=r.__copy__(), tally=&mut tally, seen=&seen)`, a view, which a local holds as no `own`, unless it owns an object whose class has a destructor: then the local is `own`, `f: own LoudClosuresFn = LoudClosuresFn(l=l.__copy__(), c=c.__copy__(), s=&mut s);`, and its end at the block's end is a use of what it borrows. A number or a pointer captured by reference beside them is its local's address, the cell port makes of a number whose address C++ takes: the field is `ptr[T]`, `NumberClosuresFn(said=said.__copy__(), total=addressof(total), at=addressof(at), other=addressof(other))`, the body reads and writes it as `self.total[0]`, and what the body writes the local holds after, as C++'s reference does (a reference parameter, a cell already, is given as it is). An object of a class port writes as a `struct` that holds C plain data alone is plain data by reference, its local's address as a number's is: `StructClosuresFn(said=said.__copy__(), s=addressof(s))`, a field `s: ptr[Adder]`, the body's `self.s[0].add(x)`, what it changes the local holds after. A local the lambda initializes holds the object, an `own` local, which ends where the block ends as C++'s closure does; a call of it is a call of `call`. The local given on by its name, `keeper.keep(f)`, is the copy C++ makes of the closure, made field by field as C++ copies each member, and its bound method (of `[s](int x) { ... }` over a `std::string`, `keeper.keep(GivenTextFn(s=f.s.__copy__()).call)`), and `f` stays the caller's; given as `std::move(f)`, it is the local's bound method, `keeper.keep(f.call)`, which moves the object to what keeps it. A lambda given straight to a call is the object made and its bound method. Refused: one that also captures by reference a string port writes as a Jac `str`, or changes by reference what its function only reads, or an object of a class port writes as a `struct` that holds what is no C plain data, whose address Jac does not take; one that captures `this` in a member of a class port writes as no `obj`; and one made into a `std::function`, straight or from a local, which C++ copies with it, where the copy is told from the lambda (a `mutable` one, or one that copies an object whose class has a copy constructor or a destructor the program defines) |
| `std::function<int(int)> f = [&](int n) { return n ? n * f(n - 1) : 1; };` | `def f(n: i32) -> i32 { return n * f(n - 1) if n != 0 else 1; }` inside the surrounding function. The lambda must capture by reference and match its wrapper's signature. Clang checks that every use calls the same local directly. A copy or reassignment can change which function recursion calls, so port refuses it. |
| `int (*f)(int) = [](int x) { return x - 1; };`, `applied([](int x) { return x * 3; }, k)`, `+[](int x) { return x + 1; }` | `f: Callable[[i32], i32] \| None = lambda (x: i32) -> i32 { return x - 1; };`, `applied(lambda (x: i32) -> i32 { return x * 3; }, k)`, `lambda (x: i32) -> i32 { return x + 1; }`: a lambda with nothing captured, converted to a pointer to a function, is the lambda in place, which Jac takes where C and C++ take a pointer to a function |
| `std::call_once(flag, []() { opened++; });` in `open_once()` | `def open_once_call_once { opened += 1; }`, `std_call_once(flag, open_once_call_once)`: a lambda with nothing captured, given to a library's function template that deduces its type argument from it, is a def of the file, named by the function it is in and the template (`_2`, `_3` for a second and a third), given by its name; one that captures is given to the template's instance at its Jac type, as the next row says |
| `static int fixed = made_from(3);` and `static int seen = made_from(k);` in `first_made(int k)`: `static` locals whose initializers run code | `glob first_made_fixed_once: std_once_flag = std_once_flag.make();` and `glob first_made_fixed: i32 = 0;` beside the function, and where the declaration stands `std_call_once(first_made_fixed_once, first_made_fixed_made);`, whose `def first_made_fixed_made { first_made_fixed = made_from(3); }` sets the place once, however often the declaration is reached, another thread waiting while it runs; one whose initializer reads a parameter or a local sets it from a closure, `std_call_once[Callable[[], None]](first_made_seen_once, lambda { first_made_seen = made_from(k); });`; each use reads the place |
| `struct Registry { static Guard first; };` followed by `Guard Registry::first(11);` | `static has first: own Guard \| None = None;` gives the translated class its slot. Clang distinguishes constant initialization from dynamic initialization. The latter runs in `with entry` blocks in definition order among namespace variables. An inline definition starts at the class. A successful construction registers the release when the class needs destruction. |
| `static Ticket first(100);` at namespace scope and `static Ticket next(n);` in a function, where a header declares the class and Clang requires destruction at exit | A Jac file listed in the C module starts with the program, before a retained `main`. A function local starts once when first reached. Each successful construction registers a private function with C's `atexit` to clear the object's slot. The destructors run in reverse registration order, including across calls into C++. |
| `static Made boxed = Made(made_from(k + 2));` in `made_obj(int k)`, of a class the program makes with `new`: a `static` local of a class port writes as an `obj`, whose initializer runs code | `glob made_obj_boxed: Made \| None = None;` beside the function, set once as the row above says, `std_call_once[Callable[[], None]](made_obj_boxed_once, lambda { made_obj_boxed = Made(made_from(k + 2)); });`, and after it `boxed: Made = made_obj_boxed;`, a local of the declaration's name holding the place's object, which each use reads |
| `static std::vector<std::string> names = named_from(k);` in `made_names(int k)`: a `static` local of a library's class whose objects have one owner, whose initializer runs code | `glob made_names_names: std_vector[std_string] \| None = None;` beside the function, set once by `std_call_once`. The callback assigns `made_names_names = named_from(k);` and registers `release_made_names_names` with `atexit`. Each use reads the place, `made_names_names.size()` |
| `std::find_if(v.begin(), v.end(), [&](int x) { return x > base; })`, `sum_upto(3, [&](int i) { return i * base; })`: a lambda that captures, given to a library's function template that deduces its type argument from it | `std_find_if[std_vector_iterator[i32], Callable[[i32], bool]](v.begin(), v.end(), lambda (x: i32) -> bool { return x > base; })`: the template's instance at the lambda's Jac type. C++ receives a `std::function` with the lambda's signature. If the source does not declare `std::function`, a standard algorithm taking a trivially copyable const predicate by value can still use this bridge when Clang selects the same function template for both calls. The instance borrows the callable (`&Callable`) when it only calls it. If it may keep the callable, a closure that borrows gets E1306 |
| `std::ranges::all_of(bytes, [](auto b) { return b == 0; })` on `std::vector<unsigned char>`, or a direct comparison lambda for `std::ranges::sort` | The algorithm receives a named function with the signature Clang selected, here a predicate taking `u8` and returning `bool`. A generic lambda needs one concrete call signature. A function pointer can represent only a captureless lambda. |
| `std::ranges::find(v, k + 1)`, of `std::vector<int> v`: an object the standard library declares at namespace scope, of one of its classes, made before the program runs (`inline constexpr auto find = __find{};`) | `std_ranges_find.op_call_mv_T0_T1_T2[&mut std_vector[i32], i32](v, k + 1, std_identity())`, `std_ranges_find` imported from libcxx: a global of its class in libcxx, named as a program writes it, the library's own object and not a copy, whose `operator()` is called as a member |
| `template <class Fn> void later(Fn &&cb)`, `s.later([k](int n) { say(n * k); })`: a lambda given to a library's member template that deduces its type argument from it | `s.later[Callable[[i32], None]](lambda (n: i32) { say(n * k); })`: the template's instance at the lambda's Jac type, which C++ is given as the `std::function` of the lambda's call, and the lambda as a callable given to a `std::function` is, lent where the instance's body only calls it |
| `const Ref Agg::*which = &Agg::fn;`, `(self->*which).Value()` | `which: Callable[[Agg], Ref] = lambda (of: Agg) -> Ref { of.fn };`, `which(self).Value()`: a pointer to a member that is const through it is the function that reads the member. A native class receiver is borrowed. Conversion from a base class captures the selected member once and reads the base at the offset Clang gives it. Writable data member pointers are refused |
| `int (C::*ops[])() const = {&C::read};`, `(p->*ops[i])()` | A member function pointer is a callable whose first parameter borrows the native receiver, `&C` for a const method and `&mut C` for a mutable one. A fully initialized local table is a list of callables. Both `.*` and `->*` evaluate the receiver, select the method, then evaluate the arguments. Port refuses null entries, native address uses, comparisons, base class conversions, variadic methods and methods returning native objects, object pointers or references |
| `template<int Pair::*F> int read(Pair p) { return p.*F; }`, `read<&Pair::x>(p)`, `p->*F = n;`, `template<int *P> void bump() { ++*P; }` | A data member selected by Clang is the field itself for both reads and writes. An address supplied as a template argument still refers to the original variable. |
| `template <class T, int (*method)(const Info &)> int checked(int n) { ... method(i) ... }`, `checked<Gauge, &Gauge::read>` | `def checked_Gauge_Gauge_read(n: i32) -> i32 { ... Gauge.read(i) ... }`, `checked_Gauge_Gauge_read`: a function template with a pointer to a function among its parameters is written once for each instance the program makes, as C++ makes it, named by the template and its arguments; each is a named function, which C may hold and call |
| `template <class T> int witnessed(int k) { ... const Noted told = {#expr, __PRETTY_FUNCTION__}; ... }` (a `CHECK` macro's), `witnessed<Plain>(2)` | `def witnessed_Plain(k: i32) -> i32 { ... told: Noted = Noted(expr=ptr[i8]("k > 10"), where=ptr[i8]("int witnessed(int) [T = Plain]")); ... }`, `witnessed_Plain(2)`: a function template whose body names `__PRETTY_FUNCTION__`, `__func__` or their like, whose text differs by instance, is written once for each instance the program makes, named by the template and its arguments, each with its own text and with the braced lists Clang types in it |
| `template <class Char> int fit(const Char *data, int n) { ... if (paired(data[0], data[1])) ... widths(data + 1, 1) ... }` of `paired(char16_t, char16_t)` and `paired(unsigned char, unsigned char)`, `fit(wide, 5)`, `fit(narrow, 4)` | `def fit_u16(data: ptr[u16], n: i32) -> i32 { ... if paired_u16_u16(data[0], data[1]) ... widths_ptr_u16_i32(data + 1, 1) ... }`, `def fit_u8(...)`, `fit_u16(wide, 5)`, `fit_u8(narrow, 4)`: a function template whose body calls a name C++ looks up for each instance (an overload set given a value of its type parameter) is written once for each instance the program makes, named by the template and its arguments, each calling the function its instance chose |
| `template<class T = int> T value(T x = T(40)) { return x + 2; }`, `template<class... Ts> int sum(Ts... args) { return (0 + ... + args); }` | Each specialization Clang instantiates gets a function of its own. `value()` uses the default type and argument. `sum()` returns 0. `sum(1, 2, 3)` adds three distinct parameters in order. References and captures use the parameter declarations, even when all have the same source name. Calls use the specialization Clang selected alongside ordinary overloads. A ported header and its callers share each generated name, even when overloads deduce the same template arguments or an ordinary function has that name. |
| `template <class T> T clipped(T x, T hi) { return x > hi ? hi : x; }`, `clipped(42, 7)`, `clipped(42u, 7u)` | `def clipped_i32(x: i32, hi: i32) -> i32`, `def clipped_u32(x: u32, hi: u32) -> u32`: a function template with operators that depend on a template parameter is written once for each instance the program makes, with the operands and conversions Clang selected for its types |
| `if consteval { return n + 10; } else { return n + 20; }`, `if !consteval` | The Jac function uses the run time branch. For a constant initializer or an immediate call, port keeps the value Clang computed, including numeric array elements and fields of aggregate records. A value without a Jac representation is reported at its source. |
| `template <bool only_count> int scan(const int *xs, int n) { ... if constexpr (only_count) { found++; } else { return xs[i] * 10; } ... }`, `template <int N> int times(int k) { return k * N; }`, `scan<true>(xs, 5)`, `times<-2>(5)` | `def scan_true(xs: ptr[i32], n: i32) -> i32 { ... found += 1; ... }`, `def times_m2(k: i32) -> i32 { return k * -2; }`, `scan_true(xs, 5)`, `times_m2(5)`: a function template with a value among its parameters is written once for each instance the program makes, named by the template and its arguments, each with the value in place and, of an `if constexpr`, only the branch its instance takes |
| `template <class R> R refused_with();`, `template <> int refused_with() { return -22; }`, `template <class T> int weight(T v) { ... }`, `template <> int weight<short>(short v) { return 100 + v; }`, `refused_with<int>()`, `weight(1.5)`, `weight((short)7)` | `def refused_with_i32 -> i32 { return -22; }`, `def weight_i16(v: i16) -> i32 { return 100 + i32(v); }`, `def weight_f64(v: float) -> i32 { ... }`, `refused_with_i32()`, `weight_f64(1.5)`, `weight_i16(7)`: an explicit specialization of a function template is the instance it names, with its own body, and the template is written once for each instance the program makes, of its pattern or of a specialization, named by the template and its arguments. When a header declares the template and the source defines a specialization, its Jac body implements the exact C++ specialization. If the source is the first to declare it, the retained header gives its declaration to native callers |
| `template <typename Resize> int grown(int n, Resize resize) { char *buf = resize(n); ... }`, `grown(3, [&asked](size_t size) { ... return store; })`, `grown(2, [later](size_t size) -> char * { ... })` | `def grown_Callable_u64_ptr_char(n: i32, resize: Callable[[u64], ptr[i8]]) -> i32 { buf: ptr[i8] = resize(u64.wrap(n)); ... }`, `grown_Callable_u64_ptr_char(3, lambda (size: u64) -> ptr[i8] { ... })`, and the same for the second lambda: a function template that calls a value of its type parameter is written once for each signature of the lambdas and functions given to it, named by the template and the Jac type of the parameter, plain `char` as `char` on every target, each lambda given at its call. A callable taken as `F &&f` or `const F &f` is one taken by value, `f: Callable[[i32], i32]`, whether the call gives a lambda or a local that holds one, and `std::forward<F>(f)(n)` is `f(n)`. A pointer to a function given there is a parameter of the file's own: `grown(4, &plain)` is `grown_Callable_u64_ptr_char(4, plain)`, the same function, since the address of a function is never null; where a call gives the instance null or a value that may be (a variable that holds a pointer to a function), or its body tests the parameter against null or gives it a new value, the parameter is `Callable[[u64], ptr[i8]] \| None` and the instance is a second, `grown_Callable_u64_ptr_char_or_none`. Two instances of one name whose Jac still differs are refused |

## Variadic arguments

A `va_list ap;` followed by `va_start(ap, last);` gives the function its `*ap: VaList`
parameter. A second list initialized by `va_copy(backup, ap);` is `backup = ap.copy();`.
This includes targets where C++ implicitly constructs the storage for a list.
A free function can return a C++ value such as `std::string`. When a C++ caller keeps
the declaration in its header, the generated C++ definition starts the list, passes it
to Jac and ends it after the call. The result is built in the caller's storage.

When the variadic free function stays in C++, port uses Clang's promoted types at each call.
For example, a call to `reply(sink, n, short(7), 2.5f)` becomes a call to
`reply__va_here_i32_f64_end` in a migrated source unit. The interface passes an `int` and
a `double` to the original C++ function. An empty tail uses `reply__va_here_none_end`.
The wrapper compiles with the caller's headers and flags. Calls to a header's inline
definition share its local statics across source files when it has external linkage.
A `static` function keeps its own state in each source file. Without a module to supply
the wrapper, port translates a static variadic helper from the header with its caller.

The bridge accepts promoted integers through `unsigned long long`, `double`, and pointers
to `char` or `void` with or without `const`. A pointer to a native class keeps the precise
pointee type and qualifiers at the call. A source-local class needed there stays in the
unit's kept header.
Port refuses other tails and attempts to take the address of the variadic function.

## References to updates

A reference to the result of a built-in assignment, compound assignment or prefix step
refers to the updated object. For `int &r = (items[next()] += value());`, the port
evaluates `value()`, saves the address selected by `next()`, updates that slot and binds
`r` to the saved address. A later write through `r` updates the same element. A comma
expression sequences its left operand before selecting the right operand's address.
A conditional reference forms only the selected branch's address.

## Overloads

Jac has one function to a name, so port names each member of a C++ overload set, a class's
constructors included, by the interface types of its parameters, joined by `_`: `scaled(double)`
is `scaled_f64`, `scaled(int, int)` is `scaled_i32_i32`, and a second constructor `C(int)` is
`C.make_i32`. A class template's instance is named by its template and its arguments, a
reference by `ref_` and its type: `unboxed(Box<int>)` is `unboxed_Box_i32`, and
`unboxed(const Box<int> &, int)` is `unboxed_ref_Box_i32_i32`. A name with one member keeps
its name. Clang says which member a call names, and
a C++ module's native import names its members the same way. A library's function or member
is named so where its namespace or class declares the name more than once, whether or not its
reading binds every one (`std_lock_guard[std_mutex].make_std_mutex(m)`, beside the constructor
that takes an `adopt_lock_t`), and an operator that is no member always is (`op_sub_Counter_i32`).

When two translated overloads would have the same name, port keeps the qualifiers of
the receiver and each parameter that tell them apart. For example, `read(Item *)` and
`read(const Item *)` become `read_ptr_Item` and `read_ptr_Item_arg1_1_const`. The numbers
identify the first argument and the first pointer layer. Across source files, a call
imports the overload Clang selected from the unit that defines it.

If two namespaces supply the same class template name, their overloads keep the namespace.
For example, `read(left::Box<int>)` and `read(right::Box<int>)` become `read_left_Box_i32`
and `read_right_Box_i32`. If a project header specializes an installed template and both
headers supply `View` to the same file, port gives one import an alias. Each use keeps the
header that supplies its specialization.

A function a header of the module declares and another source defines is named as the
header's module names it, by the member Clang resolved: beside `int poke(int, int)`,
`poke(5)` is `poke_i32(5)`, and port's wire names each member the file calls
(`shop.poke ++> shop.user { poke_i32 }`).
When both sources move to Jac together, the header's module still imports the definition,
even if the function keeps its original name. A consumer can use the header's native classes
through that module too, including as base classes and as the elements of a C++ array.

Functions of one name in different scopes that a file calls from different modules, or one
beside the file's own function of that name, are each imported under a name of its own: its
innermost namespace's name, `_` and its name, and one namespace further out on both where two
are still one name. Beside the header library meter's `meter::AES::Initialize(3)`, which is
`meter_AES_Initialize(3)`, `duo::crypto::AES::Initialize(2)` is `crypto_AES_Initialize(2)`
(`import from .aes { Initialize as crypto_AES_Initialize }`), and port's wire names it by its
module's name (`duo.aes ++> duo.one { Initialize as crypto_AES_Initialize }`). The file's own
function keeps its name, and so does every function whose name no other function the file
calls has. A function whose name a function of another scope of its C++ module has (in the
headers of any source or Jac file of the module) is named by its scope in every reading of
the module's interface, whatever headers the reading has and whatever the two signatures
(overloads within one scope keep their parameters' tail under that name), and port imports
each by that name: beside `duo::crypto::AES::Initialize`,
the call `duo::tls::AES::Initialize(3)` is `duo_tls_AES_Initialize(3)`
(`import from .tls { duo_tls_AES_Initialize }`). A class is named by the same rule: one
whose name a class of another scope of its module has is named by its scope in every reading
of the module's interface, a reading whose headers declare it alone too, so beside
`duo::crypto::Key`, `duo::tls::Key k(4);` is `k: own duo_tls_Key = duo_tls_Key.make(4);`
in every file that names it. A function of a namespace whose name a class has, of its own
module or of a library its module reaches (`duo::Buf::Peg(tally::Box<int>)` beside tally's
class `Peg`), is named by its scope too, `duo_Buf_Peg_tally_Box_i32(chunk)`, in every reading,
whether or not the reading names the class.
A class an instance of a class template declares (`Mutex::ScopedLock lock(mutex);` with
`using Mutex = MutexBase<PlainTraits>;`) has no form a program writes with brackets, and is
named as its module's interface names it, by the instance and its own name:
`lock: own duo_MutexBase_duo_PlainTraits__ScopedLock =
duo_MutexBase_duo_PlainTraits__ScopedLock.make(mutex);`.
For a nested class template, the interface identifies the class by both sets of arguments.
For example, `Set<unsigned>::Cursor<false>` and `Set<long long>::Cursor<false>` have distinct
iterator types and operators. This also applies when a public alias such as `iterator` names
a private specialization.

A handle such as `Local<Value>` can use a forward declaration of `Value` when its
specialization needs no layout for that type. Jac names the handle `Local[Value]` and
keeps `Value` opaque. If the template stores a `Value` by value, C++ requires the full
definition before the handle can be created.

## Static members

A static member function is a `static def` of its struct (`static def boxes(n: i32) -> i32`), or
its `impl` when it is defined outside the class, and a call names it by its class: `C::boxes(13)`
is `C.boxes(13)`, and inside the class an unqualified `per_box()` is `C.per_box()` too. A static
data member is a `static has` of its struct, with the value its class gives it or, when the file
defines it outside the class (`int C::shelf = 40;`), the value that definition gives it; a use
names it by its class (`C.shelf`). One of a C record's type is that record, and its address
is the record's (`&C::OPS` is `addressof(C.OPS)`); the address of one of any other type is
refused. A static member function is a named function as a value, so a field of a C record
takes it as a callback (`Ops(version=1, twice=C.Twice)`).

## Library classes

A class of a C++ library the project holds as a C module of headers (node-addon-api's
`Napi::Object`), and of archives to link where it has them (LLVM's `llvm::Module`), is used
as it is: port imports it from the header's module by the name its interface gives it,
wherever the library's table stands (in `jac.toml`, or a `cmodule.toml` of its own), and
names the module as it names any module: in a project by the wire, from the archwire's top
(`"node_modules/node-addon-api/napi" ++> app.addon { Object }`); outside one from the ported
file's directory, dotted where every part of the path is a Jac name
(`import from ..tally.tally { tally_sum }`) and quoted where one is not
(`import from "../kit/kit-c/plain" { plain_thrice }`). Of a library that lists one
header, every name of its directory is that header's; of one that lists several, each name is
its own header's (`toolchain.llvm.include.llvm.IR.Module ++> app.units { Module }`), or, where
its header is none of them, that of the listed header that first brought its header in,
whatever the file includes on the way: duo's `tag.h` includes `meter.h`, which includes
`meter-base.h`, a header meter's table does not list, so `meter-base.h`'s `Notch` is
`meter.meter ++> duo.three { Notch }`, as V8's `v8-object.h` is `v8.h`'s to a file of Node
that includes `env.h`. A header of the library's directory that no listed header brings in is
a module of its own, its header's: `meter-lone.h`, which `tag.h` includes and no header meter
lists includes, gives its `Lone` as `"meter/meter-lone" ++> duo.one { Lone }`, and nothing
it declares is asked of the library's module. A
member the library defines in its headers (inline, or a template's) is called through the
interface's shim, and one it defines out of line at its symbol in its archives. A class of
the C++ standard library is libcxx's, by its template form: `std::vector<int>` is
`std_vector[i32]`, `std::lock_guard<std::mutex>` is `std_lock_guard[std_mutex]`, an instance
the standard names once at namespace std is that name however the source reached it
(`std::basic_string<char>` is `std_string`, `std::basic_string_view<char>` `std_string_view`,
`std::basic_string<char32_t>` `std_u32string`, `std::basic_ostringstream<char>`
`std_ostringstream`: the string and string view families, and the streams and their buffers
over `char` and `wchar_t`), and a value given to a parameter of an integer or `bool` type is
the value,
as a header library's class is written (`std::array<int, 3>` is `std_array[i32, 3]`). A local of one held by value, and a member of one in a class port writes as a
struct, is bound `own`, whatever its destructor: the object ends where its owner's scope ends,
as C++ ends it, and its address may be kept until then. A braced list of no items that makes
one is its default construction where the interface binds its default constructor
(`std::identity{}`, the projection `std::ranges::find` defaults to, is `std_identity()`); one
that makes an aggregate from its fields (`duo::Entry e = {name, true};` of `struct Entry {
std::string name; bool on; };`) is a call of the class with the fields' values in order,
`e: own Entry = Entry(name, True);`, the fields the list leaves out given as C++ gives them;
a field declared as an lvalue reference to a class borrows the object supplied for it
for the aggregate's lifetime. When a local aggregate `Reading r{s};` binds the local object
`s` to a mutable reference field `in`, port can write `s.next()` as `r.in.next()` by borrowing
through that field within the block. This requires both objects to be used there only as
receivers or for field access. A capture, assignment to either object or explicit destruction
prevents the change. Transferring that owner through a raw handle would lose
the borrow's lifetime, so `disown` and `adopt` refuse it.
A union with one named field can use this form too. An aggregate with a single immovable
field can construct it in place from one scalar (`Slot slot = {{n}};` becomes
`slot: own Slot = Slot(n);`) when Clang selected its sole converting constructor.
An empty C++ object has its own address and size, including as a field of another object.
Any other braced list that
initialises a library's class is refused. Port reads a library's
interface for what
the source names, its classes and the members its calls name, from the library's headers
parsed once ([C modules](c-modules.md#what-a-program-binds-of-a-c-module)); and the source
for the platforms the library's archives are built for. The C++ standard library is read in
the standard of the ported file's module, and for a file in no module in the default one,
whichever files the same run ported before it.

A class of another header of the file's own C module, one whose table lists sources (Node's
`env.h` to `node_realm.cc`), is to the file what a library's class is: every header of the
module but the file's own is a module of its own, the header's module, which owns its
classes, its class templates and its enums (the interface's open enum, in a member's
signature and in a free function's alike), the module's other sources standing as its
archive. A header is the file's own when no other source of its module includes it, whatever
its name: a class only the file sees, in the file or in a header only it includes, is the
file's, an `obj` as port writes a class of the file, and a header another source includes is
the module's though it has the file's name (`tag.h` of `tag.cpp`, which `one.cpp` includes).
A header only the file includes that declares a class port does not write as a Jac class (a
class template, a class with a member template, more than one base, or a base port neither
writes as an `obj` nor takes as a library's: `template <class Traits> class Wrap final :
public Plank` in `pick.h`, which only `pick.cpp` includes) is the module's, whole, as if
another source included it: its classes stay C++'s, the members the file defines are their
`impl`s (`impl ATraits.Parse(w: &Wrap_ATraits | None) -> i32`), and the header stays where it
is.
A class the file itself defines that port does not write as a Jac class (more than one base,
a base that is a class template's instance or a CRTP base, `std::enable_shared_from_this`, a
member template or a nested class template, a field of a C++ template that holds a nested
class by value, more than one constructor a program runs, a
class template of a header made with it, `Ptr<Send>`, whose members C++ makes of the class) stays
C++'s, declared in a header port makes beside the Jac module, `<stem>.kept.h`, which the
module's shim alone includes: its declarations are the module's, as its stem header's are, and
its members' bodies are the module's `impl`s. The kept header is the file's own text, cut, in
the file's order: its preprocessor lines but an `#include` of a source (a `.c`, `.cc`, `.cpp`
or `.cxx` file the file reads as text, whose definitions the module has once, where the file
includes it), the namespaces around what is kept and every namespace the file opens ahead of
a `using` directive or a namespace alias, which it may name (empty where nothing of it is
kept), its `using`
declarations and directives and namespace aliases, and each class that stays with what it names
of the file: a class it needs complete stays with it; an enum, an alias and a constant
(`constexpr`, or a `const` number with its value) are the header's, and port writes no Jac of
them; a kept class it names by pointer is declared ahead. A member function's body is cut to a
`;`, a constructor's initialisers with it. A template, a member a macro writes, and a
`constexpr`, `= default` or `= delete` member stay whole, and port says each:
`pr.cpp:14: Parser::twice (4 lines) stays C++, in duo/pr.kept.h`. An out-of-line definition
of a class template's static member (`template<class T> int Counter<T>::count = 3;`) stays
with the template so each instance has its own storage. When a kept class declares
a nested class, the file's out-of-line definition of that class (`struct Parser::State`)
stays with it, even if only pointers or references name it. A class the file declares
in a namespace with no name stays in one in the kept header, and is the module's by the name
of the scope around it (`duo::Watch`): a header's template made with it, or with a member of
it (`holder_of(&Watch::dial_, d)`), is made as with any class of the module. A class named
by pointer or reference in the kept declarations stays with them too. Port keeps forward
declarations, including those needed when two classes point to one another, and writes the
method bodies in Jac. A member that stays whole and names a function or variable port writes
in Jac is refused. A kept class naming a class declared only by a source included as text
is refused too, the class and the source named. Port then reads
the file again
with the kept text blanked, each line keeping its number, and the kept header included ahead
of it, and ports it as a file whose header declares those classes.
A definition that stays in C++ can call the file's own helper functions. Port keeps their
definitions and forward declarations in the header, including the declarations a dependent
template call finds before instantiation. A mutable file-local number such as
`static int total = 1;` that a kept definition uses stays there too. The Jac code takes its
address in the same translation unit, so the template and its callers share each update.
Storage with a dynamic initializer, a volatile type or external linkage cannot move this way.
A member template of a class of the module's headers that the file defines outside the class
(`template <class Wrap> void Stream::Finish(Slot *s) { ... }`, which `stream.h` declares in
`Stream`) stays C++'s the same way: its definition is kept whole in the kept header, with the
classes of the file it needs complete, and the Jac the file becomes names each instance as it
names any member template's (`Stream.Finish[Twice](addressof(s))`), which the reading of the
header's module makes from the kept definition; a static one's instance that the file gives
as a function (`apply(&s, Finish<Twice>)`) is named without a call (`apply(addressof(s),
Stream.Finish[Twice])`) and given as that C++ function. One that names a function or a
variable of the file port writes in Jac is refused, the member template and the name said.
A reference or pointer to a scalar field needs the original storage. For example,
`int& n = stack.back().n;` keeps the element class declaration in the header and accesses
the field as `n: ptr[i32] = stack.back().n_at();`. The constructor and method bodies still
become Jac `impl`s. Port names the class declarations it keeps and their source locations.
A class the file defines that a class of the module's headers holds whole, by value or
through a library's class that owns it, at any depth (`Sess`, of which `Server`'s
`std::map<int, std::pair<std::string, std::unique_ptr<Sess>>> sessions_` holds objects), stays
C++'s too, kept in the kept header with its members' bodies the module's `impl`s: C++ makes,
moves and ends its objects as it does its holder's, and the header's module, read with the
kept header, then reads it whole and makes the library's classes over it: an instance the
holder's field names and one a local of the file names (`std::unique_ptr<Sess> session`) are
one class, made there. A class such a class holds the same way stays C++'s too. A file
compiled as part of another keeps no header of its own, and port refuses such a class there,
once, naming the field that holds it.
A converting constructor can also require the original class. When a C++ function takes a
`std::shared_ptr<Base>` and the file passes `std::make_shared<Made>(n)`, the constructor from
`std::shared_ptr<Made>` needs the definition of `Made` and its inheritance from `Base`.
A converting assignment needs it too, even inside a deferred callback such as
`std::call_once`. Port checks the specialization and the parameter types Clang selected
before assembling the kept header. The constructor and method bodies of `Made`
become Jac `impl`s and the native smart pointer keeps the object alive.
Such a header and the file of its stem are one module, `duo.tag`, before the port and after:
the Jac the file ports to is the module's own declarations beside the header's classes, its
`impl`s of their members need no wire, and port writes none to the module itself.
Files in the same C++ module can refer to one another in both directions, including
when only some have been ported. Their wires still name each dependency. A cycle
between separate modules is [E2204](../language/modules-layers.md#the-boxes-of-a-level-do-not-take-from-each-other).

Port reads the header's module through the file's translation unit, the headers the file includes in
its order under its flags, as the ported Jac module reads it, and names it by the header's
module: in a project by the wire (`duo.stock ++> duo.one { Grade, Pair, Stock, counted,
weight }`), a function the header declares from the header's module too, whichever source of
the module defines it (`counted` and `weight` of `stock.h`, which `two.cpp` defines); a function
only a source declares is wired from that source. A file that defines a function a header of
the module declares (`int fived(int n)` of `stock.h`, in `five.cpp`) ports to the module's
`def` of it, which port wires into the header's module by the function's name (`duo.five -->
duo.stock { fived }`), and the wire to a source that stays C++ (`duo.stock --> duo.one { ...,
fived, ... }`) stays the header's: the header's module's shim defines the function for C++ as
the call of that `def`
([C modules](c-modules.md#a-member-of-a-c-class-a-jac-module-defines)). A free function
with internal linkage becomes a `def:priv`, so a helper local to one source cannot supply
an unrelated header declaration with the same name. A file that defines a
function only a source staying C++ declares, for itself (`namespace duo { int sixfold(int n);
}` in `one.cpp`, `int sixfold(int n)` in `six.cpp`), ports to the module's `def` of it, which
port wires into that source's module (`duo.six --> duo.one { sixfold }`): the module's shim
writes the source's declaration, in its namespaces, after the headers the source includes, and
defines the function for C++ as the call of that `def`. A source-only declaration with C
linkage (`extern "C" int sevenfold(int n);`) uses the C name directly. For declarations in
headers, Clang resolves `#include <api.h>` using the file's include paths and flags. The
same header included as `#include "api.h"` supplies the same conversions. For example, a
C-linkage factory returning a retained C++ class pointer gives its caller the native address.
Two files of the module ported, together or
apart, bind one Jac class for each class of the header (`three.cpp`'s `peek` takes `one.cpp`'s
`Stock` and `Pair<int>`); a file whose translation unit reads one of them differently from the
unit the header's module was read through is refused where the class is bound (E5133). A
library's class, enum or class template that such a header names is the library's module's,
as it is to the file: the header's module binds it from the library's and declares none of
its own, so a member that takes or gives one (`meter::Pitch Stock::toned(Tone t) const`)
takes and gives the type the library's module gives every file (`s.toned(Tone.Low)` in
`one.jac`), and a unit that reads it otherwise than the library's own reading does is refused
where it is wired (E5133). When an installed header on the module's include path has no
table of its own, the source's translation unit supplies its interface. A list of flags
keeps the enum members (`[Flags.first, Flags.second]`). An overloaded function keeps the
declaration Clang selected, even if the header gives only declarations. The
translated file reads its headers as C++. If its module exposes a C interface, port records
`language = "c++"` in the file's table and keeps the module's interface in C. A file
that defines members of such a class (`int Stock::doubled() const { return total() * 2; }` in
`four.cpp`) is the class's `impl`s, `impl Stock.doubled -> i32 { return self.total() * 2; }`,
each with the head the class's interface declares the member with: an overload's name, and the
parameters' names and types and the result as the declaration has them, port adding only `own`
where the body ends a parameter; `self` where C++ has `this`, which the module's
shim defines for C++ ([C modules](c-modules.md#a-member-of-a-c-class-a-jac-module-defines)): a
plain, `const`, static or virtual member, a destructor (`impl Bin.destroy { ... }`), and a
constructor, whose initialisers are the `impl`'s opening statements, in the order the class
declares its members: `Bin::Bin(int k) : k(k), m(k * 2) {}` is `impl Bin.init(k: i32) { self.k =
k; self.m = k * 2; }`; a base given arguments is `super.init(...)`, named as a Jac class deriving
the base names its constructors (`Pack::Pack(int k) : Plinth(k * 10), a(k) {}` is `impl
Pack.init_i32(k: i32) { super.init_i32(k * 10); self.a = Tick.make_i32(k); }`); the
constructor of an abstract class, which only the constructor of a class deriving it runs, is
the `init` a Jac class deriving it calls, by that name (`Face::Face(int v) : v(v + 1) {}` is
`impl Face.init(v: i32) { self.v = v + 1; }`), and nothing makes an object of the class alone;
a member of a class
given arguments is that class made by the constructor they name, `self.a = Tick.make_i32(k);`, and
one given an object of its own class is that object (`a(t)` is `self.a = t;`); a `const` member and
a reference member are given their value the same way (`r(t)` is `self.r = t;`). In a
constructor of a class that stays C++'s, a member of a C record (no constructor, destructor,
base or virtual member) that the initialiser value-initialises is the zeroed record, and one
it copies a record into is a copy of it, each stored at the top of the body in the order the
class declares its members (`Hold(kit_buf_t given) : zero_(kit_buf_t()), copy_(given) {}` is
`self.zero_ = kit_buf(); self.copy_ = kit_buf(base=given.base, len=given.len);`); any other
member of a class type there is refused, saying what its initialiser does (value-initialises
it, copies an object into it, gives it N arguments). A parameter that
takes a library's class by reference is a borrow of it, as the interface declares it: `int
Ag::Total(const std::vector<int> &v) const` is `impl Ag.Total(v: &std_vector[i32]) -> i32`. A
direct call to a ported method can forward a shared borrow to a parameter that its Jac
implementation only reads, even when C++ declared a pointer to a non-constant object.
A call that can reach a native implementation or a virtual override still respects the
C++ parameter's permission to write. A
`const char *` parameter is `ptr[i8]`, the pointer C++ passed: `void Tag::relabel(const char
*name)` is `impl Tag.relabel(name: ptr[i8])`. A header function returning `const char *`
to ported code also gives `ptr[i8]`. The pointer can be null or point inside a buffer
that has no terminating zero. A parameter that takes a class by value is a
mutable borrow of C++'s parameter object for the call, `&mut T`: C++ made that object from the
caller's argument, so it is the callee's own, and the body changes it as C++'s does (assigns
it or a field of it, calls a member that is not `const` on it), the caller's object untouched:
`int Tag::tilt(Stock s)` is `impl Tag.tilt(s: &mut Stock) -> i32`, and the constructor
`Tag::Tag(Stock s, int k)` is `impl Tag.init_Stock_i32(s: &mut Stock, k: i32)`. A function
that is no member takes a library's class by value the same way: `std::string Trim(const
std::string_view path, bool keep)` is `def Trim(path: &mut std_string_view, keep: bool) ->
std_string`, and a caller lends it the copy C++ makes, `was_1: own std_string_view =
held.op_to_std_string_view(); Trim(addressof(was_1), k > 9)`, a view of `held` among them. A
function whose name the file uses as a value (`Hooks::finish(bump_copy, 5)`), and a lambda,
keep the parameter as C++ declares it, `def bump_copy(c: Counter, step: i32) -> i32`: its
type is what C++ is given, and `&mut Counter` there would be C++'s `Counter &`. A
parameter `T&&` is lent `&mut T` the same way: C++ gives the callee the object to change,
and what is left of it is the caller's to end: `Span2::Span2(Span2 &&o) noexcept` is
`impl Span2.init_move(o: &mut Span2)`, whose `o.owned = ptr();` C++'s caller sees. A
member that gives back a class by value
is `-> own T` (`impl Stock.lotted(l: &Lot) -> own Lot`), the object made in the place C++'s
caller gives, as C++ makes it: `return Ticket(n);` is `return Ticket.make(n);`, made there by
the constructor; `return ticket_of(n);`, a call of C++'s that gives the class by value, made
there by it, including a virtual call; `return ok ? Ticket(n) : ticket_of(n);`, a
conditional whose two arms are each made there, `return Ticket.make(n) if ok else
ticket_of(n);`, the arm C++ takes made there; `return t;` and `return std::move(t);` of a
local, `return Ticket.make_move(t);`, moved there, the locals ended after, in C++'s order.
When Clang selects a copy constructor, `return first;` from a member that reads its
`first` field becomes `return self.first.__copy__();`. The copy constructor writes
directly into the caller's result storage, so there is one copy and no extra move.
In C++17 and later a retained factory can initialize a new object directly:
`new Ticket(factory.next())` uses the new object the C++ call creates, with no copy
or move. The factory must return that class by value, take no arguments and have a
receiver whose evaluation has no side effects. This uses ordinary allocation.
A source-local function returning such a class by value, `static Ticket stamp(int n)`,
is `@cxx_placed def stamp(n: i32) -> own Ticket`. A caller returning `stamp(n)` forwards
its result storage to the function, so the call makes a single object there. A
`return` of anything else in such a member, of a class whose copy, move or end the program
defines, a conditional with an arm that is a local among them (C++ copies or moves it out),
is refused saying which. One
that gives back a pointer to a class
`-> T | None` and one that gives back a reference to one `-> T`: `Lot *Stock::spare_lot() {
return &spare; }` is `impl Stock.spare_lot -> Lot | None { return self.spare; }`,
`Stock &Stock::again() { return *this; }` is `impl Stock.again -> Stock { return self; }`, and
`return nullptr;` is `return None;`, each giving C++ the object's address and owning nothing, as
in the C++. An operator is the `impl` under the name the interface gives it:
`int Stock::operator()(int k) const` is `impl Stock.op_call(k: i32) -> i32`, `operator==`
`impl Stock.op_eq(o: &Stock) -> bool`; a conversion operator, which the reading gives no row
for, is refused saying so. A constructor that delegates to another of its class opens with
`self.init_X(args)`, that constructor by the name its `impl` has: `Pack::Pack(double scale) :
Pack(static_cast<int>(scale * 3), 7) { w += 1; }` is `impl Pack.init_f64(scale: float) {
self.init_i32_i32(i32(scale * 3.0), 7); self.w += 1; }`, the body run after the constructor
it delegates to. A constructor that gives more than one base arguments opens with each, in
the order the class lists its bases: the first is `super.init_X(args)` and any other is the
base's own constructor run on the object, `Base.init_X(self, args)`. `Both::Both(int id, int
w) : Wrap(id + 1), Rail(w * 2), seen_(id) {}` is `impl Both.init(id: i32, w: i32) {
super.init(id + 1); Rail.init(self, w * 2); self.seen_ = id; }`, and one that gives only its
second base arguments opens with `Rail.init(self, w * 2);` alone. A constructor that gives a
virtual base arguments,
gives a base, a member or a delegation an argument C++ makes as a temporary, or binds a reference member to what
is no class, is refused (E4001) saying which initialiser. A reference result must refer to a class.

Each constructor, method, operator and conversion a call names is the member the class's
interface binds for that very declaration, by the name the interface gives it, on each target:
`std::lock_guard<std::mutex> g(m)` is `std_lock_guard[std_mutex].make_std_mutex(m)`; an operator is
`op_` and its name (`v[i]` is `v.op_index(i)`), a comparison the operator itself (`a == b`,
`a < b`: no Jac program names a comparison's function), and a conversion
`op_to_` and its type (`int n = c;` is `n: i32 = c.op_to_i32();`). A member the interface binds
under another's name stands for it where their parameters are the same to Jac
(`push_back(const int&)` and `push_back(int&&)`); a member the interface does not bind is
refused, with the interface's reason, and so is a call through a field the interface does
not bind (`r.run({5})`, where `int (*run)(Hidden);` names a class `Runner` keeps to itself).
A pointer or a reference to an object of such a class
(`C *`, `const C&`, `C&`, `C&&`) is the class's handle, the Jac object a library's function gives
for a `C *`, which does not own the object: a local, a field (`ASTContext &ctx;` is
`has ctx: ASTContext`, with no default, which the constructor sets), a result, and a parameter
the function keeps (one it binds a member, a reference or a pointer to, returns or takes the
address of, there or in a function it gives it to) alike, a member of a class that stays
C++'s that the file defines among them: `void Link::link(Peer *p) { peer_ = p; }` is `impl
Link.link(p: Peer | None)`, which the interface then declares so to every caller, and a
ported caller gives it a handle (`l.link(addressof(p))`). For `peer_ = use_a ? a : b`,
either parameter can survive the call. Passing the choice to a helper carries the
same requirement if the helper keeps it. A write through the selected pointer requires
mutable access to both possible targets. A factory that passes a pointer to a
constructor that stores it keeps the handle too, including through a base or
delegating constructor. Copying just an integer from the object allows a borrow.
A directly called free function
that uses a class pointer only during the call borrows the object, whether the function
has internal or external linkage. For example, `void set(Key *k) { k->put(21); }` takes
`k: &mut Key` and can update a member through `set(row.second)`. A function that only reads the object
takes `k: &Key`. A direct call to a function or method can borrow a `const Level *`
as `&Level` when the pointer stays within the call. A virtual method or a function
that retains the handle takes `const[Level]`, or `const[Level] | None` for a nullable
pointer. A `const Level *` result carries the same qualifier. An object's field can
hold that handle as `has item: const[Level] | None = None;`. The pointer can be
replaced, and the object it points to remains read-only. Calling a method through
the handle selects the const overload even when the original object was mutable.
A call can borrow objects through nested pointer fields of one owner. For example,
`rep->reader->read(rep->options.key)` can update the reader while reading the key
when Clang shows that the two classes have separate storage. For nonempty classes
without bases, port checks whether either class contains the other by value, including
through private fields, nested records and arrays. Aliases retain class identity.
Unions, byte buffers and incomplete layouts prevent this containment check.
For an embedded field, Clang also gives the size of one object or array element.
When the pointer target needs more space even without its tail padding and cannot
contain that field type, a method can read the field while updating the target.
A method such as `add(item)` can update `item->n` while reading `other->value`
when the method body and the two layouts establish separate storage. A second
pointer of the same type can still alias the argument and prevents that loan.
A local const reference bound
to an lvalue borrows it. A field bound to a constructor's matching const reference keeps
that borrow. For example, a translated struct's `const Table &ids;` becomes
`has ids: &Table;`. A call such as `self.ids.find(key)` selects the const overload and
returns its const iterator. A mutable reference to an imported C++ class such as
`Source &open;` becomes `has open: &mut Source;`. A const virtual method can still call
a native method such as `self.open.value()` to update that object. Another borrow of the
same object cannot overlap that update. When a call returns a const reference, port names
the handle once and borrows it, so a range over `bag.values()` selects the const
overloads of `begin` and
`end`. A translated function returning `const Level &` declares `-> &Level`. A borrow
can come from a const static object. A native function can supply that borrow when
every return path names such storage. Thread-local storage cannot supply it.
A reference parameter the function
only uses is a borrow, lent for the call: `const C&` is `&C` and `C&` is `&mut C`
(`const tally::Counter &c` is `c: &Counter`), a lambda's as a function's (`[](tally::Counter
&k, int step)` is `lambda (k: &mut Counter, step: i32)`). One rule says what a pointer to an
object of such a class, or of a class port writes as an `obj`, is wherever the file keeps it,
in a local (a `static` local and the variable of a range `for` over a container that stays
C++'s among them), a field, a parameter or a global: `T | None` where
it starts null, is declared with no value, is given null or a value that may be null (a
library's call, field or global, which the interface gives as `T | None`, a call port cannot
name, and a function, field, parameter or local of the file's that may hold null), or is
tested against null; `T` otherwise. `tally::Caption *cap = tally::caption();` is `cap:
Caption | None = caption();`, `StatWatcher *wrap;` is `wrap: StatWatcher | None = None;`,
`static Agent *g_agent = nullptr;` is `glob g_agent: Agent | None = None;`, and `tally::Guard
*p = &g;` is `p: Guard = addressof(g);`; a use with no test, `cap->text()`, is the Jac member
access `cap.text()`, an error at run time on `None`, where C++'s behaviour is undefined.
The items of a container port writes as a Jac list are one such place: `std::vector<Peg *>
gapped;` given null (`gapped.push_back(nullptr);`) or a value that may be null is `gapped:
list[Peg | None] = [];`, as is every list its value goes to (a parameter it is given to, a
reference bound to it, a result), and the variable of a range `for` over it is `Peg | None`;
one given neither is `list[Peg]`. So are the items of an array of such pointers port writes
as a list (`Peg *ps[3];` filled later is `ps: list[Peg | None] = [None, None, None];`), and
a `std::function` the file names, whose null is the empty function (`std::function<void()>
done;` is `done: Callable[[], None] | None = None;`, and `if (done)` is `if done is not
None`).
`&x` of an owner
the file holds (a local or a
field written `own`) is [`addressof(x)`](pointers-and-native-memory.md#addressof), its handle,
which takes nothing from the owner, so the object ends where the owner's scope ends; `&x` of any
other place is `x`, which already shares it, and `&*p` is `p`. A nested block that declares a
by-value local of such a class, an owner, is a `do` block, which ends it where C++ ends it: a scope
guard, `{ tally::Rack::Lane lane(&ended); ... }`, is `do { lane: own tally_Rack_Lane =
tally_Rack_Lane.make(addressof(ended)); ... }`, its destructor run at the block's end, as v8's
`HandleScope` and `Context::Scope` are. An argument for a borrowing parameter is the place
itself, which the call lends (`peek(s, p)`), and a temporary is an owner that a `do` block
around the call holds to the call's end, as C++ ends it (`do { was_1: own std_string =
std_string.make_ptr_i8(ptr[i8]("ann")); greet(was_1) }`); an argument for a parameter the
function keeps, a member initializer and a `return` of a reference are the handle of what C++
binds. A reference bound to a temporary of a class whose destructor runs code is
the handle of an owner that holds the temporary, `was_1: own C = ...; r: C = addressof(was_1);`,
which ends where the reference's scope ends, as C++ extends the temporary's life. A copy C++ makes
of an object (`std::string t = s;`, a result copied from a reference) is the interface's copy,
`s.__copy__()`, an object of its own; the copy a library's function or constructor takes by value
is given as its source, which the interface's shim copies. A function of the file that takes one by
value takes its handle, as a function the library calls back does, and its caller makes the copy
and owns it to the end of the call, as C++'s caller does, in a `do` block around the call:
`bump_copy(given, 2)` is `do { was_1: own Counter = given.__copy__(); bump_copy(addressof(was_1), 2) }`.
A store through the reference a library's member or function gives (`v[i] = x`,
`v.at(i) += x`, `m[k]++`, `slot(i) = x`) is a store through the address the interface binds
beside it, the member's or the function's name and `_at`: `v.op_index_at(i)[0] = x`,
`v.at_at(i)[0] += x`, `m.op_index_at(k)[0] += 1`, `slot_at(i)[0] = x`, and the address of
what it gives (`&v[i]`) is that address, `v.op_index_at(i)`; a read stays the call
that gives the value.
The address of a standard container element borrows the container. For example,
the key passed to `&entries[key]` can go out of scope while the slot is still in use.
The slot must remain valid in `entries` for as long as its address is used.
When a method declared in a C++ header returns a pointer into its receiver, its
Jac implementation can establish the [borrow](c-modules.md#a-pointer-into-an-object).
For example, if `values.data()` lends the storage of `values`, the pointer returned by
`Item *Window::data() { return values.data(); }` borrows the window. A helper can
still increment a separate counter when the checker can prove it leaves that storage
alone. For a native `std::deque` of plain records, inserting at either end preserves
the address of an existing record obtained with `&d.front()` or `&d.back()`. An
iterator expires on insertion, and `clear()` invalidates both pointers and iterators.
A construction by a constructor template a call deduces a parameter of,
of a class of a library's own, is that member template's instance, `make`, every template
argument written: `v8::Global<v8::Object> g(isolate, o)` is
`Global[Object].make[Object](isolate, o)`, and in a constructor's opening statement C++ makes
the member from it in place. Any other construction by a constructor template is the instance
the library's reading makes for it, named by its parameters, `make_` and their pieces, even
where it is the class's one constructor: `std::string s(p)` is `std_string.make_ptr_i8(p)`.
The constructors the class declares are named among themselves, whatever instances of its
constructor templates a reading makes, so a plain constructor has one name in every reading:
`make` where the class declares one. A class made with `signed char` is
refused: as a template's
argument Jac's `i8` is plain `char`.

A call of a library class's member template names the instance by its type arguments, as Jac
types: `v.As<Napi::Object>()` is `v.As[Object]()`, `c.to<double>()` is `c.to[float]()`. Member
templates of one name are named as an overload set is, by the types of the parameters the
template does not make: `o.Set("k", fn)` is `o.Set_ptr_i8[Function]("k", fn)`. A value
parameter of an integer or `bool` type is given its value, as a function template's is,
whether the source writes it or C++ deduces it: `Box::lit("abc")`, of
`template <int N> static int lit(const char (&)[N])`, is
`Box.lit[4](ptr[array[i8, 4]]("abc"))`. An operator template of a class is a member
template named as an operator template that is no member is, `op_`, the operator's word and
the pieces of its parameters' types as the template writes them: `b = 3.5`, of
`template <class U> Box &operator=(const U &)`, is `b.op_assign_T0[float](3.5)`. A
conversion template is one too, named `op_to_` and the piece of the type it converts to, as
the template writes it: `int *seen = lent;`, of `template <class T> operator T *() const`,
is `seen: ptr[i32] = lent.op_to_ptr_T0[i32]();`. A C record, of a system
header or of a C library, is its Jac record there: `Slots::year_of(&t)`, over a `struct tm`,
is `Slots.year_of[tm](addressof(t))`. The program's build makes each instance it names.

An instance of a header library's class template is named by its template form, its arguments
Jac types: `Napi::Reference<Napi::String>` is `Reference[String]`, `tally::Box<int>` is
`Box[i32]`, and a member template's argument may be one (`v.As<Napi::Buffer<char>>()` is
`v.As[Buffer[i8]]()`); the program's build makes each instance the library does not, and its
members are called on it as the library declares them, an instance whose last arguments are
their parameters' defaults among them: `node->persistent.Get()`, of a
`tally::Persist40<Mix40, Weak40>` whose third parameter's default is `Loc40`, is
`` `node.persistent.Get() ``. As a
template's argument `i8` is plain `char` (`Napi::Buffer<char>` is `Buffer[i8]`), and an
instance made with `signed char` is refused; `long`, `long long`, their unsigned types,
`char8_t`, `char16_t`, `char32_t` and `wchar_t` are written by their C names, the one name
each has on every target (`std::vector<long>` is `std_vector[c_long]` beside
`std::vector<long long>`'s `std_vector[c_longlong]`, `std::vector<char16_t>` is
`std_vector[c_char16]`), and a typedef of one by the C name of the type it is on each target
(`std::vector<int64_t>` is `std_vector[c_long]` on Linux and `std_vector[c_longlong]` on
macOS and Windows); `void` is `None` (`v8::Maybe<void>` is
`Maybe[None]`, `Nothing<void>()` is `Nothing[None]()`, `c.settled<void>(true)` is
`c.settled[None](True)`); a pointer is `ptr[T]` (`std::vector<napi_value>`
is `std_vector[ptr[napi_value__]]`), a pointer to `char` `ptr[i8]` and one to `unsigned char`
`ptr[u8]` (`tally::Box<unsigned char *>` is `Box[ptr[u8]]`), and a `const` at any depth of
an argument is written `const[T]`, as C++ tells the instances apart by it
(`tally::Box<const char *>` is `Box[ptr[const[i8]]]` beside `Box[ptr[i8]]`,
`tally::Box<const int>` is `Box[const[i32]]`, `std::vector<const char *>` is
`std_vector[ptr[const[i8]]]`); an argument whose const the interface has no place for
(`const void *`) is refused. An array is `array[T, N]`, and one of no length `array[T]`
(`tally::width<char[4]>()` is `width[array[i8, 4]]()`, `std::unique_ptr<char[]>` is
`std_unique_ptr[array[i8]]`); a const array's const is its item's, as in C++
(`width<const char[2]>()` is `width[array[const[i8], 2]]()`); a reference to an array is the
reference of the array, `&array[const[T], N]` for `const T (&)[N]` and `&mut array[T, N]` for
`T (&)[N]` (`seen("abc")` of `template <class T> int seen(T &&)` is
`seen[&array[const[i8], 4]](...)`, and `seen(buf)` of a `char buf[4]` is
`seen[&mut array[i8, 4]](...)`), and the instances of a
function template of the program's own module keep the const as a library's do
(`cw<const int>()` is `cw[const[i32]]()` beside `cw<int>()`'s `cw[i32]()`). A number
lvalue given where C++ deduces a forwarding reference as a reference is lent by its
address, as to any `T &` parameter (`id(k)` of a `std::identity id` and an `int k` is
`id.op_call_mv_T0[&mut i32](addressof(k))`).
For a file-local class represented as a Jac object, a vector with the standard allocator
uses a Jac list. In `std::vector<Item> defs(n++);` the count is evaluated once and each
element is constructed separately. `defs.emplace_back();` appends a newly constructed
element. Constructor defaults run for every element. A default that observes the source
location of its caller is refused. The statement `run->defs = std::move(defs);` transfers
the storage of the local vector with `run.defs.move_from(&mut defs);`. The destination
keeps its identity and the source can be used again. A custom allocator keeps its C++
storage and requires a native interface.
An object field of type `std::vector<std::unique_ptr<Job>>` with the standard allocator
and deleter owns the list and its items (`own list[own Job | None]`) when `Job` is a
Jac object. A view taken before `pending.push_back(std::move(item))` can still refer to
the same job if the receiver and the list meet the
[borrow transfer rules](../language/ownership-borrows.md).
When Clang proves that `Job *view = item.get();` keeps the same pointer, a non-mutable
lambda capturing `[view]` can use the borrow. A final task on an
[owned LLVM pool](c-modules.md) can read a scalar from the job after its handoff.
The pool must join before the list releases the job. Rebinding the pointer or letting
another alias escape prevents this translation.
A call such as `stack.emplace_back(items[i].n);` can forward a field of a current vector
element to the next element's constructor. For the standard allocator, when Clang shows
that each forwarded field is read as a scalar value, port evaluates each field address
once before the call. The original addresses reach C++ and the vector constructs the
new element before releasing the old storage. An outstanding reference to an element
cannot be used after a call that may reallocate the vector.
A value given
to a parameter of an integer type is the
integer (`llvm::SmallVector<llvm::Value *, 8>` is `SmallVector[ptr[Value], 8]`), and one
given to a `bool` is `True` or `False` (`tally::Flip<int, true>` is `Flip[i32, True]`). A
data member given to a pointer-to-data-member parameter is the member named by its class
(`tally::Chain42<Bead42, &Bead42::link>` is `Chain42[Bead42, Bead42.link]`), and only there
is a class's member a template's argument. An
argument C++ leaves to its parameter's default is left out as C++ leaves it
(`tally::Keyed<int>` is `Keyed[i32]`, `tally::Flip<int>` is `Flip[i32]`), but where C++
computes the default from the other arguments, which the interface does not state: there port
writes the value Clang computed (`tally::Wide<double>` is `Wide[float, True]`). A free function of
the library is named as its interface names it (an overload set's member by its parameters,
`twice_i32`), wherever in the library's directory it is defined, and the wire names the set by
its C++ name (`tally.tally ++> app.use { twice }`). A class of the library is named as its
library's interface names it, but where the ported file's own module has a class of that name:
there it is the name the module's interface binds it by, its qualified spelling, and the wire
gives it that name (`kit::Des::Delegate` beside `duo::Sock::Delegate` is
`"kit/kit-c/des" ++> duo.sock { Delegate as kit_Des_Delegate }`). A C record of the
library is named as its interface names it, by the library's own names, and the wire names
it so: `kit::Data` is `struct_Data` where the library holds a function `Data`, whatever the
ported file reaches, and a pointer to it `ptr[struct_Data]`
(`"kit/kit-c/data" ++> duo.rec { struct_Data }`). An operator that is no member is the
function the interface binds for it, `op_`, the operator's name and its parameters' types,
called with its operands, and the wire names it by its operator's name (`op_sub`):
`c - 2` of `tally::operator-(const Counter &, int)` is `op_sub_Counter_i32(c, 2)`, and `"<" + s` of the
standard library's `operator+(const char *, const std::string &)` is its instance,
`op_add_ptr_T0_std_basic_string[i8, std_char_traits[i8], std_allocator[i8]](ptr[i8]("<"), s)`.
A standard operator import such as `op_add` includes overloads from the namespaces of the
standard types in use. For example, adding a duration to a time point selects
`std::chrono::operator+`. The shim lets C++ deduce the operator's template arguments when
Clang verifies that deduction selects the same declaration and specialization.
Two operator templates whose parameters are written alike but for a class's template
arguments, as the standard library's `operator<<` of a `basic_ostream<C, T>` and of a
`basic_ostream<char, T>` with a C string are, are each named with the class's arguments: with
`Sink<C, T> &operator<<(Sink<C, T> &, const char *)` and
`Sink<char, T> &operator<<(Sink<char, T> &, const char *)` of `duo`, `s << "ab"` over a
`Sink<char, int>` is `op_shl_duo_Sink_char_T0_ptr_char[i32](s, ptr[i8]("ab"))`, and over a
`Sink<int, int>` `op_shl_duo_Sink_T0_T1_ptr_char[i32, i32](w, ptr[i8]("ab"))`.
An operator a class declares its friend and defines, which nothing else declares (a hidden
friend, found only by argument lookup, as llvm's `decl_iterator`'s `operator!=` is), is one
of these: a function of the class's library, which its reading finds through the class
(`m2 != m3` of `tally::Mark`'s friend is `m2 != m3`, which check binds to it). A function the library declares
and defines out of line, in its archives, is bound as one its headers define. A function of
C's linkage a library declares (`extern "C"`, llvm-c's `LLVMBuildAdd`) is a name of the
library's module, with its classes, called as a C function is (`tally_sum(2, 3)`). A function
a header of the library's directory declares that no listed header is or includes is that
header's module's, as a class there is: `extra.h`'s `extra_twice`, which tally's table does
not list, is `tally.extra ++> app.use { extra_twice }`. A function of a C library with
sources, whose header a source reaches through an include directory of its module's table, is
called by its C name, as a function of the system's C library is: C has no overloads, so it
has no key (`cpool_total(v.data(), 3)`, by `cpool.include.cpool ++> duo.pr { cpool_slot_s,
cpool_total }`).

A call of an instance of a function template is named by its template arguments, as a member
template's is, every template argument written, a deduced one too, and a pack's in order; the
instance is the ported module's, made in its unit, which includes what the source includes.
Free templates with the same name in distinct namespaces keep separate Jac names. With
`gauge::get` and `other::get`, the call `gauge::get(42)` becomes `gauge_get[i32](42)`.
A pack inside a parameter type expands in order. For `num(const Nest<T...>&)` with a
leading integer template parameter, `num<2>(x)` on a `Nest<int, int>` becomes
`num[2, i32, i32](x)`. An empty class pack such as `Nest<>` becomes `Nest[]`.
An assignment through a free template's mutable reference result uses the address of the
selected element, including `std::get<0>(pair) += 1`.
An empty member template pack is written `[]`. For example, `Matches::count<>(7)` becomes
`Matches.count[](7)`, distinct from an ordinary overload `Matches.count(7)`. A
library's template is named as an overload set's member is, by the parameters it does not make,
so that a function of its name that is no template is named by its own: `tally::kept(c)` is
`kept_[Counter](c)`, `tally::kept("four")` is `kept_ptr_i8("four")`, and `kit::boxed(&st)` of
a local `Stock st` of the source's own module is `boxed[ptr[Stock]](addressof(st))`. One of a
header of the source's own C++ module is called by its name: `duo::doubled(true)` is
`doubled[bool](True)`, `duo::summed(1, u, 2.0)` of an `unsigned` local is `summed[&mut u32,
float](1, addressof(u), 2.0)`, and `duo::summed(k)`, which gives the pack nothing, is
`summed(k)`. One made with a class is named with it, the class imported from the header that
declares it: `duo::Finish<Twice>(&s)` of `template <class Wrap> void Finish(Slot *s)` is
`Finish[Twice](addressof(s))`, and given as a function without a call (`apply(&s,
duo::Finish<Twice>)`) it is named the same way, `apply(addressof(s), Finish[Twice])`. A value
parameter's argument is its value: `duo::scaled<-2>(2.5)` is
`scaled[-2, float](2.5)` and `duo::signed_by<false>(k)` is `signed_by[False](k)`. A
parameter that is a pointer to a function is given the function by its name:
`duo::named<Wrap, near>` of `template <typename T, int (*F)(const typename T::HandleType *,
int)> int named(T *wrap, int n)` is `named[Wrap, near]`, and a C library's function is named
the same way (`summed_by[Pool, cpool_total]`). A pointer
variable a pack takes by reference is given as its place, as a number is: `duo::initials(k,
name)` of a `const char *name` is `initials[&mut ptr[i8]](k, addressof(name))`. A mutable
reference to a function pointer (`void (*&callback)(void*)`) takes the pointer's address,
`ptr[Callable[[ptr], None] | None]`. A local or parameter whose address is taken keeps the
native function pointer in the frame so a replacement is visible at its next call. In a
template argument, `Callable[[ptr], None] | None` names `void (*)(void*)`, while
`Callable[[ptr], None]` names `std::function<void(void*)>`. The function type itself,
`void(void*)`, is `c_function[[ptr], None]`. A forwarding constructor
keeps the reference to the pointer in its template arguments, as in
`std_thread.make[&mut (Callable[[ptr], None] | None), &mut ptr]`. A function given directly
deduces a reference to the function, `&c_function[[ptr], None]`. Within a template
argument a callback retains the qualification of what a pointer points to. For example,
`void (*)(const Device*)` is `Callable[[ptr[const[Device]]], None] | None`. An array
taken by reference (`const char (&)[N]`) is the array's place, a `ptr[array[T, N]]`, and a
string literal given to it is the address of its bytes: `duo::firsts("ab")` is
`firsts(ptr[array[i8, 3]]("ab"))`, and `duo::lettered("name")` of `template <unsigned
long N> int lettered(const char (&s)[N])` is `lettered[5](ptr[array[i8, 5]]("name"))`.
A number among a function template's or a member template's arguments is named for each
target as a class template's is: `int` where it is the type `intptr_t` is, else its width's
name, else its C name, so `long` and `long long` name two instances on every target:
`duo::twice<long>(k)` is `twice[int](int(k))` on Linux and macOS and `twice[c_long](k)` on
Windows, `duo::twice<long long>(k)` is `twice[c_longlong](int(k))` on Linux,
`twice[i64](int(k))` on macOS and `twice[int](int(k))` on Windows, and `s.by<long long>(3)`
of a member template is `s.by[c_longlong](3)` on Linux.

An overloaded assignment evaluates its right operand before its destination. For
`s.dest() = s.make()`, Jac holds the result of `s.make()` in a local before it calls
`s.dest()`. A temporary stays alive through the assignment. A compound assignment
such as `m.dest() += m.n` reads the scalar value before `dest()` can change it.

A member that has both a form taking a class by `const T&` (or by value) and one taking it by
`T&&` gives the second as `<name>_move`: `a = b` is `a.op_assign(b)` (or the copy's name among
`operator=`'s overloads, such as `op_assign_std_string`), `a = std::move(b)` is
`a.op_assign_move(b)`, which leaves `b` as the class's move leaves it, and `v.push_back(p)` of
a temporary is `v.push_back_move(p)`. A constructor that has both forms is named so too:
`std::ostringstream url(s)` calls `make_std_string_u32`, `std::ostringstream
url(std::move(s))` calls `make_std_string_u32_move`. A member template, or a template
constructor, of the same name and as many parameters counts as the first form, whether or not
the program makes an instance of it, so the name is the class's alone and never what else the
program makes: `std::filesystem::path` declares a template constructor taking `const
Source&` (`make[std_string, None](q, ...)` where a program writes `std::filesystem::path
r(q)`), and `std::filesystem::path p(std::string("a/bc"))` calls
`make_std_string_format_move` with the temporary in every program.

A retained class can implement `a = a` and `a = std::move(a)` with observable effects.
For a direct local or a reference bound to it, the generated method takes one mutable
receiver. The native call uses that receiver for both operands of the overload Clang chose.
This requires an assignment taking the same class by reference, returning a reference or
`void`, and a directly bound native implementation. Port reports a source diagnostic if a
translated operator would need overlapping loans of the receiver.

A class argument passed as `T&&`, or by value when the class only moves, needs an exclusive
borrow (`&mut T`). The native call can change the source, which stays alive in its moved-from
state. A `const T&&` parameter takes a shared borrow (`&T`). The call still selects the const
rvalue overload, even when the class also declares one taking `T&&`.

An argument a call of a library's
member or constructor leaves to its parameter's default is left out, as the interface gives
the default: `std::ostringstream url(std::move(s))`, whose mode is `std::ios_base::out` by
default, is `std_ostringstream.make_std_string_u32_move(s)`. The interface gives a default
that is a constant; one that is not (`void Take(int n, const Buf &b = buf(2, 5))`) port
writes where the call left it out, as C++ evaluates it there: `s.Take(n)` is `s.Take(n,
buf(2, 5))`.
A class's move constructor is its `make_move`:
`tally::Pocket q = std::move(p);` is `q: Pocket = Pocket.make_move(p);`, and `p` stays its owner,
dropped where its scope ends, as C++ destroys what it moved from. `std::move(x)` and
`std::forward<T>(x)` are nothing by themselves: they are `x`, and where C++ then calls a move
constructor or a move assignment, port calls it.

A pointer to a library object converted to one of its class's bases is the object where the base
is its class's first, as its interface derives it (`tally::Named *nm = &item;` is
`nm: Named = item;`), and otherwise the object's address moved by where that base lies in it, as
Clang lays the class out: `tally::Sized *sz = &item;` is
`sz: Sized = Sized.__neojac_view(ptr(int(item.__neojac_part()) + 8));`. A conversion to
a virtual base is refused. A member function of a virtual base is called on the object itself,
which the interface gives it as its class's own, and C++ finds the base where the object holds
it: `url.good()` of a `std::ostringstream url` is `url.good()`.

An integer cast to a library class pointer, such as `reinterpret_cast<State *>(1)`, gives
a borrowed view of that address. Zero gives `None`. No constructor or destructor runs.
Casting it back to an integer reads the native address, including for sentinel pointers
that the C++ code compares without dereferencing.

A pointer to a library class can address a sequence of objects. For `const Slice *keys`,
`keys[i]` and `*(keys + i)` borrow the object at the same address. Port uses the size Clang
gives `Slice` on that target, including padding. Comparisons use the C++ addresses, and the
difference between two pointers counts elements. Updating a local or a field with `++`, `--`,
`+=` or `-=` advances it by the same stride. The owner of the array keeps its elements alive
and destroys them.

The same rule applies to a fixed array of class objects in a retained header. For example,
if a C++ `Shelf` holds `Box boxes[3]`, a ported method that calls `boxes[i].put(n)` updates
the element inside the shelf. The field lends the first box, and indexing uses the size of
`Box` on the selected target. C++ constructs and destroys the boxes with the shelf.

For `std::sort(table.begin(), table.end(), table.less)`, the two bounds can share one
exclusive loan of the range. Clang must resolve the standard `sort` or `stable_sort`
and show that both accessors only read the same inline array or array owned by
`std::unique_ptr`. Jac also checks that the receiver is one unaliased local owner and
that evaluating the comparator cannot access it. A live loan of an element still
prevents the sort. If the element is a nested class of a template, a pointer to it
and a reference in the comparator both use the same class definition.

When a reference starts at a member reached through an indexed pointer, the port keeps
a local handle to the member. For example, `const Key& k = rows[i]->key;` still reads
the original key after an update. A class pointer stored in a C-layout header record
keeps its native address in the record, including the null address.

A translated function returning `Level *&` returns the address of the pointer slot
as `ptr[ptr]`. For example, `pick(x, y) = p` updates the slot selected by `pick`.
Every return path must select storage that outlives the call, such as a reference
parameter or a function-local static pointer. Keeping the address of a local owner
in static storage after the owner expires fails with `E1306`.

A local C++ array can hold borrowed object pointers. For example,
`rows[i] = job.view(); read(rows.data(), n);` keeps the loan of `job` through the
call to `read`. Clang checks the accessor body to establish that the slot belongs
to the array. A direct index into a fixed member array and an index into an
owned `std::unique_ptr<T[]>` member both qualify. Copying or moving the array
carries the loans in its slots. Returning a pointer to a local object, or
storing that loan in a caller's array or in shared static storage, fails
with `E1306`.

A slot can hold a pointer from `new` or a borrowed pointer. Reading through
`rows.data()` keeps that distinction. A `delete` that could destroy a borrowed
object fails with `E1334`. The check considers all slots of the same array
together, so a possible loan in another element can also prevent adoption.

When a native record contains `Spot *slots[2]`, a braced initializer `{&t, nullptr}`
becomes `array[ptr, 2](addressof(t).__neojac_part(), ptr())`. Indexing the field reads
or writes that same storage. A copy of the record carries each field's loans, including
through nested records and conditional choices. One field can hold a fresh allocation
while another borrows a local. All elements of an array share one set of possible loans.
A class whose constructor stays in C++ can also retain the pointers it received.
Trying to adopt a pointer that might still be borrowed fails with `E1334`.

A pointer to a pointer to a library object is what the library's interface writes for one, `ptr[ptr]`:
a place that holds the object's address. `Spot **p = new Spot *(&t);` is `p: ptr[ptr]` made by
C++'s own `operator new` and given `addressof(t).__neojac_part()`; `*p` is the handle it holds,
which owns nothing. The same rule applies to `p[i]` in a sequence of pointer slots.
Read the selected address once and use `None if address.is_null() else
Spot.__neojac_view(address)`. The assignment `*p = e;`
is `p[0] = e.__neojac_part();` (`p[0] = ptr();` for `nullptr`, and
`(e.__neojac_part() if e is not None else ptr())` for an `e` that may be null); `delete p;` is
`op_delete(ptr(p));`; and `p` is given as it is to a library's function
that takes a `Spot **`. In `Spot *q = (*p = next());`, evaluate `next()` once before
locating the slot. Store its address and give `q` the object or `None`. The same order
applies when a C struct holds the pointer. A local or parameter whose address another
function takes has one native slot. For `WritableFile *file; open(&file);`, the call is
`open(addressof(file));` and a subsequent read of `file` borrows the object at the address
the call stored there. A native reference to the pointer itself also uses that slot.
Given `Spot *p`, both `Spot *&` and `Spot *const&` take `addressof(p)`. A write through
the first is visible through the second during the call, including a change to or from
null. System library calls taking a const reference to the pointer, such as
`items.push_back(p)`, leave the slot unchanged. Jac checks visible user definitions
for writes even through a cast that removes the qualification. A parameter of type
`const Spot **` can still replace the pointer. A local reference can choose a slot, as in
`const Spot *&kept = use_first() ? first : other;`. The condition runs once when
the reference binds. A write through `kept` changes the selected pointer.
The pointer read or set through its own
address, `*&s`, as a macro given `&s` for its out-parameter writes it (Node's
`ASSIGN_OR_RETURN_UNWRAP(&ctx, ...)`), is the pointer itself: `*&s = Slot::FromHandle(h);` is
`s = Slot.FromHandle(h);`, and `*&s == nullptr` is `s is None`.

An instance of a template of the C++ standard library over a library's type, a class, an enum
or a typedef alike, is made in that library's reading, which the reader names by the headers
that declare each type the instance names (`std::optional<llvm::Reloc::Model>` in LLVM's), and
one over C's types alone in libcxx's. Port asks for the very instance the source names, each
argument as Clang resolved it, so its members are the ones the source calls: `std::vector<const
int *>` is `std_vector[ptr[i32]]`, its `push_back` the instance's own. A pointer to a library's
class among the arguments is `ptr[T]`, an instance apart from the one over the class by value:
`std::vector<tally::Guard *>` is `std_vector[ptr[Guard]]`, whose `op_index(0)` gives the
object's handle.

An instance over a C record held by value (`std::vector<crec_t> v(3);`, `crec_t` an
`extern "C"` struct) is read where the record is laid out: by the reading that declares the
record where a header of the file's own module does, by a C++ reading of a C module's headers
where the C module's does, and by libcxx's, given the record's fields, where only the file's
import block does. A store into what its `operator[]` gives goes through the record's address:
`v[2].len = 5;` is `v.op_index_at(2)[0].len = 5;`, as a store into a C record any function
gives by reference is (`slot().len = k;` is `slot_at()[0].len = u64.wrap(k);`).
A member of a class that stays C++'s that is a C record or a number is read as the value it
is (`self.mark_.data == ptr()`), and changed and addressed through its place, the member's
name and `_at`: in a member of `class Dial { Mark mark_; int k_; }`, `mark_.lo = k;` is
`self.mark__at()[0].lo = k;`, `mark_.hi += 1;` is `self.mark__at()[0].hi += 1;`, `&mark_` is
`self.mark__at()` and `&k_` is `self.k__at()`.
An instance of a module's own class template over another module's C record (`FSReq`'s base
`ReqWrap<cbuf_s>`, `cbuf_s` a C module's) is the template's module's class, whichever header
reads it first: that module's reading is given the record's header and makes it, and every
other reading of the module houses it there.

A record a system header declares that C could declare too (`struct stat`,
`napi_property_descriptor`, `sqlite3_module`) is C's, as in a C file: the file's import block
binds it with its fields, and a local of it C++ leaves unset (`struct stat st;`) is made zeroed.
A record a header of the file's own module declares that C could declare too (an `extern
"C"` block's `rec_t`, or a class with no base, no virtual function and no member C lacks)
is the plain record the module's interface binds it as, and port makes, copies and stores it
as it does a system header's: `rec_t r;` is made zeroed, and a constructor's `zero_(rec_t())`
and `copy_(given)` store the zeroed record and the copy.

## A unity build

A file its module compiles only inside another (a source that `#include`s it) is read as that
source reads it, and ports with it: when either is refused, so is the other (E4010 for the file
included, E4043 for the source that includes it), since one without the other is compiled nowhere.
In a unity build a function or a variable one file declares `static` is still every file's, so
the module of the file that defines it gives it to the others.

## Classes whose objects have one owner

A scalar or raw pointer field whose address C++ takes on an owned class has one slot of its
native type. For example, when a move assignment calls `std::swap(state_, rhs.state_)` on
two `const char *` fields, each object has its own `state_: array[ptr[i8], 1]`. The call
receives the addresses of `self.state_[0]` and `rhs.state_[0]`. Reading, initializing and
copying the field use that same element. A field holding a managed Jac object has no such
native pointer slot.

A member declared `= delete` supplies no executable operation. It neither makes an overload
of another member nor gives a class ownership through a deleted copy or move constructor.
A class of the file with a destructor, a copy constructor or a move constructor of its own, or
a member of such a class held by value (`struct Holder { Closer c; };`, whose objects C++ ends
with the member), with
no virtual function and never made by `new`, is an `obj` each of whose objects has one owner
(`own`): a local of it, a member of it and a parameter it takes by value are owners, and the
object ends where its owner's scope ends, the last made first, as C++ ends it. Its destructor is
`def __del__`, its copy constructor `def __copy__ -> C`, Jac's copy, whose `self` is the object
copied, its move constructor `static def make_move(o: &mut C) -> C`, and its `operator=`
`def op_assign(self: &mut C, o: &C) -> &mut C` (or `op_assign_move`), the names a library class's
have in its interface; each is called where Clang's tree says C++ calls it
(`copier_taken(a.__copy__())`, `return t.__copy__();`, `c.op_assign(a);`,
`n = c.op_assign(b).n;`), and none is where C++ makes the object in its place (a local returned, a
temporary that initializes). Its other constructors are its `make`, as a struct's are. A member of
such a class is a field that owns it and has no default, `has kept: own Guard;`: the holder's
constructor makes it, by the initializer C++ is given or by the default constructor C++ runs where
none is (`made: Shelf = Shelf(kept=Guard.make(m), tick=Tick.make());`, `self.bag = Bag.make(k);` in
an `init`). Port writes nothing to end it: an object's own fields end right after its `__del__`,
the last declared first, as C++ ends members; a holder written as an `obj` ends it in `destroy`, after
its own body, `del self.tick;`, since `delete` runs there. A reference to such an object is a borrow of it, under
Jac's region rules: `Guard &` is `&mut Guard` and `const Guard &` is `&Guard`, in a parameter
(`mark_lent(&mut g, 1)`), a local (`again: &mut Guard = lent_back(&mut g);`) and a result, which
gives back a reference parameter or lends a member of its object: `Guard &held() { return kept; }`
is `def held(self: &mut Shelf) -> &mut Guard { return &mut self.kept; }`, its receiver lent with
it. Every member function whose result is a reference to such an object is written so, `T &` as
`-> &mut T` and `const T &` as `-> &T`, whatever it gives back: a member, a reference it was given,
or the object itself, `operator=` among them (`Guard &raised(int k) { mark += k; return *this; }`
is `def raised(self: &mut Guard, k: i32) -> &mut Guard { self.mark += k; return self; }`), which
lends its receiver back and does not keep it, so `g.raised(1).raised(2)` leaves `g` its owner. A
nested block that holds owners of it is a `do` block, which ends them where the block ends. A
reference kept in a member, one returned from what is neither `*this`, a member of `this` nor a
reference parameter, one bound to a temporary, a pointer to such an object, and a copy or an assignment by a
member C++ gives the class implicitly, are refused.

A class of the file that derives a library's class whose destructor runs code (one Clang finds
not trivial) has a destructor so too, its base's: a local of it is `own`, `kept: own Held =
Held.make(k);` of `Held kept(k);`, and ends where its block ends, as C++ ends it, though
nothing names it after it is made.

A library class whose allocation operators prevent ordinary dynamic allocation can still
have automatic objects. Port gives its constructor aligned storage in the caller's frame,
using the size and alignment Clang records for that target. The owner calls the destructor
at scope exit. The storage lasts until the function returns.

## Classes written as an `obj`

A class with virtual functions is an `obj`, and so is a class the run makes with `new` anywhere
(`new Addon(env)` in one file makes `Addon` an `obj` in every file of the run), if its base is
one too. Such a class is held by reference as C++ holds it by
pointer: `Shape *`, `Shape &` and `const Shape &` are all `Shape`, and a call of a virtual
function dispatches as C++'s does. A class of pure virtual functions and other functions, with
no data member, no constructor and nothing static, whose base, if it has one, is such a class
too, is an [interface](../language/interfaces.md): its functions with a body are its defaults,
and a pointer or a reference to it is `dyn Shape`. Its one base, if it has one, is its base in Jac, from another
file's module where that file declares it. Its constructor is its `init`, a base class
initializer `super.init(...)` (and `super.init()` where C++ runs the base's default
constructor; a library's class as a base, one of the module's header or of a header library,
is given its arguments by the name its interface gives the constructor, as the table says),
and `new Square(2.0)` is `Square(2.0)`. A constructor or an assignment declared `= delete`,
and one declared `= default`, is none of the `obj`'s: C++ refuses the one, and makes the other
as Jac makes the object, of its fields' values (`Counter() = default;` beside
`Counter(const Counter &) = delete;` is an `obj Counter` with no `init`). Of two
constructors a program runs (a `= default` one of no parameters is one), the second is
refused.
For a library class, `using Base::Base` exposes the non-template constructors Clang
selects for the derived class. They keep the base parameter types and defaults. A derived
declaration hides an inherited constructor with the same signature. Deleted, inaccessible
and ambiguous inherited constructors provide no factory.
Its destructor is `def destroy`, and `delete s;` is `s.destroy();`. A destructor with its
own body uses `defer` for member and base cleanup, including on an early `return`. The
destructors run where `delete` runs them, the subclass's first, and Jac frees the object when
nothing holds it. A pure virtual function is `abst`, and `Base::area()` called on an object is
`Base.area(s)`, which does not dispatch. Through an interface every call dispatches, so its
`Shape::name()` called on `this` in a subclass is `super.name()`, the interface's own
definition, and called on another object it is `Shape.name(s)` where no subclass gives its own
`name`, and refused where one does. For a native base, `Base::read()` on the subclass's own
receiver calls `super.read()` when the immediate base is known. A nonvirtual call through a
named ancestor, `d.Base::read()`, is `Base.read(d)`, even when a derived method hides it.
The receiver selects the const or mutable overload. Where a virtual call skips an override,
names a pure virtual definition or uses a different receiver, the native interface binds
the exact qualified call selected by Clang on demand. For classes translated to Jac objects,
port refuses a method that hides a nonvirtual base method. A C++ base pointer still calls
the base method there, whereas Jac would dispatch to the override.

An object made by `new` and given where C takes a `void *` (a callback's user data) is lent to
C: `hold(Tally())`, a counted reference C holds. `static_cast<Tally *>(ctx)` of that address is
`held[Tally](ctx)`, the object again, and `delete static_cast<Tally *>(ctx);` is
`held[Tally](ctx).destroy(); release(ctx);`: the destructors run there, once, and C's
reference goes. A call or field that gives the address is evaluated once. Even when the
destructor changes the field, release uses the original address. A null address skips both.
Where the address of an object of such a class goes to C at any point of its
life (decided per class across the run), C holds the object from its `new` to its `delete`:
`hub: Hub = held[Hub](hold(Hub()));`, each conversion of it to `void *` is `held_at(hub)`, its
address with no count of its own, and `delete hub;` is `hub.destroy(); release(held_at(hub));`.
For an automatic object passed through a native pointer, a local owner holds its address.
Leaving the scope runs the object's destructor if it has one and releases that address,
including when the function returns early.
When a local callback object stores the address of a reference parameter, the field
borrows the object. For example, `const Options* options;` becomes
`options: &Options | None = None`. The block `with hold(state) { ... }` registers the view
for synchronous calls. The callback reads `held[State](arg)` and cannot keep the view.

If a header that stays in C++ forward-declares a class defined in the source,
the definition stays in the retained header so both languages use the same class.
Eligible method bodies still move to Jac. A forward declaration in the same source
as its definition does not by itself prevent the class from moving to Jac.

When the source of a retained class includes a header that ports too, port uses the
header's retained declarations at the original include site. For example,
`use.kept.h` includes `local.kept.h` so the C++ shim sees the macros and types it needs
without defining an inline function a second time after its body has moved to Jac.

Two files that include the same installed header share its externally visible enum types.
Different values for the same member cause E5133. An enum in an anonymous namespace is
local to each translation unit.

A class owns its library members. A member whose destructor runs code can be cleared
when its lifetime ends. For example, `std::vector<int> xs;` becomes
`has xs: own std_vector[i32] | None = std_vector[i32]();`. After the destructor body,
`destroy` clears these fields in reverse declaration order with assignments such as
`self.xs = None;`, then calls `super.destroy();` when the base has a destructor.
Port generates `destroy` even if only the members need it. A field like `Cache memo;` uses
`Cache()` when Clang selects `explicit Cache(unsigned reserve = 0)` and the interface can
supply the default. A library member with no default constructor, such as
`tally::Counter kept;`, has no default value. Each `init` sets it.

A local of such a class made by a constructor, `TempConverter conv(this);`, is
`conv: TempConverter = TempConverter(self);` and `&conv` is `conv`. If a class used through
pointers also has an automatic instance, its local declaration registers
`defer { conv.destroy(); }` when the destructor or a member needs cleanup. The last object
constructed is the first destroyed, including on early return. An automatic instance of a
Jac subclass of a native C++ base owns the native part. For example, `Held item(k);` becomes
`item: own Held = Held(k);`. The native base destructor runs when the block ends, even if a
call through the base recovered the object with `held[Held]`. A class declared inside a function
can also be made directly from its fields. For `struct Frame { int n; std::string tag; };`,
`Frame f{42, {}};` is `f: own Frame = Frame(n=42, tag=std_string());`. The local owns the
object when its fields need cleanup. It can move into a vector on its last use.
Every copy of such an object (a copy
or move constructor, a copy assignment, a parameter, a result or a field by value) is refused,
so the local is the one object, and the Jac reference names it.

A pointer to such an object that may be null is `T | None`: a local, parameter, field or
result the run gives null or tests against null is (decided across the run), and so is every
one its value goes to, so no `T | None` reaches a place typed `T`. `NULL` is `None`, `p == NULL`
is `p is None`, `if (p)` is `if p is not None`, and a member of one that holds None raises
AttributeError where C++ would read through the null pointer.

A pointer to such an object that may be null given to C as a `void *`, a call
of a member function on `this` in its constructor or destructor (C++ dispatches there as the
class being made) and an overloaded virtual function are refused. A class the file
defines with more than one base or more than one constructor a program runs, or that a
class of the module's headers holds whole, stays C++'s, in the kept header (above).

When a reference parameter borrows a temporary of a class translated with one owner,
a `do` block holds that owner until the entire C++ expression finishes. In
`ready ? inspect(Guard(1)) : inspect(Guard(2))` only the selected arm constructs a guard.
The guards that were constructed are destroyed in reverse order. When a local reference
extends the lifetime instead, `const Guard &g = Guard(k);` gives a local owner and
`g: &Guard` borrows it until the enclosing scope ends. A local `Guard &&g = Guard(k);`
similarly borrows its temporary as `&mut Guard`. A `const Guard &&` borrows it as `&Guard`.
Binding `Guard &&g = std::move(original);` to a named object does not run a move constructor.
Binding through `std::move(Guard(k))` would leave a dangling reference at the semicolon, so
port refuses it. Volatile rvalue references to translated classes are also refused.

A parameter referring to a class port writes as an `obj` borrows that object when the
function is called directly and keeps no reference to it. For example, `Job &job` becomes
`job: &mut Job` and `const Job &job` becomes `job: &Job`. A function that keeps the object
takes it as a managed object. A reference to a class whose objects have one owner is a
borrow (above). A reference to
anything else, a number, a pointer, a record port writes as a struct or a C record, is its
address, a `ptr[T]` that `addressof` makes, read and written through `[0]` as C's pointer is:
a C++ reference is an alias nothing checks, as a pointer is. `void bump_by(int &n, const int &step)`
is `def bump_by(n: ptr[i32], step: ptr[i32])`, its body's `n += step` is `n[0] += step[0]`, and its
caller gives places, `bump_by(addressof(k), addressof(step))`; a constant one given a value is
given the address of a local that holds it (`bump_by(addressof(k), addressof(was_1))` after
`was_1: i32 = 2;`), which lives as long as the call's full expression, as C++'s temporary does:
made before the statement the call heads, and in a `do` block around the call where it heads
none (`int both = doubled(k + 1) + doubled(3);` is `was_4: i32 = k + 1;` and
`both: i32 = doubled(addressof(was_4)) + do { was_5: i32 = 3; doubled(addressof(was_5)) };`),
so a call C++ makes only sometimes, an operand of `?:`, makes it only then. Where the call's
object has an effect, which C++ sequences before the arguments, and is a pointer, or a
reference a call gives to an object of a library's class or of a class port writes as an
`obj`, the object is held first in a local, then the temporary is made, then the call:
`noisy_pointer(c, "pointer")->add(noisy_value(c, "after"))` is `was_4: Counter | None =
noisy_pointer(addressof(c), ptr[i8]("pointer"));` and
`was_4.add_[i32](noisy_value(c, ptr[i8]("after")))` in a `do` block. A temporary of a
library class that receives the call is an `own` local in that block, made before the
temporary argument and ended after it. A callee with an effect is refused. The `->` of a `std::unique_ptr` over a class of the file reads the handle, which has no effect: `session->Name(std::move(name))` is `do { was_1: own std_string = std_string.make_move(name); session.Name(addressof(was_1)); }`. `int &r = k;` is `r: ptr[i32] = addressof(k);`, `Counts &k = c->tally();`
is `k: ptr[Counts] = c.tally();`, `Counts &tally() { return counts; }` is
`def tally -> ptr[Counts] { return addressof(self.counts); }`, `tally_at(1) = 20;` of a
function giving `int &` is `tally_at(1)[0] = 20;`, and a member `int &at;` is
`has at: ptr[i32]`, which the constructor sets to the place it is given. A reference to an object
of a library class is its handle (above), and a `const` one a shared borrow of the place it is
given: `const std::vector<int> &c = xs;` is `c: &std_vector[i32] = addressof(xs);`, one to a
library's base class bound to a local object of a derived class lends that object (`const
Base &b = h;` is `b: &Base = addressof(h);`), and a
`const` member's `for (int x : v)` binds `__range1: &std_vector[i32] = self.v;`, whose
`begin()` and `end()` are the `const` ones C++ calls; a `const` reference to what a call gives
(the item of a range `for`) is its handle. A call taking a C record by reference receives
its address, including through a function pointer. A `const` reference can observe updates
through another parameter. Both `touch(s)` and `touch(std::move(s))` can
change `s`. The chosen C++ overload sees the original storage, or a temporary kept for
the call when the argument makes a new record.

A temporary that binds to a C++ constructor's reference parameter lives until the full
expression ends. In `read(Token(3))`, where `read` takes a `View` converted from
`const Token&`, the token stays alive while `read` uses the view. Only the selected arm
of a conditional creates its temporaries. They are destroyed in reverse construction order.

## What is refused

E4001 marks gaps in both mappings, including inheritance from a class port does
not write as an `obj`, the file's own class templates, a function template with a type
pack or a default when Clang supplied no concrete instance and it has no value parameters,
a header library's function template whose instance the call names by what is no class or
number type, a
standard library class the library keeps to itself (`std::__wrap_iter`) named but through a
local a call gives it to, a `std::bind` (refused once, at the bind: what its object is given to, held as or called as says nothing more), operators of the file's own classes but those the table maps,
a non-member operator the library's interface does not bind, among them an operator of the
C++ standard library over an instance a header library's reading makes (`p == nullptr` of a
`std::unique_ptr<tally::Counter>`), the destructor of a class
port does not write as an `obj`, an rvalue reference to anything other than a class object
or a C record, a reference
to a number in an `obj` field without native storage, a reference to a temporary made where
C++ evaluates it
only sometimes but one a parameter binds, a reference to a temporary a parameter binds where the
call's callee has an effect (the `->` of a `std::unique_ptr` over a class of the file has none) or its object is a class value an effect makes, except a temporary of a library
class or one made of
constants alone (`.FromMaybe(false)`), whose making no effect can tell from C++'s order, a
member operator
that takes a reference to what is no class object, lambdas,
a range `for` over an array whose variable is a reference to
its item, a conversion to a virtual base, exceptions, placement `new[]` outside numbers and
retained classes, a user-defined
placement allocator, placement construction or explicit destruction of a class written
as a Jac `obj`, a static data member whose destructor runs code, or an object with
exit destruction that has no unique owner in Jac, an array of objects of a class port
writes as an `obj`
outside the owned field case above, or of a library's class C++ does not copy and end as plain bytes, or of pointers to them where they are no list (`Closer cs[2];`, `Peg *ps[2];`, `std::string names[2];`: a Jac array holds
numbers, pointers, structs of plain data and such plain objects in place), the address of an entire array of a library's plain class (`&ps`), a call taking such an array by reference that Clang cannot fold, unlike `std::size(ps)` or `arraysize(ps)`, an item of one left to a default constructor the interface does not bind, `new[]` and
`delete[]` outside numbers, pointers and classes of retained C++ headers, an array initializer list on a `new[]`, a static data member another file defines with a new initializer, a member
of a library class its interface does not bind (a member template's instance whose arguments
are no class or number type among them), a member of a library class with no default
constructor in a class port writes as a struct, and a field of a C++ class a system header
declares that C could not declare.

A file-local C++ class object at namespace scope declared `thread_local` stays in the
source's `.kept.h` header. Each use in Jac reads it through a native accessor on the
calling thread. C++ constructs the object for that thread and destroys it at thread exit.
Inside a function, a default-initialized `thread_local` of a native C++ class has a
separate accessor for each declaration. The first visit on each thread constructs the
object, and every access reads that thread's object. An initializer with arguments,
zero-initialization before construction, or a qualified local is refused.

Jac files listed by a C module start with the program. Namespace initializers run
before a retained C++ `main`. A translated class with a destructor uses an owning
slot such as `glob:priv first: own Guard | None`. For that object or a native library
object that Clang marks for exit
destruction, the initializer registers cleanup with C's `atexit` after construction.
The callback clears the object's slot, so destructors follow the reverse order of
successful construction. A local static that is never reached registers nothing.

An unqualified, default-initialized `static` local of a native class with a zero-argument
constructor, such as `static std::string out;`, also has an accessor per declaration.
Its first successful construction gives all threads the same object. C++ owns its
storage and destruction. A pointer returned by `out.c_str()` still depends on the
string's contents and can be invalidated by a later change.

Other `static` locals whose initializers run code use a guard and a place beside the
function. `std_call_once` runs the initializer once, where the declaration is first
reached. A pointer to a class such as `static Item* item = find();`
starts as `None`. The initializer sets the pointer on the first successful call. No
constructor or destructor runs for a pointee just to initialize the pointer.
One of a class port writes as an `obj` is a place that holds
`None` until then, and a local of the declaration's name holds its object from where the
declaration stands. One of a library's class whose objects have one owner (`static
std::vector<std::string> names = named_from(k);`) is a place that holds `None` until then,
and each use reads the place; a use that lends it, to a reference parameter or a local
reference, is refused with E4048, as a Jac borrow never starts at a global.
The same restriction applies to an owning static local of a translated class.
E4048 also covers an initializer with no supported storage type (`static
tally::Plain p = tally::Plain(k);`), whose global Jac makes with a value before the
declaration is reached, and a `thread_local` one outside the case above. One a constant initializes
is a global beside its function, as C's is, and so is one whose initializer calls nothing and
reads only constant data: literals, arithmetic on them, enumerators and the elements and
fields of `const` objects of the file whose own initializers are of that kind, made at
program start, where nothing can tell when it was made: `static const size_t
kDecompressedSize = PROTOCOL_JSON[0] * 0x10000u + PROTOCOL_JSON[1] * 0x100u +
PROTOCOL_JSON[2];` in `parse_run`, of a `static const unsigned char PROTOCOL_JSON[]`, is
`glob parse_run_kDecompressedSize: u64 = u64(u32(PROTOCOL_JSON[0]) *% 65536 +%
u32(PROTOCOL_JSON[1]) *% 256 +% u32(PROTOCOL_JSON[2]));`. One that reads a `volatile`
object reads no constant data: the guard reads it where the declaration is first reached.
