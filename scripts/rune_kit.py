"""Write typed Jac components for Rune Kit's builders from Rune's rustdoc JSON.

A builder is a public rune_kit struct with an inherent build(self, ..) that makes a view: it returns El,
or draws into the window's overlay layer (&mut Vec<El>). Each gets a component KitName that returns a
View. Where its new() takes only values Jac can pass, those are the component's props, and `configure`
chains further builder methods; otherwise `factory` returns the builder. What else build takes besides
the &Kit, such as a state snapshot, is a prop too. A layer builder also gets a Rust function in
native/src/kit_layers.rs that builds it at each view pass, where the layer is; the element it returns
takes the style, so one that returns none takes no style. A struct with a build method that cannot be called this way is listed, with the reason, in the
inventory.

A few headless builders that are generic over the application state, or take a viewport, have a component
of their own with S fixed to the crate's App (see _SPECIALIZED); one whose Rust methods changed is listed
with why instead.

The generator module of gen_rune_exports is passed in as `gen`, so this does not import it.
"""
import re

import rune_types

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


def _methods(gen, doc, item, name=None):
    """Public documented inherent methods, optionally filtered by name."""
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
                and (name is None or method.get("name") == name)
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


def _renderers(gen, defs, key, public, el_key):
    """Find consuming setters of stored Fn callbacks returning Rune's El."""
    found = defs.find(key)
    if not found or not el_key:
        return {}
    doc, ident = found

    def canonical(t):
        path = (t or {}).get("resolved_path", {})
        entry = doc["paths"].get(str(path.get("id")))
        return "::".join(entry["path"]) if entry and not _type_args(path) else None

    result = {}
    for method in _methods(gen, doc, doc["index"][ident]):
        fn = method["inner"]["function"]
        inputs = fn["sig"]["inputs"]
        if len(inputs) != 2 or inputs[0] != ["self", {"generic": "Self"}]:
            continue
        output = fn["sig"]["output"]
        if output != {"generic": "Self"} and canonical(output) != key:
            continue
        bounds = rune_types.callback_bounds(inputs[1][1], fn["generics"])
        if not any(b.get("outlives") == "'static" for b in bounds):
            continue
        for bound in bounds:
            trait = bound.get("trait_bound", {}).get("trait", {})
            sig = (trait.get("args") or {}).get("parenthesized") or {}
            if _last(trait.get("path", "")) != "Fn" or canonical(sig.get("output")) != el_key:
                continue
            args = []
            for t in sig["inputs"]:
                ref = t.get("borrowed_ref")
                if ref and ref["is_mutable"]:
                    break
                inner = ref["type"] if ref else t
                key_name = canonical(inner)
                native = public.get(key_name)
                if native and key_name != el_key:
                    entry = doc["paths"][str(inner["resolved_path"]["id"])]
                    record = entry["kind"] == "struct"
                    if ref and not record:
                        break
                    args.append(("&" if ref else "", native, record))
                elif not ref and inner.get("primitive") in rune_types.PRIMITIVES:
                    args.append(("", inner["primitive"], False))
                else:
                    break
            else:
                result[method["name"]] = args
    return result


def _renderer_props(params, renderers, el, imports):
    """Borrow native records for the duration of the draw. Never store a callback's state in a View."""
    body = []
    used = {p.split(":")[0] for p in params} | RESERVED | {"id"}
    for method, args in renderers.items():
        if method in used:
            continue
        types, native, passed = [], [], []
        for i, (ref, name, record) in enumerate(args):
            if name not in rune_types.PRIMITIVES:
                imports.add(name)
            types.append(("&" if record else "") + name)
            native.append(f"a{i}: {ref}{name}")
            passed.append(("&" if record and not ref else "") + f"a{i}")
        callback = f"Callable[[{', '.join(types)}], View]"
        params.append(f"{method}: {callback} | None = None")
        draw = f"draw_{method}"
        signature = f"lambda ({', '.join(native)})" if native else "lambda"
        body += [
            f"given_{draw} = {method};",
            f"if given_{draw} is not None {{",
            f"    {draw}: {callback} = given_{draw};",
            f"    builder = builder.{method}(",
            f"        {signature} -> {el} {{ return {draw}({', '.join(passed)}).el(render); }}",
            "    );",
            "}",
        ]
    return body


