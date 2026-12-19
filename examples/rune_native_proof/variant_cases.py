"""Generate typed enum and value calls from the pinned Rune and Rune Kit metadata."""
import argparse
from builder_cases import format_matrix
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

from kit_cases import API, INVENTORY, PROFILE, REV, ROOT, Calls, digest

MATRIX = ROOT / "variant_matrix.jac"
# Native enum values are passed as values. Rustdoc chooses their concrete spellings.
BUILDERS = {
    "HasPopup": "line_item.has_popup({})",
    "Orientation": "line_item.orientation({})",
    "AutoComplete": "line_item.auto_complete({})",
    "LiveRegion": "line_item.live_region({})",
    "SystemMaterial": "line_item.system_material({})",
    "Side": "line_item.help_side({})",
    "ResizeEdge": "line_item.window_resize({})",
    "OptionAsAlt": "line_item.ime_option_as_alt_mode({})",
    "ControlSize": 'Button.new("Save").control_size({}).build(Kit.neutral(True))',
    "ButtonVariant": 'Button.new("Save").variant({}).build(Kit.neutral(True))',
    "BadgeVariant": 'Badge.new("New").variant({}).build(Kit.neutral(False))',
    "RuneKitState": 'Switch.new(True).state({}).build(Kit.neutral(True))',
    "RadioSurface": 'RadioGroup.new().surface({}).item(RadioItem.new("One", True).surface({})).build(Kit.neutral(True))',
    "TooltipAppearance": 'Loader.new().color(TooltipStyle.from_kit(Kit.neutral(True), {}).text_color()).build(Kit.neutral(True))',
    "Syntax": 'Loader.new().color(SyntaxTheme.neutral(True).color({})).build(Kit.neutral(True))',
}
EXTRA = [
    "line_item.wrap().by_line()",
    "line_item.dir_by_paragraph()",
    "line_item.span_ring(0, 3, tok_accent(1, True), 1.0)",
    "line_item.box_shadow(Shadow.core_animation(1.0, 2.0, 4.0, tok_accent(1, True)))",
    "line_item.stuck_shadow(Shadow.core_animation(0.0, 1.0, 1.0, tok_accent(0, True)))",
    "line_item.motion_intent(MotionIntent.from_bits(1).union(MotionIntent.from_bits(2)))",
    "line_item.scroll(ScrollSpec.stick_bottom()).scroll_fade(ScrollFade.strength(10.0).full_at(20.0).linear().below_sticky().with_end(ScrollFade.feather(8.0).end_only()))",
    'Accordion.new().item(AccordionItem.new("Open").state(RuneKitState.Hover)).build(Kit.neutral(True))',
    'Button.new("Save").state(RuneKitState.Pressed).build(Kit.neutral(True))',
    'Checkbox.new(True).state(RuneKitState.Focus).build(Kit.neutral(False))',
    'Collapsible.new("Files", True).state(RuneKitState.Rest).build(Kit.neutral(True))',
    'RadioItem.new("Two", False).state(RuneKitState.Disabled).build(Kit.neutral(True))',
    'Slider.new("level", 0.5).control_size(ControlSize.Small).state(RuneKitState.Hover).build(Kit.neutral(True))',
    'Switch.new(True).control_size(ControlSize.Regular).build(Kit.neutral(True))',
    'Toolbar.new().material(SystemMaterial.Sidebar).build(Kit.neutral(False))',
    'SplitView.new(text("Body")).sidebar_toggle(SidebarToggle.new().size(ControlSize.Small)).build(Kit.neutral(True))',
    'Loader.new().color(TooltipStyle.neutral(False).fill(tok_accent(2, False)).border(1.0, tok_accent(1, False)).radius(4.0).padding(2.0, 4.0).max_width(180.0).ink(tok_accent(0, False)).text_color()).build(Kit.neutral(False))',
    'Loader.new().color(SyntaxTheme.from_kit(Kit.neutral(True)).with_weight(Syntax.Keyword, 600.0).color(Syntax.Keyword)).build(Kit.neutral(True))',
]
ASSERTIONS = [
    "line_item.wrap().wraps()",
    "not line_item.nowrap().wraps()",
    "MotionIntent.from_bits(1).union(MotionIntent.from_bits(2)).bits() == 3",
    "MotionIntent.from_bits(3).contains(MotionIntent.from_bits(2))",
    "Reorder.new().landing(ReorderLanding.HalfRow).shift(2) == 0.0",
    'TableState.new().next_sort("name") == SortDir.Ascending',
]


