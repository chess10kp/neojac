"""Which of Rune's callback APIs Jac can call with no adapter, as `neojac check` answers.

Each linux callback candidate of the inventory becomes a lambda that calls it, written from its rustdoc
signature, in a temporary project under examples/. Only a clean check makes a probe `direct`. A check that
failed for any reason but the probes' own diagnostics raises ProbeError, so it is never read as an answer.
What the generator cannot write is left out.
"""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

import rune_types

REPO = Path(__file__).resolve().parent.parent
FN_TRAITS = {"Fn", "FnMut", "FnOnce"}
STD = {
    "String": "std.string", "Vec": "std.vec", "Option": "std.option", "Path": "std.path",
    "PathBuf": "std.path", "Cow": "std.borrow", "Duration": "std.time",
}
# Output that means the machine or the toolchain failed, whatever diagnostics came with it.
INFRASTRUCTURE = ("No space left on device", "Traceback (most recent call last)", "MemoryError",
                  "Cannot allocate memory", "could not compile")
TOML = '[project]\nname = "rune_probe"\n\n[packages]\nrune_api = { path = "../../libraries/rune_api" }\n'
ARCHWIRE = "graph layers { main; }\n\ngraph spaces { space demo: native { entry main; } app demo { run demo; } }\n"


class ProbeError(RuntimeError):
    """A check that says nothing about the probes."""


class Skip(Exception):
    """A signature the generator cannot write in Jac."""


def _traits(bounds):
    return [b["trait_bound"]["trait"] for b in bounds if "trait_bound" in b]


def _last(path):
    return path.split("::")[-1]



def _type_params(generics):
    return [p["name"] for p in generics.get("params", [])
            if "type" in p["kind"] and not p["kind"]["type"].get("is_synthetic")]


def _signature_of(t, generics):
    """(inputs, output) of a parameter that is a callback, else None."""
    if "function_pointer" in t:
        sig = t["function_pointer"]["sig"]
        return [i for _, i in sig["inputs"]], sig["output"]
    bounds = rune_types.callback_bounds(t, generics)
    for trait in _traits(bounds):
        if _last(trait["path"]) in FN_TRAITS:
            args = (trait.get("args") or {}).get("parenthesized") or {}
            return args.get("inputs", []), args.get("output")
    return None


def _converted(bounds):
    """X of an Into<X> or AsRef<X> bound, else None."""
    for trait in _traits(bounds):
        if _last(trait["path"]) in ("Into", "AsRef"):
            args = ((trait.get("args") or {}).get("angle_bracketed") or {}).get("args", [])
            if args and "type" in args[0]:
                return args[0]["type"]
    return None