def _component(name, choice, props, call, el, layer_function, renderers, imports):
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
        configured = _renderer_props(params, renderers, el, imports)
        params.append(f"configure: Callable[[{choice}], {choice}] | None = None")
        arguments = ", ".join(conversion.format(prop) for prop, _, conversion in props)
        made = "builder"
        body = [
            f"builder = {choice}.new({arguments});",
            *configured,
            "apply = configure;",
            "if apply is not None {",
            "    builder = apply(builder);",
            "}",
        ]
    if props is None and renderers:
        body = ["builder = factory();", *_renderer_props(params, renderers, el, imports)]
        made = "builder"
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


# The headless builders no generic rule covers: they are generic over the state S their lens borrows from,
# or take a [f32; 2] viewport. Each component fixes S to the crate's App, holds its state as a StateId,
# and builds the type-erased builder at each view pass, where that state can be read. The methods each
# one calls are checked against rustdoc first, as (struct, method): (argument types, returned type).
_COMBOBOX = "rune_headless::combobox::builder::facade::Combobox"
_ERASED_COMBOBOX = "rune_headless::combobox::builder::ErasedCombobox"
_COMBOBOX_STATE = "rune_headless::combobox::ComboboxState"
_COMBOBOX_OPTION = "rune_headless::combobox::ComboboxOption"
_GRAPH = "rune_headless::node_graph::view::facade::NodeGraph"
_ERASED_GRAPH = "rune_headless::node_graph::view::ErasedNodeGraph"
_GRAPH_STATE = "rune_headless::node_graph::state::NodeGraphState"
_GRAPH_CHANGE = "rune_headless::node_graph::types::NodeGraphChange"
_RECORDER = "rune_headless::shortcut::ShortcutRecorder"
_ERASED_RECORDER = "rune_headless::shortcut::ErasedShortcutRecorder"
_RECORDER_STATE = "rune_headless::shortcut::ShortcutRecorderState"

_HANDLER = (["impl Fn"], "Self")
_GRAPH_BUILD = (["&NodeGraphState", "[f32; 2]"], "El")
_GRAPH_NEW = {(_GRAPH, "new"): (["impl Fn"], "Self"), (_GRAPH, "into_erased"): ([], "ErasedNodeGraph"),
              (_ERASED_GRAPH, "key"): (["impl Into"], "Self"), (_ERASED_GRAPH, "build"): _GRAPH_BUILD}

_COMBOBOX_RUST = """pub fn kit_layer_headless_combobox(
    scene: ComponentScene,
    held: &StateId,
    key: impl Into<String>,
    options: ComboData,
    choose: impl Fn(&str) -> i64 + 'static,
    remove: impl Fn(&str) -> i64 + 'static,
    search: impl Fn(&str) -> i64 + 'static,
    configure: impl Fn({erased}) -> {erased} + 'static,
    finish: impl Fn({el}) -> {el} + 'static,
) -> ComponentScene {{
    let (held, key) = (held.clone(), key.into());
    let (choose, remove, search) = (Rc::new(choose), Rc::new(remove), Rc::new(search));
    scene.built(move |paint| {{
        let (choose, remove, search) = (choose.clone(), remove.clone(), search.clone());
        let builder = {facade}::<App>::new(
            key.clone(),
            state::<{state}>(paint.app, &held),
            &options.options,
            lens::<{state}>(&held),
        )
        .selected(options.selected.iter())
        .on_choose(move |app, option, tx| {{
            deliver(app, Some(tx), || choose(option));
        }})
        .on_remove(move |app, option, tx| {{
            deliver(app, Some(tx), || remove(option));
        }})
        .on_search_change(move |app, query, tx| {{
            deliver(app, Some(tx), || search(query));
        }})
        .into_erased();
        finish(configure(builder).build(&mut paint.layer))
    }})
}}
"""

