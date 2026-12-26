"""How a Rust callback argument, as rustdoc JSON types it, becomes an owned value Jac can take."""

PRIMITIVES = {"bool", "char", "f32", "f64", "i8", "i16", "i32", "i64", "isize", "u8", "u16", "u32", "u64", "usize"}
INTEGERS = {p for p in PRIMITIVES if p[0] in "iu"}
STD_CRATES = {"alloc", "core", "std"}
RANGES = {"Range": "vec![r.start, r.end]", "RangeInclusive": "vec![*r.start(), *r.end()]"}


def bounds_of(generics, name):
    found = []
    for param in generics.get("params", []):
        if param["name"] == name:
            found += param["kind"].get("type", {}).get("bounds", [])
    for predicate in generics.get("where_predicates", []):
        bound = predicate.get("bound_predicate")
        if bound and bound["type"].get("generic") == name:
            found += bound["bounds"]
    return found


def callback_bounds(t, generics):
    return t.get("impl_trait") or (bounds_of(generics, t["generic"]) if "generic" in t else [])


def std_name(doc, path):
    """The bare name of a resolved path that may be a standard library item, else None."""
    entry = doc.get("paths", {}).get(str(path["id"]))
    full = entry["path"] if entry else path["path"].split("::")
    if len(full) > 1 and full[0] not in STD_CRATES:
        return None
    return full[-1]


def type_args(path):
    """The type arguments of a resolved path, or None if it has any other kind of generic argument."""
    args = ((path.get("args") or {}).get("angle_bracketed") or {}).get("args", [])
    return [a["type"] for a in args] if all("type" in a for a in args) else None


def convert(doc, t, named, defs):
    """(the type Jac receives, how the Rust argument becomes it) or None.

    The second item is a format string whose one `{}` is a variable of the Rust type `t`. Its result
    owns all it holds, so nothing borrowed from the caller reaches the handler. `named(doc, t)` is
    (exported name, canonical key) of a plain struct or enum, and `defs.is_clone(key)` says whether
    a borrow of it can be copied out. Sequences arrive as a Vec, and a range as its two bounds."""
    if t.get("primitive") in PRIMITIVES:
        return t["primitive"], "{}"
    ref = t.get("borrowed_ref")
    if ref:
        return None if ref["is_mutable"] else _borrowed(doc, ref["type"], named, defs)
    if "array" in t:
        return _sequence(doc, t["array"]["type"], named, defs, borrowed=False)
    path = t.get("resolved_path")
    if not path:
        return None
    alias, _ = named(doc, t)
    if alias:
        return alias, "{}"
    name, args = std_name(doc, path), type_args(path)
    if args is None:
        return None
    if name == "String" and not args:
        return "String", "{}"
    if len(args) != 1:
        return None
    if name == "Vec":
        return _sequence(doc, args[0], named, defs, borrowed=False)
    if name == "Option":
        inner = convert(doc, args[0], named, defs)
        if not inner:
            return None
        ty, expr = inner
        ref = args[0].get("borrowed_ref")
        if ref and ref["type"].get("primitive") == "str":
            expr = "{}.map(str::to_string)"
        elif expr != "{}":
            expr = "{}.map(|v| " + expr.format("v") + ")"
        return f"Option<{ty}>", expr
    if name in RANGES and args[0].get("primitive") in INTEGERS:
        bound = args[0]["primitive"]
        # A closure, so that the template names its input once.
        return f"Vec<{bound}>", f"(|r: std::ops::{name}<{bound}>| {RANGES[name]})({{}})"
    return None


def _is_str_f32(t):
    """Whether `t` is (&str, f32), a column and its width, which the native crate's ColumnWidth owns."""
    parts = t.get("tuple") or []
    if len(parts) != 2 or parts[1] != {"primitive": "f32"}:
        return False
    name = parts[0].get("borrowed_ref")
    return bool(name) and not name["is_mutable"] and name["type"] == {"primitive": "str"}


def _borrowed(doc, t, named, defs):
    """convert, for an input of type `&t`."""
    if t.get("primitive") in PRIMITIVES:
        return t["primitive"], "*{}"
    if t.get("primitive") == "str":
        return "String", "{}.to_string()"
    ref = t.get("borrowed_ref")
    if ref:
        inner = None if ref["is_mutable"] else _borrowed(doc, ref["type"], named, defs)
        return inner and (inner[0], inner[1].format("(*{})"))
    if "slice" in t:
        if _is_str_f32(t["slice"]):
            return "Vec<ColumnWidth>", "{}.iter().map(|&(column, width)| ColumnWidth::new(column, width)).collect::<Vec<_>>()"
        return _sequence(doc, t["slice"], named, defs, borrowed=True)
    if "array" in t:
        return _sequence(doc, t["array"]["type"], named, defs, borrowed=True)
    path = t.get("resolved_path")
    if not path:
        return None
    alias, key = named(doc, t)
    if alias:
        return (alias, "{}.clone()") if defs.is_clone(key) else None
    name, args = std_name(doc, path), type_args(path)
    if args is None:
        return None
    if name == "String" and not args:
        return "String", "{}.clone()"
    if len(args) != 1:
        return None
    if name == "Vec":
        return _sequence(doc, args[0], named, defs, borrowed=True)
    if name == "Option":
        inner = _borrowed(doc, args[0], named, defs)
        return inner and (f"Option<{inner[0]}>", "{}.as_ref().map(|v| " + inner[1].format("v") + ")")
    if name in RANGES:
        owned = convert(doc, t, named, defs)
        return owned and (owned[0], owned[1].format("{}.clone()"))
    return None


def _sequence(doc, element, named, defs, borrowed):
    """A Vec of the converted elements of a Vec, array or (borrowed only) slice."""
    inner = (_borrowed if borrowed else convert)(doc, element, named, defs)
    if not inner:
        return None
    ty, expr = inner
    if borrowed:
        # Copying or cloning every element is what to_vec does.
        expr = "{}.to_vec()" if expr in ("*{}", "{}.clone()") else "{}.iter()" + _collect(expr)
    else:
        expr = "Vec::from({})" if expr == "{}" else "{}.into_iter()" + _collect(expr)
    return f"Vec<{ty}>", expr


def _collect(expr):
    return ".map(|v| " + expr.format("v") + ").collect::<Vec<_>>()"
