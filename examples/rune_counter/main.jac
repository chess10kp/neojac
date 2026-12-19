"""Exercise the Rune API and native callback through the standalone consumer."""

import from rune_api { Col, Element, Text, Pressable }
import from rune_api.native { Kit, Switch, press }

with entry {
    clicks: list[int] = [];
    count = lambda -> int {
        clicks.append(1);
        return len(clicks);
    };
    button = Element().size(120.0, 40.0).center().key("increment").child(Text("Increment"));
    toggle = Switch.new(True).label("Enabled").build(Kit.neutral(True));
    tree = Col().gap(8.0).child(Pressable(button, count)).child(toggle);
    print(press(tree, "increment"));
    if len(clicks) != 2 {
        raise RuntimeError("counter input failed");
    }
}
