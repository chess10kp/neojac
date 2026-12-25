"""The check of the gallery's events page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")
    script.add(type="move", key="events:hover")
    script.mark("hovered")
    script.add(type="move", key="events:wheel")
    script.mark("left")
    script.tap("events:keys")
    script.mark("focused")
    script.press("Enter")
    script.mark("consumed")
    script.type("a")
    script.mark("passed")
    script.tap("events:drop")
    script.mark("blurred")
    script.add(type="wheel", key="events:wheel", dx=0, dy=-30)
    script.add(type="drag", key="events:drag", dx=40, dy=10)
    script.add(drop_files={"paths": ["/tmp/a.txt", "/tmp/b c.txt"], "key": "events:drop"})
    script.add(type="secondary-click", key="events:press")
    script.add(type="double-click", key="events:press")
    script.add(type="down", key="events:press")
    script.add(type="up", key="events:press")
    script.add(type="wheel", key="events:scroll", dx=0, dy=-40)
    script.tap("events:toggle")
    script.mark("done")

    def check(printed, trees):
        def said(mark, key):
            return trees[mark].texts(f"events:{key}")

        expect(said("start", "layout"), ["mounts: 1", "size: 300x96"], "mount and rect on the first frame")
        expect(said("hovered", "hover"), ["hovered: yes"], "the pointer over a region")
        expect(said("left", "hover"), ["hovered: no"], "the pointer gone")
        expect("focused: yes" in said("focused", "keys"), True, "focus on press")
        expect("key: Enter" in said("consumed", "keys"), True, "a key")
        expect("passed on: none" in said("consumed", "outer"), True, "a handled key stops there")
        expect("key: a" in said("passed", "keys"), True, "a typed character")
        expect("passed on: a" in said("passed", "outer"), True, "an unhandled key reaches the region around")
        expect("focused: no" in said("blurred", "keys"), True, "focus moved away")
        expect(said("done", "wheel"), ["wheel: 0 -30"], "a wheel step")
        expect(said("done", "drag"), ["drag: end 40 10", "moved: True"], "a pointer drag")
        expect(said("done", "drop"), ["dropped: /tmp/a.txt + /tmp/b c.txt"], "dropped files")
        expect(said("done", "press"), ["menu: inside", "double presses: 1", "held: inside"],
               "secondary, double and long presses")
        expect("scrolled: 40 of more" in trees["done"].texts(), True, "a scroll")
        expect(trees["done"].find("events:late") is not None, True, "the box shown later")
        expect(printed, ["events: mounted", "events: late mounted"], "mounts")

    return check
