"""Write typed Jac components for Rune Kit's builders from Rune's rustdoc JSON.

A builder is a public rune_kit struct with an inherent build(self, ..) that makes a view: it returns El,
or draws into the window's overlay layer (&mut Vec<El>). Each gets a component KitName that returns a
View. Where its new() takes only values Jac can pass, those are the component's props, and `configure`
chains further builder methods; otherwise `factory` returns the builder. What else build takes besides
the &Kit, such as a state snapshot, is a prop too. A layer builder also gets a Rust function in
native/src/kit_layers.rs that builds it at each view pass, where the layer is; the element it returns
takes the style, so one that returns none takes no style. A struct with a build method that cannot be called this way is listed, with the reason, in the
inventory.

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


def _named(t):
    """The last segment of the path of a struct or enum type, or ""."""
    return _last((t.get("resolved_path") or {}).get("path", ""))


def _prop_name(name, used):
    if not re.fullmatch(r"[a-z][A-Za-z0-9_]*", name):
        name = f"arg{len(used)}"
    elif name in RESERVED or name == "key":
        name = f"{name}_value"
    while name in used:
        name = f"{name}_value"
    used.add(name)
    return name


def _build_call(fn, exported):
    """(call, None) for a build method a component can call, else (None, why not). A call is
    (arguments, draws into the layer, returns El), each argument being "kit", "layer", "cx" or
    (name, Jac type, conversion, native name to import or None). `exported(type)` is the native name of
    a struct or enum type Jac can hold, or None."""
    output = fn["sig"]["output"]
    returns_el = _named(output or {}) == "El"
    args = []
    for name, t in fn["sig"]["inputs"][1:]:
        ref = t.get("borrowed_ref")
        target = ref["type"] if ref else {}
        inner = _type_args(target.get("resolved_path") or {})
        if ref and not ref["is_mutable"] and _named(target) == "Kit":
            args.append("kit")
        elif ref and ref["is_mutable"] and _named(target) == "Vec" and len(inner) == 1 and _named(inner[0]) == "El":
            args.append("layer")
        elif ref and not ref["is_mutable"] and _named(target) == "Cx" and len(inner) == 1 and "generic" in inner[0]:
            args.append("cx")
        else:
            args.append((name, t))
    layered = "layer" in args
    if not returns_el and not (layered and output is None):
        made = _named(output or {}) or "no view"
        return None, f"not a view: build returns {made}"
    # A method generic only in the state of the &Cx<S> it reads is called with the crate's App.
    states = {_type_args(t["borrowed_ref"]["type"]["resolved_path"])[0]["generic"]
              for (_, t), arg in zip(fn["sig"]["inputs"][1:], args) if arg == "cx"}
    if any(param["name"] not in states for param in fn["generics"]["params"]):
        return None, "build has generic parameters"
    for i, arg in enumerate(args):
        if isinstance(arg, str):
            continue
        name, t = arg
        ref = t.get("borrowed_ref")
        native = exported(ref["type"]) if ref and not ref["is_mutable"] else None
        # A View outlives its arguments. Obtain native borrows from fresh values at render time.
        converted = (f"Callable[[], {native}]", "{}()") if native else _prop(t)
        if converted is None or layered:
            return None, f"build takes {name}, which a component cannot pass"
        args[i] = (name, *converted, native)
    if "cx" in args and not layered:
        return None, "build takes &Cx, which only a view pass has"
    return (args, layered, returns_el), None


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
            if name == "key" and "id" not in given and "id" not in used:
                used.add("id")
                name = "id"
            else:
                name = _prop_name(name, used)
            props.append((name, *converted))
        return props
    return None


def classify(gen, scans, resolved):
    """The builders, [(canonical key, crate name, native export name, props or None for a factory, call)],
    and {canonical key: (crate name, reason)} for the structs with a build method that get no component."""
    docs, crate_doc, definitions = scans["linux"]
    defs = gen.Definitions(definitions)
    elsewhere = {
        target: gen.paths_of(other, others) for target, (other, others, _) in scans.items() if target != "linux"
    }
    types = {key: (via, tuple(path), choice) for via, path, kind, key, choice in resolved if kind in ("struct", "enum")}
    builders, skipped = [], {}

    def exporter(doc):
        def exported(t):
            path = t.get("resolved_path")
            if not path or _type_args(path):
                return None
            entry = doc["paths"].get(str(path.get("id")))
            row = entry and types.get("::".join(entry["path"]))
            if not row or any(row[:2] not in paths for paths in elsewhere.values()):
                return None
            return row[2]

        return exported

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
        calls = [_build_call(fn, exporter(doc)) for fn in builds]
        call, problem = next((c for c in calls if c[0]), calls[0])
        params = item["inner"]["struct"]["generics"]["params"]
        if call is None and problem.startswith("not a view"):
            skipped[key] = name, problem
        elif any("lifetime" in p["kind"] for p in params):
            skipped[key] = name, "borrows its input (a lifetime parameter), which a Jac value cannot keep"
        elif params:
            generics = ", ".join(p["name"] for p in params)
            skipped[key] = name, f"generic over {generics}, which no adapter fixes"
        elif call is None:
            skipped[key] = name, problem
        elif missing:
            skipped[key] = name, f"not exported on {', '.join(missing)}"
        else:
            builders.append((key, name, choice, _constructor(gen, doc, ident, item), call))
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


def _component(name, choice, props, call, el, layer_function):
    """(declaration, implementation) of one component."""
    args, layered, returns_el = call
    # A builder that takes the id keys its own element, which styled() must not key again.
    identified = any(prop == "id" for prop, _, _ in props or ())
    used = {prop for prop, _, _ in props or ()} | ({"factory"} if props is None else set())
    passed, build_params = [], []
    for arg in args:
        if arg == "kit":
            passed.append("render.kit")
            continue
        if isinstance(arg, str):  # the Rust function of a layer builder passes the layer and Cx
            continue
        given, jac, conversion, _ = arg
        prop = _prop_name(given, used)
        build_params.append(f"{prop}: {jac}")
        passed.append(conversion.format(prop))
    if props is None:
        params = [f"factory: Callable[[], {choice}]", *build_params]
        made = "factory()"
        body = []
    else:
        params = [f"{prop}: {jac}" for prop, jac, _ in props]
        params += build_params
        params.append(f"configure: Callable[[{choice}], {choice}] | None = None")
        arguments = ", ".join(conversion.format(prop) for prop, _, conversion in props)
        made = "builder"
        body = [
            f"builder = {choice}.new({arguments});",
            "apply = configure;",
            "if apply is not None {",
            "    builder = apply(builder);",
            "}",
        ]
    finished = []
    if returns_el:
        params.append("style: Style | None = None")
        if not identified:
            params.append('id: str = ""')
    if layered:
        body.append(f"return {made};")
        if returns_el:
            key = '""' if identified else "id"
            finished = [
                f"                lambda (element: {el}) -> {el} {{",
                f"                    return styled(element, style, {key}, render.kit);",
                "                },",
            ]
        implementation = [
            "    return SceneWidgetView(",
            "        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {",
            f"            return {layer_function}(",
            "                scene,",
            f"                lambda -> {choice} {{",
            *(f"                    {line}" for line in body),
            "                },",
            *finished,
            "            );",
            "        },",
            "    );",
        ]
    else:
        body.append(f"return {made}.build({', '.join(passed)});")
        implementation = [
            "    return WidgetView(",
            f"        build=lambda (render: Render) -> {el} {{",
            *(f"            {line}" for line in body),
            "        },",
            "        style=style,",
            *([] if identified else ["        id=id,"]),
            "    );",
        ]
    implementation = "\n".join([_signature("impl", name, params, " {"), *implementation, "}"])
    return _signature("def", name, params, ";"), implementation


def _layer_function(name, choice, call, el):
    """The Rust function that places a layer builder in a scene."""
    args, _, returns_el = call
    expressions = {"kit": "&paint.app.kit", "layer": "&mut paint.layer", "cx": "paint.cx"}
    built = f"make().build({', '.join(expressions[arg] for arg in args)})"
    params = ["scene: ComponentScene", f"make: impl Fn() -> {choice} + 'static"]
    if returns_el:
        params.append(f"finish: impl Fn({el}) -> {el} + 'static")
        built = f"finish({built})"
    else:  # it only draws into the layer, so it leaves nothing where it was placed
        built = f"{{\n        {built};\n        rune::el().absolute(0.0, 0.0).size(0.0, 0.0)\n    }}"
    return (
        f"pub fn {name}({', '.join(params)}) -> ComponentScene {{\n"
        f"    scene.built(move |paint| {built})\n"
        "}\n"
    )


def generate(gen, scans, resolved):
    """Jac and Rust files, component names, native imports and skipped builders."""
    builders, skipped = classify(gen, scans, resolved)
    el = next((choice for via, path, _, _, choice in resolved if via == "rune" and path == ["El"]), "El")
    used = _taken_names(gen) | {row[4] for row in resolved}
    header = '"""Rune Kit views. Generated by scripts/gen_rune_exports.py; do not edit."""'
    declarations, implementations, layers, kit_map = [header], [], [], {}
    imports = {el} if builders else set()
    for key, name, choice, props, call in builders:
        # Headless re-exports must not displace a themed tag such as KitButton.
        if key.startswith("rune_headless::"):
            name = f"Headless{name}"
        component = _component_name(name, choice, used)
        used.add(component)
        kit_map[key] = component
        layer_function = None
        if call[1]:
            layer_function = f"kit_layer_{gen.snake(choice)}"
            layers.append(_layer_function(layer_function, choice, call, el))
            imports |= {"ComponentScene", layer_function}
        declaration, implementation = _component(component, choice, props, call, el, layer_function)
        declarations.append(declaration)
        implementations.append(implementation)
        imports.add(choice)
        imports.update(arg[3] for arg in call[0] if not isinstance(arg, str) and arg[3])
    files = {
        "kit.jac": "\n\n".join(declarations) + "\n",
        "impl/kit.impl.jac": "\n\n".join(implementations) + "\n" if implementations else "",
    }
    # Written even with no layer builder, since lib.rs declares the module.
    files["native/src/kit_layers.rs"] = (
        "// Generated by scripts/gen_rune_exports.py from Rune's rustdoc JSON. Do not edit.\n"
        "// Rune Kit builders that draw into the window's overlay layer, built at each view pass.\n"
        "#![allow(deprecated, unused_imports)]\nuse super::*;\n\n" + "\n".join(layers)
    )
    return files, kit_map, sorted(imports), {key: reason for key, (_, reason) in skipped.items()}
