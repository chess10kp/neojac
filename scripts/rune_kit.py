"""Write typed Jac components for Rune Kit's builders from Rune's rustdoc JSON.

A builder is a public rune_kit struct with an inherent build(self, &Kit) -> El. Each gets a component
KitName that returns a View. Where its new() takes only values Jac can pass, those are the component's
props, and `configure` chains further builder methods; otherwise `factory` returns the builder. A struct
with a build method that cannot be called this way is listed, with the reason, in the inventory.

The generator module of gen_rune_exports is passed in as `gen`, so this does not import it.
"""
import re

# A constructor argument of one of these is a Jac value of the second, converted by the third.
PRIMITIVES = {
    "bool": ("bool", "{}"),
    "f32": ("float", "f32({})"),
    "f64": ("float", "{}"),
    "i32": ("int", "i32({})"),
    "i64": ("int", "{}"),
    "u32": ("int", "u32({})"),
    "u64": ("int", "u64({})"),
}
# Names a prop cannot have: Jac's keywords and types, what a JSX tag treats specially, and what a
# component's own signature and body use.
RESERVED = frozenset(
    "abs and any as assert async at await bool break by bytes can case check children class continue def "
    "default del dict disengage edge elif else entry enum except exit False finally float flow for from "
    "glob global has here if impl import in include init int is lambda list match node None nonlocal not "
    "obj or override pass postinit priv props protect pub raise ref report return root self sem set skip "
    "spawn static str super switch test to True try tuple type visit visitor wait walker while with yield "
    "apply builder configure factory render style".split()
)


def _last(path):
    return path.split("::")[-1]


def _type_args(path):
    args = (path.get("args") or {}).get("angle_bracketed", {}).get("args", [])
    return [a["type"] for a in args if "type" in a]


def _is_string(t):
    return t.get("primitive") == "str" or _last((t.get("resolved_path") or {}).get("path", "")) == "String"


def _prop(t):
    """(the Jac type of a prop, how it is passed to Rust) for an argument of type `t`, or None."""
    if t.get("primitive") in PRIMITIVES:
        return PRIMITIVES[t["primitive"]]
    ref = t.get("borrowed_ref")
    if ref:
        return ("str", "{}") if not ref["is_mutable"] and ref["type"].get("primitive") == "str" else None
    if _is_string(t):
        return "str", "{}"
    bounds = t.get("impl_trait", [])
    if len(bounds) == 1:
        trait = (bounds[0].get("trait_bound") or {}).get("trait")
        if trait and _last(trait["path"]) == "Into":
            into = _type_args(trait)
            if len(into) == 1 and _is_string(into[0]):
                return "str", "{}"
    return None


def _methods(gen, doc, item, name):
    """The public, documented inherent methods called `name` of a struct."""
    for impl_id in item["inner"]["struct"].get("impls", []):
        impl_item = doc["index"].get(str(impl_id))
        if not impl_item or gen.hidden(impl_item):
            continue
        impl = impl_item["inner"]["impl"]
        if impl.get("trait"):
            continue
        for ident in impl["items"]:
            method = doc["index"].get(str(ident))
            if (
                method
                and method.get("name") == name
                and "function" in method["inner"]
                and method.get("visibility") == "public"
                and not gen.hidden(method)
            ):
                yield method


def _takes_self(fn):
    inputs = fn["sig"]["inputs"]
    return bool(inputs) and inputs[0][0] == "self"


def _build_problem(fn):
    """Why a component cannot call this build method with the render's Kit, or None."""
    if fn["generics"]["params"]:
        return "build has generic parameters"
    rest = fn["sig"]["inputs"][1:]
    kits = []
    for _, t in rest:
        ref = t.get("borrowed_ref")
        if ref and not ref["is_mutable"] and _last((ref["type"].get("resolved_path") or {}).get("path", "")) == "Kit":
            kits.append(t)
    if not kits:
        return "build does not take &Kit"
    if len(rest) != 1:
        return f"build takes more than &Kit: {', '.join(name for name, _ in rest)}"
    output = fn["sig"]["output"] or {}
    if _last((output.get("resolved_path") or {}).get("path", "")) != "El":
        return "build does not return El"
    return None


def _constructor(gen, doc, ident, item):
    """[(prop name, Jac type, conversion)] of new() when Jac can pass all it takes, else None."""
    for method in _methods(gen, doc, item, "new"):
        fn = method["inner"]["function"]
        output = fn["sig"]["output"] or {}
        returns_self = output.get("generic") == "Self" or str((output.get("resolved_path") or {}).get("id")) == str(ident)
        generic = any("type" in p["kind"] and not p["kind"]["type"].get("is_synthetic") for p in fn["generics"]["params"])
        if _takes_self(fn) or not returns_self or generic or method.get("deprecation"):
            continue
        inputs = fn["sig"]["inputs"]
        given = {name for name, _ in inputs}
        props, used = [], set()
        for name, t in inputs:
            converted = _prop(t)
            if converted is None:
                return None
            # A builder's key is the component's id, as in the handwritten components.
            if name == "key" and "id" not in given:
                name = "id"
            elif not re.fullmatch(r"[a-z][A-Za-z0-9_]*", name):
                name = f"arg{len(props)}"
            elif name in RESERVED or name == "key":
                name = f"{name}_value"
            while name in used:
                name = f"{name}_value"
            used.add(name)
            props.append((name, *converted))
        return props
    return None