_ERASED_GRAPH_RUST = """pub fn kit_layer_headless_erased_node_graph(
    scene: ComponentScene,
    held: &StateId,
    key: impl Into<String>,
    width: f32,
    height: f32,
    configure: impl Fn({erased}) -> {erased} + 'static,
    finish: impl Fn({el}) -> {el} + 'static,
) -> ComponentScene {{
    let (held, key) = (held.clone(), key.into());
    scene.built(move |paint| {{
        let builder = {facade}::<App>::new(lens::<{state}>(&held)).into_erased().key(key.clone());
        finish(configure(builder).build(state::<{state}>(paint.app, &held), [width, height]))
    }})
}}
"""

_GRAPH_RUST = """pub fn kit_layer_headless_node_graph(
    scene: ComponentScene,
    held: &StateId,
    key: impl Into<String>,
    width: f32,
    height: f32,
    changed: impl Fn(&str) -> i64 + 'static,
    configure: impl Fn({erased}) -> {erased} + 'static,
    finish: impl Fn({el}) -> {el} + 'static,
) -> ComponentScene {{
    let (held, key) = (held.clone(), key.into());
    let changed = Rc::new(changed);
    scene.built(move |paint| {{
        let changed = changed.clone();
        let builder = {facade}::<App>::new(lens::<{state}>(&held))
            .on_change(move |app, change, tx| {{
                let kind = match change {{
                    {change}::MoveNodes {{ .. }} => "move",
                    {change}::Reparent {{ .. }} => "reparent",
                    {change}::Connect {{ .. }} => "connect",
                    {change}::RemoveNodes {{ .. }} | {change}::RemoveEdges {{ .. }} => "remove",
                    {change}::SelectionChanged {{ .. }} => "select",
                }};
                deliver(app, Some(tx), || changed(kind));
            }})
            .into_erased()
            .key(key.clone());
        finish(configure(builder).build(state::<{state}>(paint.app, &held), [width, height]))
    }})
}}
"""

_RECORDER_RUST = """pub fn kit_layer_headless_shortcut_recorder(
    scene: ComponentScene,
    held: &StateId,
    key: impl Into<String>,
    content: impl Fn() -> {el} + 'static,
    label: impl Into<String>,
    allow_unmodified: bool,
    disabled: bool,
    begin: impl Fn() -> i64 + 'static,
    cancel: impl Fn() -> i64 + 'static,
    changed: impl Fn(&str) -> i64 + 'static,
    configure: impl Fn({erased}) -> {erased} + 'static,
    finish: impl Fn({el}) -> {el} + 'static,
) -> ComponentScene {{
    let (held, key, label) = (held.clone(), key.into(), label.into());
    let (begin, cancel, changed) = (Rc::new(begin), Rc::new(cancel), Rc::new(changed));
    scene.built(move |paint| {{
        let (begin, cancel, changed) = (begin.clone(), cancel.clone(), changed.clone());
        let builder = {facade}::<App>::new(
            key.clone(),
            state::<{state}>(paint.app, &held),
            content(),
            lens::<{state}>(&held),
        )
        .label(label.clone())
        .allow_unmodified(allow_unmodified)
        .disabled(disabled)
        .on_begin(move |app, tx| {{
            deliver(app, Some(tx), || begin());
        }})
        .on_cancel(move |app, tx| {{
            deliver(app, Some(tx), || cancel());
        }})
        .on_change(move |app, chord: Option<&rune::Shortcut>, tx| {{
            let chord = chord.map(|chord| chord.to_string()).unwrap_or_default();
            deliver(app, Some(tx), || changed(&chord));
            Ok(())
        }})
        .into_erased();
        finish(configure(builder).build())
    }})
}}
"""