def variants(doc, path):
    """Follow explicit public reexports, including modules with duplicate type names."""
    index = doc["index"]
    item = index[str(doc["root"])]
    crate, *parts = path.split("::")
    if item["name"] != crate:
        raise ValueError(f"wrong crate for {path}")
    for part in parts:
        matches = []
        for number in item["inner"]["module"]["items"]:
            child = index[str(number)]
            if child["visibility"] != "public":
                continue
            alias = child["inner"].get("use")
            if (alias["name"] if alias else child["name"]) == part:
                matches.append(index[str(alias["id"])] if alias else child)
        if len(matches) != 1:
            raise ValueError(f"ambiguous or missing enum {path}")
        item = matches[0]
    values = []
    for number in item["inner"]["enum"]["variants"]:
        variant = index[str(number)]
        if variant["inner"]["variant"]["kind"] != "plain":
            raise ValueError(f"non-unit variant {path}::{variant['name']}")
        values.append(variant["name"])
    if not values or len(set(values)) != len(values):
        raise ValueError(f"invalid variants for {path}")
    return values


def generate(inventory, docs):
    names = {r["name"]: r["path"] for r in inventory["types"] if r["status"] in {"existing", "probe"}}
    calls = Calls(names)
    calls.locals["line_item"] = "El"
    body, values = [], {}
    layouts = []
    for name, template in BUILDERS.items():
        path = names[name]
        values[path] = []
        for variant in variants(docs[path.split("::")[0]], path):
            values[path].append(variant)
            expr = f"{name}.{variant}"
            layouts.append((expr, template.replace("{}", expr)))
    layouts.extend((f"builder {i}", tree) for i, tree in enumerate(EXTRA, 1))
    for label, expr in layouts:
        # Jac permits OptionAsAlt.None, whereas Python reserves None after
        # a dot. Mask the enum constant only for the method ownership walk.
        calls.record(expr.replace("OptionAsAlt.None", "OptionAsAlt.none"))
        if "line_item." in expr:
            body.append('    line_item = text("ABC\\nمرحبا");')
        body.append(f'    check_layout("{label}", {expr});')
    body.append('    print("Rune variant layouts passed");')
    for i, expr in enumerate(ASSERTIONS, 1):
        calls.record(expr)
        if "line_item." in expr:
            body.append('    line_item = text("one two");')
        body.extend([f'    if not ({expr}) {{', f'        raise RuntimeError("value {i}");', '    }'])
    body.append('    print("Rune value checks passed");')
    imports = sorted(calls.imports | set(BUILDERS) | {"ReorderLanding", "SortDir"})
    lines = ['"""Generated by variant_cases.py from public unit enum variants."""', '',
             'import from desktop {', *[f"    {t}," for t in ["text", "tok_accent", "layout_finite", *imports]],
             '}', '', 'def check_layout(name: str, tree: El) -> None {',
             '    if not layout_finite(tree.key("switch")) {',
             '        raise RuntimeError(name);', '    }', '}', '', 'with entry {', *body, '}', '']
    return format_matrix("\n".join(lines)), {k: sorted(v) for k, v in sorted(calls.methods.items())}, values, len(layouts)


def read(directory):
    inv = json.loads(INVENTORY.read_text())
    paths = [directory / f"{name}.json" for name in ("rune", "rune_kit")]
    if {p.stem: digest(p) for p in paths} != inv["rustdoc_sha256"]:
        raise ValueError("metadata differs from generated exports")
    return inv, paths


def coverage(directory):
    inv, paths = read(directory)
    code, methods, variants, layouts = generate(inv, {p.stem: json.loads(p.read_bytes()) for p in paths})
    if MATRIX.read_bytes() != code.encode():
        raise ValueError("regenerate variant_matrix.jac")
    report = json.loads(subprocess.check_output([
        sys.executable, API, "--revision", REV, "--target", inv["target"],
        "--profile", PROFILE, *paths]))
    counts = Counter(call["path"] for call in report["callables"])
    for family, members in methods.items():
        for name in members:
            if counts[f"{family}::{name}"] != 1:
                raise ValueError(f"unknown or ambiguous {family}::{name}")
    return {
        "profile": PROFILE, "target": inv["target"],
        "metadata": {p.name: digest(p) for p in paths},
        "local_callables": len(report["callables"]), "public_uses": len(report["public_uses"]),
        "layouts": layouts, "state_assertions": len(ASSERTIONS), "enum_layouts": variants,
        "families": {k: {"total": report["callable_counts"][k], "direct": v}
                     for k, v in methods.items()},
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rustdoc", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if args.check:
        result = coverage(args.rustdoc)
        print(result["layouts"], "layouts,", result["state_assertions"], "assertions,",
              sum(len(f["direct"]) for f in result["families"].values()), "candidate calls")
    else:
        inv, paths = read(args.rustdoc)
        print(generate(inv, {p.stem: json.loads(p.read_bytes()) for p in paths})[0], end="")