def classify(gen, scans, resolved):
    """The builders, [(canonical key, crate name, native export name, props or None for a factory)], and
    {canonical key: (crate name, reason)} for the structs with a build method that get no component."""
    docs, crate_doc, definitions = scans["linux"]
    defs = gen.Definitions(definitions)
    elsewhere = {
        target: gen.paths_of(other, others) for target, (other, others, _) in scans.items() if target != "linux"
    }
    builders, skipped = [], {}
    for via, path, kind, key, choice in sorted(resolved, key=lambda r: (r[1][-1], r[3])):
        if via != "rune_kit" or kind != "struct":
            continue
        found = defs.find(key)
        if not found:
            continue
        doc, ident = found
        item = doc["index"][ident]
        builds = [m["inner"]["function"] for m in _methods(gen, doc, item, "build")]
        builds = [fn for fn in builds if _takes_self(fn)]
        if not builds:
            continue
        name = path[-1]
        missing = [target for target, paths in elsewhere.items() if (via, tuple(path)) not in paths]
        problems = [_build_problem(fn) for fn in builds]
        if item["inner"]["struct"]["generics"]["params"]:
            skipped[key] = name, "has generic or lifetime parameters"
        elif None not in problems:
            skipped[key] = name, problems[0]
        elif missing:
            skipped[key] = name, f"not exported on {', '.join(missing)}"
        else:
            builders.append((key, name, choice, _constructor(gen, doc, ident, item)))
    return builders, skipped


def _taken_names(gen):
    """Every top-level name and import alias of the handwritten Jac modules, which a component must not take."""
    names = set()
    library = gen.CRATE.parent
    for path in sorted(library.glob("*.jac")):
        if not path.is_file() or path.name == "kit.jac" or path.name.endswith(".test.jac"):
            continue
        text = path.read_text()
        names.update(re.findall(r"^(?:async )?(?:def|obj|class|enum|glob|type)(?::\w+)? (\w+)", text, re.M))
        names.update(re.findall(r"\bas (\w+)\s*[,}\n]", text))
    return names


def _component_name(name, choice, used):
    for candidate in (f"Kit{name}", f"Kit{choice}", f"Kit{name}View"):
        if candidate not in used:
            return candidate
    n = 2
    while f"Kit{name}{n}" in used:
        n += 1
    return f"Kit{name}{n}"


def _signature(keyword, name, params, end):
    return f"{keyword} {name}({', '.join(params)}) -> View{end}"


def _component(name, choice, props, el):
    """(declaration, implementation) of one component."""
    if props is None:
        params = [f"factory: Callable[[], {choice}]"]
        body = ["return factory().build(render.kit);"]
    else:
        params = [f"{prop}: {jac}" for prop, jac, _ in props]
        params.append(f"configure: Callable[[{choice}], {choice}] | None = None")
        args = ", ".join(conversion.format(prop) for prop, _, conversion in props)
        body = [
            f"builder = {choice}.new({args});",
            "apply = configure;",
            "if apply is not None {",
            "    builder = apply(builder);",
            "}",
            "return builder.build(render.kit);",
        ]
    params.append("style: Style | None = None")
    # A builder that takes the id keys its own element, which styled() must not key again.
    identified = any(prop == "id" for prop, _, _ in props or ())
    if not identified:
        params.append('id: str = ""')
    head = f"build=lambda (render: Render) -> {el} {{"
    lambda_lines = [f"        {head}", *(f"            {line}" for line in body), "        },"]
    keywords = ["        style=style,"] + ([] if identified else ["        id=id,"])
    implementation = "\n".join(
        [_signature("impl", name, params, " {"), "    return WidgetView(", *lambda_lines, *keywords, "    );", "}"]
    )
    return _signature("def", name, params, ";"), implementation


def generate(gen, scans, resolved):
    """Jac files, component names, native imports and skipped builders."""
    builders, skipped = classify(gen, scans, resolved)
    el = next((choice for via, path, _, _, choice in resolved if via == "rune" and path == ["El"]), "El")
    used = _taken_names(gen) | {row[4] for row in resolved}
    header = '"""Rune Kit views. Generated by scripts/gen_rune_exports.py; do not edit."""'
    declarations, implementations, kit_map = [header], [], {}
    for key, name, choice, props in builders:
        component = _component_name(name, choice, used)
        used.add(component)
        kit_map[key] = component
        declaration, implementation = _component(component, choice, props, el)
        declarations.append(declaration)
        implementations.append(implementation)
    files = {
        "kit.jac": "\n\n".join(declarations) + "\n",
        "impl/kit.impl.jac": "\n\n".join(implementations) + "\n" if implementations else "",
    }
    imports = sorted({el} | {choice for _, _, choice, _ in builders}) if builders else []
    return files, kit_map, imports, {key: reason for key, (_, reason) in skipped.items()}