# A Jac handler prop: (prop, argument of the Jac handler or "", the prop whose handler it falls back to).
_SPECIALIZED = (
    {
        "key": _COMBOBOX, "name": "HeadlessCombobox", "erased": _ERASED_COMBOBOX, "facade": _COMBOBOX,
        "types": {"state": _COMBOBOX_STATE, "option": _COMBOBOX_OPTION},
        "methods": {
            (_COMBOBOX, "new"): (["impl Into", "&ComboboxState", "&[ComboboxOption]", "impl Fn"], "Self"),
            (_COMBOBOX, "into_erased"): ([], "ErasedCombobox"),
            (_COMBOBOX, "selected"): (["impl IntoIterator"], "Self"),
            (_COMBOBOX, "on_choose"): _HANDLER, (_COMBOBOX, "on_remove"): _HANDLER,
            (_COMBOBOX, "on_search_change"): _HANDLER,
            (_ERASED_COMBOBOX, "build"): (["&mut Vec"], "El"),
        },
        "function": "kit_layer_headless_combobox", "rust": _COMBOBOX_RUST,
        "params": ["state: StateId", "options: Callable[[], ComboData]", "id: str", "selected: list[str] = []"],
        "passed": ["state", "id", "data"],
        "prelude": ["data = options();", "for picked in selected {", "    data.select(picked);", "}"],
        "handlers": [("on_choose", "str", None), ("on_remove", "str", "on_choose"), ("on_search_change", "str", None)],
        "imports": ["ComboData"],
    },
    {
        "key": _ERASED_GRAPH, "name": "HeadlessErasedNodeGraph", "erased": _ERASED_GRAPH, "facade": _GRAPH,
        "types": {"state": _GRAPH_STATE},
        "methods": _GRAPH_NEW,
        "function": "kit_layer_headless_erased_node_graph", "rust": _ERASED_GRAPH_RUST,
        "params": ["state: StateId", "width: float", "height: float", 'id: str = "node-graph"'],
        "passed": ["state", "id", "f32(width)", "f32(height)"],
        "handlers": [], "imports": [],
    },
    {
        "key": _GRAPH, "name": "HeadlessNodeGraph", "erased": _ERASED_GRAPH, "facade": _GRAPH,
        "types": {"state": _GRAPH_STATE, "change": _GRAPH_CHANGE},
        "methods": {**_GRAPH_NEW, (_GRAPH, "on_change"): _HANDLER},
        "function": "kit_layer_headless_node_graph", "rust": _GRAPH_RUST,
        "params": ["state: StateId", "width: float", "height: float", 'id: str = "node-graph"'],
        "passed": ["state", "id", "f32(width)", "f32(height)"],
        "handlers": [("on_change", "str", None)], "imports": [],
    },
    {
        "key": _RECORDER, "name": "HeadlessShortcutRecorder", "erased": _ERASED_RECORDER, "facade": _RECORDER,
        "types": {"state": _RECORDER_STATE},
        "methods": {
            (_RECORDER, "new"): (["impl Into", "&ShortcutRecorderState", "El", "impl Fn"], "Self"),
            (_RECORDER, "into_erased"): ([], "ErasedShortcutRecorder"),
            (_RECORDER, "label"): (["impl Into"], "Self"),
            (_RECORDER, "allow_unmodified"): (["bool"], "Self"), (_RECORDER, "disabled"): (["bool"], "Self"),
            (_RECORDER, "on_begin"): _HANDLER, (_RECORDER, "on_cancel"): _HANDLER,
            (_RECORDER, "on_change"): _HANDLER,
            (_ERASED_RECORDER, "build"): ([], "El"),
        },
        "function": "kit_layer_headless_shortcut_recorder", "rust": _RECORDER_RUST,
        "params": ["state: StateId", "content: Callable[[], View]", "label: str", "id: str",
                   "allow_unmodified: bool = False", "disabled: bool = False"],
        "passed": ["state", "id", "lambda -> {el} {{ return content().el(render); }}", "label", "allow_unmodified", "disabled"],
        "handlers": [("on_begin", "", None), ("on_cancel", "", None), ("on_change", "str", None)],
        "imports": [],
    },
)


