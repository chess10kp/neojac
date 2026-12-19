"""Build a Rune Kit gallery of an accordion, a divider and a list in the headless runtime."""

import from rune_api { Col, Text }
import from rune_api.native {
    El,
    Kit,
    Accordion,
    AccordionItem,
    Divider,
    List,
    ListItem,
    layout_finite,
}

def check_layout(name: str, view: El);

with entry {
    section = AccordionItem.new("Shortcuts").expanded(True).child(Text("Open command menu"));
    check_layout("AccordionItem", Accordion.new().item(section).build(Kit.neutral(True)));
    check_layout("Divider", Divider.horizontal().build(Kit.neutral(False)));
    first = ListItem.new("Inbox").group("Messages").selected(True);
    second = ListItem.new("Archive").group("Messages");
    rows = List.new().item(first).item(second).divider();
    check_layout("ListItem", rows.build(Kit.neutral(True)));
}