class Writer:
    """Spells rustdoc types in Jac for one probe, collecting the imports they need."""

    def __init__(self, doc, names):
        self.doc, self.names = doc, names
        self.imports = {("rune_api.native", "App")}
        self.subs = {}

    def use(self, module, name):
        self.imports.add((module, name))
        return name

    def spell(self, t):
        if "primitive" in t:
            if t["primitive"] == "never":
                raise Skip
            return t["primitive"]
        if "generic" in t:
            if t["generic"] not in self.subs:
                raise Skip
            return self.subs[t["generic"]]
        if "borrowed_ref" in t:
            ref = t["borrowed_ref"]
            inner = self.spell(ref["type"])
            # Jac writes a borrowed str or number as the value itself.
            if ref["type"].get("primitive") in {"str", *rune_types.PRIMITIVES}:
                return inner
            return ("&mut " if ref["is_mutable"] else "&") + inner
        if "slice" in t:
            element = self.spell(t["slice"])
            # Slice[&T] cannot instantiate the runtime's ListSlice. The error is
            # reported in rust.jac, not at a call we could attribute it to.
            if element.startswith("&"):
                raise Skip
            return f"{self.use('rust', 'Slice')}[{element}]"
        if "tuple" in t:
            return f"tuple[{', '.join(map(self.spell, t['tuple']))}]" if t["tuple"] else "None"
        if "impl_trait" in t:
            target = _converted(t["impl_trait"])
            if target is None:
                raise Skip
            return self.owned(target)
        path = t.get("resolved_path")
        if not path:
            raise Skip
        args = ((path.get("args") or {}).get("angle_bracketed") or {}).get("args", [])
        args = [a["type"] for a in args if "type" in a]
        entry = self.doc["paths"].get(str(path["id"]))
        choice = entry and self.names.get("::".join(entry["path"]))
        if choice:
            name = self.use("rune_api.native", choice)
        else:
            name = rune_types.std_name(self.doc, path)
            if name == "Cow" and args == [{"primitive": "str"}]:
                # Probe an actual Jac string, not an unconstructible borrowed return.
                return "str"
            if name not in STD:
                raise Skip
            self.use(STD[name], name)
        return f"{name}[{', '.join(map(self.spell, args))}]" if args else name

    def owned(self, t):
        """What Jac passes for an impl Into<t> or AsRef<t>."""
        if t.get("primitive") == "str":
            return self.use("std.string", "String")
        if "slice" in t:
            return f"{self.use('std.vec', 'Vec')}[{self.spell(t['slice'])}]"
        return self.spell(t)

    def body(self, ty, params):
        """A lambda body that answers with a `ty`."""
        if ty == "None":
            return ""
        for name, other in params:
            if other == ty and not ty.startswith("&"):
                return f"return {name};"
        if ty == "bool":
            return "return True;"
        if ty == "str":
            return 'return "";'
        if ty in rune_types.PRIMITIVES and ty != "char":
            return f"return {ty}({'0.0' if ty[0] == 'f' else '0'});"
        if ty == "El":
            return f"return {self.use('rune_api.native', 'col')}();"
        if ty == "String" or ty.startswith("Vec["):
            return f"return {ty}.new();"
        if ty.startswith("Option["):
            return f"return {ty}.None();"
        # Never count a provider that can only type-check by raising an exception.
        raise Skip

    def callback(self, inputs, output):
        params = [(f"a{i}", self.spell(t)) for i, t in enumerate(inputs)]
        result = "None" if output is None else self.spell(output)
        head = f" ({', '.join(f'{n}: {t}' for n, t in params)})" if params else ""
        arrow = "" if result == "None" else f" -> {result}"
        return f"lambda{head}{arrow} {{ {self.body(result, params)} }}"


def _write(doc, names, fn, impl, generic_choice, turbofish, function=None, method=None):
    """(source of the probe's lambda, its imports) for one way to write the call; Skip if there is none."""
    w = Writer(doc, names)
    generics = fn["generics"]
    inputs, receiver = fn["sig"]["inputs"], None
    if inputs and inputs[0][0] == "self":
        receiver, inputs = inputs[0][1], inputs[1:]
    owner = None
    if impl is not None:
        w.subs = {name: "App" for name in _type_params(impl["generics"])}
        owner = w.spell(impl["for"])
        w.subs["Self"] = owner

    own = _type_params(generics)
    callbacks = [_signature_of(t, generics) for _, t in inputs]
    if not any(callbacks):
        raise Skip
    closure_generics = {t["generic"] for (_, t), c in zip(inputs, callbacks) if c and "generic" in t}
    explicit = [name for name in own if name not in closure_generics]
    for name in explicit:
        target = _converted(rune_types.bounds_of(generics, name))
        if target is None:
            w.subs[name] = ("App", "String", "str")[generic_choice]
        elif generic_choice == 2:
            w.subs[name] = "str"
        else:
            w.subs[name] = w.owned(target)
        if w.subs[name] == "String":
            w.use("std.string", "String")
    # A generic named S is Rune's handler state, whichever way the others are tried.
    if "S" in explicit:
        w.subs["S"] = "App"

    params, arguments = [], []
    if receiver is not None:
        if receiver.get("generic") == "Self":
            params.append(f"r: {owner}")
        else:
            ref = receiver.get("borrowed_ref")
            if not ref or ref["type"].get("generic") != "Self":
                raise Skip
            params.append(f"r: {'&mut ' if ref['is_mutable'] else '&'}{owner}")
    for (_, t), callback in zip(inputs, callbacks):
        if callback:
            arguments.append(w.callback(*callback))
        else:
            params.append(f"v{len(arguments)}: {w.spell(t)}")
            arguments.append(f"v{len(arguments)}")

    if turbofish == "all":
        # neojac also counts an argument's impl Into<X> among the type arguments a call names.
        converted = [_converted(t["impl_trait"]) for (_, t), c in zip(inputs, callbacks) if not c and "impl_trait" in t]
        named = [w.subs[name] for name in explicit] + [w.owned(t) for t in converted]
        if not named or closure_generics & set(own):
            raise Skip
        types = f"[{', '.join(named)}]"
    else:
        types = "[App]" if turbofish == "state" and explicit else ""
    if receiver is not None:
        target = f"r.{method}"
    else:
        target = f"{owner}.{method}" if method else w.use("rune_api.native", function)
    head = f" ({', '.join(params)})" if params else ""
    return f"lambda{head} {{ {target}{types}({', '.join(arguments)}); }}", w.imports


