impl ActionMap.key(e: any) -> str {
    code: str = e.code;
    if e.type == "keyup" {
        if code in self.active {
            del self.active[code];
        }
        return "";
    }
    if e.type != "keydown"
        or e.altKey
        or e.ctrlKey
        or e.metaKey
        or e.isComposing
        or code not in self.bindings
    {
        return "";
    }
    target: any = e.target;
    if target
        and hasattr(target, "tagName")
        and (
            target.isContentEditable
            or target.tagName in ["TEXTAREA", "SELECT", "INPUT"]
            or (target.tagName == "BUTTON" and code in ["Enter", "Space"])
        )
    {
        return "";
    }
    e.preventDefault();
    if e.repeat or code in self.active {
        return "";
    }
    self.active[code] = self.bindings[code];
    return self.bindings[code];
}

impl ActionMap.axis(negative: str, positive: str) -> int {
    return int(positive in self.active.values())
        - int(negative in self.active.values());
}

impl ActionMap.clear {
    self.active.clear();
}

impl ActionMap.poll(pads: any) -> list[str] {
    current: dict[str, str] = {};
    for pad in pads {
        if not pad or not pad.connected or pad.mapping != "standard" {
            continue;
        }
        for (index, name) in self.buttons {
            if 0 <= index < pad.buttons.length and pad.buttons[index].pressed {
                current[f"pad{pad.index}/button{index}"] = name;
            }
        }
        for (index, negative, positive) in self.sticks {
            if 0 <= index < pad.axes.length {
                value: float = pad.axes[index];
                source = f"pad{pad.index}/axis{index}";
                old = self.sampled.get(source, "");
                if value >= 0.5 or (old == positive and value > 0.35) {
                    current[source] = positive;
                } elif value <= -0.5 or (old == negative and value < -0.35) {
                    current[source] = negative;
                }
            }
        }
    }
    for source in self.sampled {
        if source not in current and source in self.active {
            del self.active[source];
        }
    }
    actions: list[str] = [];
    for (source, name) in current.items() {
        if self.sampled.get(source, "") != name {
            self.active[source] = name;
            if name not in actions {
                actions.append(name);
            }
        }
    }
    self.sampled = current;
    return actions;
}

impl ActionMap.pointer(e: any, action: str) -> str {
    source = f"pointer{e.pointerId}";
    if e.type == "pointerdown" and e.button == 0 {
        self.active[source] = action;
        return action;
    }
    if e.type in ["pointerup", "pointercancel", "lostpointercapture"]
        and source in self.active
    {
        del self.active[source];
    }
    return "";
}