def _shape(t):
    """A short spelling of a rustdoc type, to check a signature by."""
    if not t:
        return "()"
    if "primitive" in t:
        return t["primitive"]
    if "generic" in t:
        return t["generic"]
    if "borrowed_ref" in t:
        ref = t["borrowed_ref"]
        return ("&mut " if ref["is_mutable"] else "&") + _shape(ref["type"])
    if "slice" in t:
        return f"[{_shape(t['slice'])}]"
    if "array" in t:
        return f"[{_shape(t['array']['type'])}; {t['array']['len']}]"
    if "impl_trait" in t:
        traits = [b["trait_bound"]["trait"]["path"] for b in t["impl_trait"] if "trait_bound" in b]
        return "impl " + " + ".join(_last(path) for path in traits)
    return _named(t)


def _specialize(gen, defs, exported, spec):
    """(native names of the types it needs, None) when rustdoc shows what the component calls, else
    (None, why not). `exported(key)` is the native name of a type every target exports, or None."""
    names = {}
    for role, key in {"erased": spec["erased"], "facade": spec["facade"], **spec["types"]}.items():
        names[role] = exported(key)
        if not names[role]:
            return None, f"{_last(key)} is not exported on every target"
    for (key, method), (inputs, output) in spec["methods"].items():
        found = defs.find(key)
        matches = []
        if found:
            doc, ident = found
            for candidate in _methods(gen, doc, doc["index"][ident], method):
                sig = candidate["inner"]["function"]["sig"]
                given = [_shape(t) for name, t in sig["inputs"] if name != "self"]
                returned = _shape(sig["output"])
                # Self may be spelled out as the struct itself.
                if returned == _last(key):
                    returned = "Self"
                wanted = "Self" if output == _last(key) else output
                if given == inputs and returned == wanted:
                    matches.append(candidate)
        if not matches:
            wanted = f"({', '.join(inputs)}) -> {output}"
            return None, f"{_last(key)}::{method} is missing or no longer takes {wanted}"
    return names, None


def _specialized_component(component, spec, names, el, renderers=None, imports=None):
    """(declaration, implementation, Rust) of a specialized component."""
    erased = names["erased"]
    params = [p.format(el=el) for p in spec["params"]]
    body, handlers = list(spec.get("prelude", [])), []
    for prop, argument, fallback in spec["handlers"]:
        takes = "value: str" if argument else ""
        params.append(f"{prop}: Callable[[{argument}], int] | None = None")
        local = prop.removeprefix("on_") + "_handler"
        if fallback:
            body.append(f"{local} = {fallback.removeprefix('on_')}_handler;")
        else:
            signature = f"lambda ({takes})" if takes else "lambda"
            body.append(f"{local} = {signature} -> int {{ return 0; }};")
        body += [f"given_{local} = {prop};", f"if given_{local} is not None {{", f"    {local} = given_{local};", "}"]
        handlers.append(local)
    configured = _renderer_props(params, renderers or {}, el, imports)
    params += [f"configure: Callable[[{erased}], {erased}] | None = None", "style: Style | None = None"]
    passed = [p.format(el=el) for p in spec["passed"]] + handlers
    implementation = "\n".join([
        _signature("impl", component, params, " {"),
        "    return SceneWidgetView(",
        "        build=lambda (scene: ComponentScene, render: Render) -> ComponentScene {",
        *(f"            {line}" for line in body),
        f"            return {spec['function']}(",
        "                scene,",
        *(f"                {value}," for value in passed),
        f"                lambda (builder: {erased}) -> {erased} {{",
        *(f"                    {line}" for line in configured),
        "                    apply = configure;",
        "                    if apply is not None {",
        "                        return apply(builder);",
        "                    }",
        "                    return builder;",
        "                },",
        f"                lambda (element: {el}) -> {el} {{",
        '                    return styled(element, style, "", render.kit);',
        "                },",
        "            );",
        "        },",
        "    );",
        "}",
    ])
    rust = spec["rust"].format(el=el, **names)
    return _signature("def", component, params, ";"), implementation, rust