def _variants(doc, names, fn, impl, **kwargs):
    out = {}
    params = _type_params(fn["generics"])
    choices = range(3) if set(params) - {"S"} else (0,)
    forms = ["state"]
    if params:
        forms.append("inferred")
    if any("impl_trait" in t and _converted(t["impl_trait"]) for _, t in fn["sig"]["inputs"]) or set(params) - {"S"}:
        forms.append("all")
    for generic_choice in choices:
        for turbofish in forms:
            try:
                source, imports = _write(doc, names, fn, impl, generic_choice, turbofish, **kwargs)
            except Skip:
                continue
            out.setdefault(source, imports)
    return list(out.items())


def candidates(gen, scans, resolved, report, target, only=None):
    """{canonical key: [(source, imports), ...]} of each callback candidate the generator can write."""
    definitions = gen.Definitions(scans[target][2])
    names = {key: choice for _, _, kind, key, choice in resolved if kind in ("struct", "enum")}
    functions = {key: choice for _, _, kind, key, choice in resolved if kind == "function"}
    out = {}
    for item in report["items"]:
        here = item["platforms"].get(target)
        if not here or not here["exported"]:
            continue
        key, kind = item["key"], item["kind"]
        if kind == "function":
            if not here.get("callback_candidate") or key not in functions or only is not None and key not in only:
                continue
            found = definitions.find(key)
            fn = found and found[0]["index"][found[1]]["inner"].get("function")
            if fn:
                written = _variants(found[0], names, fn, None, function=functions[key])
                if written:
                    out[key] = written
            continue
        if kind not in ("struct", "enum") or key not in names:
            continue
        wanted = {
            member["name"] for member in item["members"]
            if member["category"] in ("method", "constructor") and target in member["callback_platforms"]
            and (only is None or f"{key}::{member['name']}" in only)
        }
        found = wanted and definitions.find(key)
        if not found:
            continue
        doc, ident = found
        for impl_id in doc["index"][ident]["inner"][kind].get("impls", []):
            entry = doc["index"].get(str(impl_id))
            if entry is None or entry["inner"]["impl"].get("trait") or gen.hidden(entry):
                continue
            for member_id in entry["inner"]["impl"]["items"]:
                member = doc["index"].get(str(member_id))
                if not member or member["name"] not in wanted or gen.hidden(member):
                    continue
                fn = member["inner"].get("function")
                if fn and member.get("visibility") == "public":
                    written = _variants(doc, names, fn, entry["inner"]["impl"], method=member["name"])
                    if written:
                        out.setdefault(f"{key}::{member['name']}", written)
    return out


def module(probes):
    """(main.jac, [(first line, last line) of each probe]) for probes of (source, imports)."""
    imports = {}
    for _, needed in probes:
        for name_of_module, name in needed:
            imports.setdefault(name_of_module, set()).add(name)
    lines = ['"""Direct calls of Rune callback APIs."""', ""]
    lines += [f"import from {m} {{ {', '.join(sorted(names))} }}" for m, names in sorted(imports.items())]
    lines += ["", "with entry {"]
    spans = []
    for i, (source, _) in enumerate(probes):
        lines.append(f"    p{i} = {source};")
        spans.append((len(lines), len(lines)))
    lines.append("}")
    return "\n".join(lines) + "\n", spans


