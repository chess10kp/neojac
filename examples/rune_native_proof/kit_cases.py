"""Generate checked Jac Rune Kit layouts and state transitions for the export host."""
import argparse
from builder_cases import format_matrix
import ast
from collections import Counter, defaultdict
import json
from pathlib import Path
import subprocess
import sys

from prepare_view_engine import ROOT, REV
from verify_components import PROFILE, digest

MATRIX = ROOT / "kit_matrix.jac"
INVENTORY = ROOT / "generated_exports/inventory.json"
API = ROOT.parents[1] / "plans/rune-ui-inventory.py"

# Each expression creates its own tree, including nested controls. Pass a fresh
# theme and fresh foreign values everywhere ownership transfers to the builder.
CONTROLS = [
    'Accordion.new().width(210.0).item(AccordionItem.new("FAQ").expanded(True).disabled(False).child(text("Answer")))',
    'Button.new("12").rolling("count").shortcut("Ctrl+S").show_shortcut()',
    'Card.new().accent(tok_accent(1, True)).action(text("Open")).child(text("Body"))',
    'Checkbox.new(True).label("Enabled").hide_label()',
    'Collapsible.new("Files", True).arrow_size(12.0).trailing(text("2")).child(text("File"))',
    'ColorPicker.new(Hsv.new(120.0, 0.5, 0.8)).label("Green").size(128.0, 120.0).disabled(False)',
    'Divider.horizontal()',
    'Divider.vertical()',
    'Field.new().prefix("$").suffix("USD").control(text("20"))',
    'List.new().item(ListItem.new("One").group("A").selected(True)).divider().add_row(text("Other")).empty_message("None")',
    'Loader.new().size(16.0).color(tok_accent(2, True))',
    'Page.new(text("Body")).title("Title").leading(text("Left")).trailing(text("Right")).center(text("Middle")).toolbar(Toolbar.new().title("Tools")).titlebar_inset(2.0).past_lights(4.0, 1.0).frame_inset(1.0).flat_main(True).toolbar_in_panel()',
    'ProgressCircle.new(0.75).size(28.0).label("Upload")',
    'RadioGroup.new().label("Theme").description("Choose").item(RadioItem.new("Night", True)).disabled(False).invalid(False)',
    'RollingText.new("meter", "10").value(10.0).color(tok_accent(0, True)).trailing()',
    'Sidebar.new().inset(2.0).header_gap(2.0).header_padding(2.0, 3.0).row_gap(1.0).row_height(28.0).label("Folders").header(text("Start")).footer(text("End")).section(SidebarSection.new("Group").key("group").collapsed(False).count(1).action(text("Add")).row(text("One"))).child(text("Two"))',
    'SidebarHeader.new("Folders").collapsed(False).count(2).action(text("Add"))',
    'SidebarRow.new("First").avatar(text("F")).subtitle("Details").subtitle_color(tok_accent(0, True)).select_only().detail("A").badge("2").trailing(text("End")).depth(1)',
    'Slider.new("level", 0.25).label("Level").hide_label().value_text("25 percent")',
    'Spinner.new().size(16.0).color(tok_accent(0, True))',
    'SplitView.new(text("Main")).toolbar(Toolbar.new()).titlebar_inset(2.0).hide_sidebar_toggle().frame_inset(2.0).flat_main(True).toolbar_in_panel().sidebar_padding(2.0, 4.0).reduced_motion(True)',
    'SplitView.new(text("Main")).sidebar_toggle(SidebarToggle.new().past_lights(4.0).edge(2.0).gap(2.0).in_header().unread(True)).pane_motion(PaneMotion.new().scale_with_width(200.0, 0.5, 1.5).fade_tail(0.2).reduced_motion_fade(0.1)).sidebar_peek(SidebarPeek.new().below(6.0).reduced_motion_fade(0.1))',
    'Switch.new(True).label("Dark mode").hide_label().description("Night").standard()',
    'Switch.new(False).web()',
    'Switch.new(True).flat()',
    'ToastRegion.new().toast(Toast.new("alert", "Saved").lead(text("OK")).build(Kit.neutral(True)))',
    'Toolbar.new().leading(text("Prev")).trailing(text("Next")).center(text("Page"))',
]
TREES = [
    'Kit.neutral(True).interactive(text("Click"))',
    'Kit.neutral(False).interactive_with(text("Click"), tok_accent(1, False), tok_accent(2, False))',
    'Kit.neutral(True).scroll_bar(text("Scroll"))',
    'Loader.new().color(Kit.neutral(True).selection()).build(Kit.neutral(True))',
    'Loader.new().color(Kit.neutral(False).alpha(tok_accent(0, False), 0.5)).build(Kit.neutral(False))',
    'Loader.new().color(Kit.neutral(True).on(tok_accent(0, True), tok_accent(1, True))).build(Kit.neutral(True))',
    'Loader.new().color(Kit.neutral(True).light_on(0.5, tok_accent(1, True))).build(Kit.neutral(True))',
    'Loader.new().color(Kit.neutral(True).light(0.5)).build(Kit.neutral(True))',
    'Loader.new().color(Kit.neutral(True).dark_a(0.5)).build(Kit.neutral(True))',
]