def generate(gen, scans, resolved):
    """Jac and Rust files, component names, native imports and skipped builders."""
    builders, skipped = classify(gen, scans, resolved)
    el = next((choice for via, path, _, _, choice in resolved if via == "rune" and path == ["El"]), "El")
    used = _taken_names(gen) | {row[4] for row in resolved}
    header = '"""Rune Kit views. Generated by scripts/gen_rune_exports.py; do not edit."""'
    declarations, implementations, layers, kit_map = [header], [], [], {}
    imports = {el} if builders else set()
    _, _, definitions = scans["linux"]
    defs = gen.Definitions(definitions)
    elsewhere = [gen.paths_of(docs, crate_doc) for target, (docs, crate_doc, _) in scans.items() if target != "linux"]
    public = {
        key: choice
        for via, path, kind, key, choice in resolved
        if kind in ("struct", "enum") and all((via, tuple(path)) in paths for paths in elsewhere)
    }
    el_key = next((key for via, path, _, key, _ in resolved if via == "rune" and path == ["El"]), None)
    targets = [gen.Definitions(scan[2]) for os, scan in scans.items() if os != "linux"]

    def renderers(key):
        common = _renderers(gen, defs, key, public, el_key)
        for target in targets:
            if not common:
                break
            other = _renderers(gen, target, key, public, el_key)
            common = {m: args for m, args in common.items() if other.get(m) == args}
        return common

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
        declaration, implementation = _component(component, choice, props, call, el, layer_function, renderers(key), imports)
        declarations.append(declaration)
        implementations.append(implementation)
        imports.add(choice)
        imports.update(arg[3] for arg in call[0] if not isinstance(arg, str) and arg[3])
    specialized = False
    for spec in _SPECIALIZED:
        key = spec["key"]
        if key not in skipped:
            continue
        names, problem = _specialize(gen, defs, public.get, spec)
        if problem:
            skipped[key] = skipped[key][0], f"{skipped[key][1]}; no App specialization: {problem}"
            continue
        del skipped[key]
        component = _component_name(spec["name"], names["erased"], used)
        used.add(component)
        kit_map[key] = component
        declaration, implementation, rust = _specialized_component(
            component, spec, names, el, renderers(spec["erased"]), imports)
        declarations.append(declaration)
        implementations.append(implementation)
        layers.append(rust)
        specialized = True
        imports |= {el, "ComponentScene", "StateId", names["erased"], spec["function"], *spec["imports"]}
    files = {
        "kit.jac": "\n\n".join(declarations) + "\n",
        "impl/kit.impl.jac": "\n\n".join(implementations) + "\n" if implementations else "",
    }
    # Written even with no layer builder, since lib.rs declares the module.
    files["native/src/kit_layers.rs"] = (
        "// Generated by scripts/gen_rune_exports.py from Rune's rustdoc JSON. Do not edit.\n"
        "// Rune Kit builders that draw into the window's overlay layer, built at each view pass.\n"
        "#![allow(deprecated, unused_imports)]\nuse super::*;\n"
        + ("use crate::slots::{lens, state};\nuse std::rc::Rc;\n" if specialized else "")
        + "\n" + "\n".join(layers)
    )
    return files, kit_map, sorted(imports), {key: reason for key, (_, reason) in skipped.items()}