def run_check(project):
    """(exit status, error records, all output) of `neojac check` on the project's main.jac."""
    neojac = os.environ.get("NEOJAC_EXE") or shutil.which("neojac")
    if not neojac:
        raise ProbeError("no neojac to check the probes with")
    try:
        done = subprocess.run([neojac, "check", "main.jac", "--diagnostics", "json"], cwd=project,
                              capture_output=True, text=True, timeout=1800)
    except subprocess.TimeoutExpired as late:
        raise ProbeError("neojac check timed out") from late
    errors = []
    for line in done.stderr.splitlines():
        if line.startswith("{"):
            record = json.loads(line)
            if record.get("severity") == "ERROR":
                errors.append(record)
    return done.returncode, errors, done.stdout + done.stderr


def _check(project, probes):
    """The errors in main.jac of a module of `probes`, by probe index, and those on none of them; both
    empty when it checks clean."""
    text, spans = module(probes)
    (project / "main.jac").write_text(text)
    status, errors, output = run_check(project)
    if status == 0:
        return {}, []
    ours = [e for e in errors if Path((e.get("span") or {}).get("file", "")).name == "main.jac"
            and re.fullmatch(r"[EW]\d+", e.get("code", ""))]
    if status != 1 or not ours or len(ours) != len(errors) or any(mark in output for mark in INFRASTRUCTURE):
        raise ProbeError(f"neojac check failed (status {status}), not by the probes alone:\n{output[-4000:]}")
    by_probe, elsewhere = {}, []
    for error in ours:
        line = error["span"]["line"]
        index = line - spans[0][0]
        if not 0 <= index < len(spans):
            index = None
        (elsewhere if index is None else by_probe.setdefault(index, [])).append(error)
    return by_probe, elsewhere


def _failed(source, errors):
    return {"status": "failed", "code": errors[0]["code"],
            "diagnostic": "\n".join(f"{e['code']}: {e['msg']}" for e in errors), "source": source}


def run(project, written):
    """{key: result} for {key: [(source, imports), ...]}: each way to write a call, until one checks.

    A probe with an error on its line fails without a further check; the module is only split in halves
    when no error names a probe."""
    results, tried = {}, dict.fromkeys(written, 0)
    batches = [list(written)] if written else []
    while batches:
        batch = batches.pop()
        print(f"Checking {len(batch)} Rune calls ({len(batches)} queued batches)", flush=True)
        probes = [written[key][tried[key]] for key in batch]
        by_probe, elsewhere = _check(project, probes)
        if not by_probe and not elsewhere:
            results.update({key: {"status": "direct", "source": probe[0]} for key, probe in zip(batch, probes)})
            continue
        if not by_probe:
            if len(batch) > 1:
                batches += [batch[len(batch) // 2:], batch[: len(batch) // 2]]
                continue
            by_probe = {0: elsewhere}
        again = [key for i, key in enumerate(batch) if i not in by_probe]
        for i, errors in by_probe.items():
            key = batch[i]
            results.setdefault(key, _failed(probes[i][0], errors))
            tried[key] += 1
            if tried[key] < len(written[key]):
                again.append(key)
        if again:
            batches.append(again)
    return results


def probe(written):
    """Type-check the generated variants after releasing the rustdoc trees."""
    if not written:
        return {}
    with tempfile.TemporaryDirectory(prefix="rune-probe-", dir=REPO / "examples") as folder:
        project = Path(folder)
        (project / "jac.toml").write_text(TOML)
        (project / "archwire.jac").write_text(ARCHWIRE)
        # The library and the toolchain must check before a probe's failure means anything.
        control = _check(project, [("lambda { col().key(\"probe\"); }", {("rune_api.native", "col")})])
        if any(control):
            raise ProbeError(f"the Rune control call does not check: {control}")
        return run(project, written)