# A tuple is a condition that must hold. Statements alone mutate opaque state.
# Conditions have no short-circuit branches, so each recorded method is called.
STATE = [
    'pane = PaneState.new(200.0).range(120.0, 360.0).with_width(500.0).collapsed()',
    ('pane.width() == 360.0', 'pane clamp'),
    ('pane.min_width() == 120.0', 'pane minimum'),
    ('pane.max_width() == 360.0', 'pane maximum'),
    ('pane.default_width() == 200.0', 'pane default'),
    ('pane.shown_width() == 0.0', 'pane collapsed'),
    ('not pane.is_resizing()', 'pane idle'),
    'pane.peek()',
    ('pane.is_peeking()', 'peek'),
    'pane.end_peek()',
    ('not pane.is_peeking()', 'end peek'),
    'pane.toggle()',
    ('pane.is_open()', 'toggle'),
    'pane.set_width(121.7)',
    ('pane.shown_width() == 122.0', 'width rounding'),
    'pane.drag_to(10.0)',
    ('not pane.is_open()', 'drag collapse'),
    'pane.set_open(True)',
    'pane.reset_width()',
    ('pane.shown_width() == 200.0', 'reset width'),
    'field = TableColumn.new("age", "Age").width(64.0).min(48.0).max(96.0).sortable().resizable(False)',
    ('field.min_width() == 48.0', 'column minimum'),
    ('field.max_width() == 96.0', 'column maximum'),
    ('field.is_sortable()', 'sortable'),
    ('not field.is_resizable()', 'fixed'),
    ('field.clamp(120.0) == 96.0', 'column upper limit'),
    ('TableColumn.new("qty", "Qty").flex(2.0).clamp(2.0) == 48.0', 'column lower limit'),
    'table = TableState.new().key("orders").multi_select(True)',
    'table.select("a")',
    ('table.is_selected("a")', 'select'),
    'table.select("b")',
    ('not table.is_selected("a")', 'replace'),
    ('table.selected_len() == 1', 'one selected'),
    'table.clear_selection()',
    ('table.selected_len() == 0', 'clear selection'),
    'table.set_column_width("age", 80.0)',
    'table.hide_column("age")',
    ('table.is_column_hidden("age")', 'hidden'),
    'table.show_column("age")',
    ('not table.is_column_hidden("age")', 'shown'),
    'table.set_column_hidden("age", True)',
    ('table.is_column_hidden("age")', 'hidden again'),
    'table.reset_column_width("age")',
    'table.reset_column_order()',
    'table.clear_sort()',
    'image_view = ImageZoom.new()',
    'image_view.reset()',
    ('not image_view.zoomed()', 'initial zoom'),
    ('not image_view.owns_escape()', 'escape'),
    ('not image_view.dragging()', 'image drag'),
    ('not image_view.gliding()', 'image glide'),
    ('image_view.level() == 0', 'unmeasured level'),
    'viewport = ZoomPan.new()',
    ('viewport.fitted()', 'fit'),
    ('not viewport.panning()', 'pan'),
    'drag = TabDragState.new()',
    'drag.hand_off()',
    ('not drag.handed_off()', 'idle handoff'),
    'drag.cancel()',
    ('not drag.torn_out()', 'idle cancel'),
    ('Reorder.new().gap(4.0).cancel_outside_x(8.0).shift(2) == 0.0', 'idle reorder'),
    ('str(Hsv.new(480.0, 1.0, 1.0).hex()) == "#00ff00"', 'hue wrap'),
    ('str(Hsv.from_color(Hsv.new(240.0, 1.0, 1.0).to_color()).hex()) == "#0000ff"', 'linear round trip'),
    ('str(Hsv.new(60.0, 0.0, 1.0).keep_hue(Hsv.new(20.0, 1.0, 1.0)).hex()) == "#ffffff"', 'gray'),
    ('ScrollBarStyle.from_kit(Kit.neutral(True)).inside().horizontal().hover_target().track_offset(1.0, 2.0).strip() > 0.0', 'kit strip'),
    ('ScrollBarStyle.scroll_view(Kit.neutral(False)).always_visible().track_inset(2.0).width(6.0).hover_width(9.0).strip() >= 9.0', 'hover width'),
    ('ScrollBarStyle.native(tok_accent(1, True), tok_accent(2, True)).strip() == 8.0', 'native strip'),
    ('ScrollBarStyle.menu_scroll(tok_accent(1, True), tok_accent(2, True)).strip() == 8.0', 'menu strip'),
    ('ScrollBarStyle.neutral(True).thumb(tok_accent(1, True)).thumb_hover(tok_accent(2, True)).track(tok_accent(0, True)).track_hover(tok_accent(1, True)).webkit_parts(8.0, 4.0, 2.0).min_thumb(24.0).device_pixels(1.0).strip() > 0.0', 'styled strip'),
]


class Calls:
    """Track only straight-line calls on Kit types and their fluent builders."""
    def __init__(self, names):
        self.names = names
        self.locals = {}
        self.methods = defaultdict(set)
        self.imports = set()

    def record(self, code):
        stmt, = ast.parse(code).body
        for node in ast.walk(stmt):
            if isinstance(node, (ast.BoolOp, ast.IfExp, ast.Lambda, ast.comprehension)):
                raise ValueError(f"conditional execution in {code}")
            if not isinstance(node, ast.Call) or not isinstance(node.func, ast.Attribute):
                continue
            root = node.func.value
            while isinstance(root, ast.Call) and isinstance(root.func, ast.Attribute):
                root = root.func.value
            if not isinstance(root, ast.Name):
                raise ValueError(code)
            name = self.locals.get(root.id, root.id)
            if name not in self.names:
                raise ValueError(f"unbound owner {name}")
            self.imports.add(name)
            self.methods[self.names[name]].add(node.func.attr)
        if isinstance(stmt, ast.Assign):
            value = stmt.value
            while isinstance(value, ast.Call) and isinstance(value.func, ast.Attribute):
                value = value.func.value
            if not isinstance(value, ast.Name) or value.id not in self.names:
                raise ValueError(code)
            self.locals[stmt.targets[0].id] = value.id


def generate(inventory):
    names = {r["name"]: r["path"] for r in inventory["types"]
             if r["status"] in {"existing", "probe"} and r["path"].startswith("rune_kit::")}
    calls = Calls(names)
    body = []
    layouts = [c + ".build(Kit.neutral(True))" for c in CONTROLS] + TREES
    for i, tree in enumerate(layouts):
        calls.record(tree)
        body.append(f'    check_layout("layout {i + 1} {tree.split(".")[0]}", {tree});')
    body.append('    print("Kit layouts passed");')
    checks = 0
    for item in STATE:
        if isinstance(item, tuple):
            condition, label = item
            calls.record(condition)
            body.extend([f'    if not ({condition}) {{',
                         f'        raise RuntimeError("{label}");', '    }'])
            checks += 1
        else:
            calls.record(item)
            body.append(f'    {item};')
    body.append('    print("Kit state passed");')
    lines = ['"""Generated by kit_cases.py. Requires the staged Rune export host."""', '',
             'import from desktop {',
             *[f"    {t}," for t in ["El", "text", "layout_finite", "tok_accent", *sorted(calls.imports)]],
             '}', '', 'def check_layout(name: str, tree: El) -> None {',
             '    if not layout_finite(tree.key("switch")) {',
             '        raise RuntimeError(name);', '    }', '}', '', 'with entry {', *body, '}', '']
    return format_matrix("\n".join(lines)), {k: sorted(v) for k, v in sorted(calls.methods.items())}, len(layouts), checks


def coverage(directory):
    inv = json.loads(INVENTORY.read_text())
    paths = [directory / f"{name}.json" for name in ("rune", "rune_kit")]
    if {p.stem: digest(p) for p in paths} != inv["rustdoc_sha256"]:
        raise ValueError("metadata differs from generated exports")
    report = json.loads(subprocess.check_output([
        sys.executable, API, "--revision", REV, "--target", inv["target"],
        "--profile", PROFILE, *paths]))
    code, methods, layouts, checks = generate(inv)
    if MATRIX.read_bytes() != code.encode():
        raise ValueError("regenerate kit_matrix.jac")
    counts = Counter(call["path"] for call in report["callables"])
    for family, members in methods.items():
        for name in members:
            if counts[f"{family}::{name}"] != 1:
                raise ValueError(f"unknown or ambiguous {family}::{name}")
    return {
        "profile": PROFILE, "target": inv["target"],
        "metadata": {p.name: digest(p) for p in paths},
        "local_callables": len(report["callables"]), "public_uses": len(report["public_uses"]),
        "layouts": layouts, "state_assertions": checks,
        "families": {k: {"total": report["callable_counts"][k], "direct": v}
                     for k, v in methods.items()},
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", type=Path, help="directory with the pinned rustdoc JSON")
    args = parser.parse_args()
    if args.check:
        result = coverage(args.check)
        print(result["layouts"], "layouts,", result["state_assertions"], "assertions,",
              sum(len(f["direct"]) for f in result["families"].values()), "candidate calls")
    else:
        print(generate(json.loads(INVENTORY.read_text()))[0], end="")
