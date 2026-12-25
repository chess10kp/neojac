"""The check of the gallery's panels page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    def step(mark, key, kind="tap", **event):
        script.add(type=kind, key=key, **event)
        script.mark(mark)

    script.mark("cards")
    script.tap("card-note")
    script.type("hello")
    script.tap("Card action")
    script.mark("acted")
    step("rowed", "list-row")
    step("picked", "item1")
    script.tap("search/input")
    script.type("che")
    script.mark("searched")
    step("installed", "install")
    script.tap("usage")
    step("detailed", "collapsible")

    script.tap("show:charts")
    script.mark("charts")
    step("bar-hover", "bars", "move")
    step("line-hover", "lines", "move")
    step("grown", "Grow box")
    step("zoomed", "Zoom in")

    script.tap("show:shell")
    script.mark("shell")
    step("helped", "Help")
    step("saved", "Save")
    step("shared", "Share")
    step("sent", "folder:sent")
    step("chip", "chip 2")
    step("wheeled-down", "area", "wheel", dy=120)
    step("wheeled-up", "area", "wheel", dy=-120)

    script.tap("show:splits")
    script.mark("splits")
    step("split", "split-handle", "drag", dx=120, dy=0)
    step("folded", "views-toggle")
    step("maximized", "Maximize editor")
    step("restored", "Maximize editor")
    step("docked", "dock-grip-output", "drag", to="dock-pane-files")

    script.tap("show:motion")
    script.mark("motion")
    step("pushed", "Open settings")
    step("popped", "stack-back")
    step("sorted", "sort-item-alpha", "drag", dx=0, dy=120)
    script.add(type="secondary-click", key="swipe")
    script.mark("menu")
    step("deleted", "delete")

    script.tap("show:graph")
    script.mark("graph")
    step("selected", "graph:node:load")
    step("moved", "graph:node:save", "drag", dx=-60, dy=60)
    step("sought", "Seek")
    step("scrubbed", "timeline:ruler")

    script.tap("show:code")
    script.mark("code")
    step("guttered", "gutter")
    script.tap("Append log")
    step("logged", "Append log")

    def check(printed, trees):
        def shows(mark, text, key=None):
            return any(text in shown for shown in trees[mark].texts(key))

        def has(mark, text, key=None):
            expect(shows(mark, text, key), True, f"{text!r} at {mark}")

        def lacks(mark, text, key=None):
            expect(shows(mark, text, key), False, f"no {text!r} at {mark}")

        def rect(mark, key):
            found = trees[mark].find(key)
            expect(found is not None, True, f"{key!r} at {mark}")
            return found["rect"]

        for text in ("Card title", "A card holds any view"):
            has("cards", text, "card")
        for text in ("Row title", "Row description", "apple", "banana", "cherry"):
            has("cards", text)
        for text in ("Name", "neojac", "1428705a", "passing"):
            has("cards", text, "facts")
        has("acted", "hello", "card")
        has("acted", "card action")
        has("rowed", "row pressed")
        expect("picked banana" in printed, True, "a list row chosen")
        has("searched", "cherry", "fruit")
        lacks("searched", "apple", "fruit")
        lacks("cards", "run the installer")
        has("installed", "run the installer", "accordion")
        expect("usage toggled" in printed, True, "the other section's header")
        lacks("cards", "hidden details")
        has("detailed", "hidden details")

        has("charts", "mon", "bars")
        has("charts", "q2", "lines")
        expect(trees["bar-hover"].texts("bars") != trees["charts"].texts("bars"), True, "the bar readout")
        expect(trees["line-hover"].texts("lines") != trees["bar-hover"].texts("lines"), True, "the line readout")
        has("charts", "box 40", "drawing")
        has("grown", "box 60", "drawing")
        has("charts", "zoomable content", "zoom-canvas")
        expect(rect("zoomed", "zoomed") != rect("grown", "zoomed"), True, "the zoomed content's box")

        has("shell", "Window title", "titlebar")
        has("shell", "Toolbar title", "toolbar")
        has("shell", "Page title", "subpage")
        has("shell", "page body", "subpage")
        has("shell", "showing inbox", "master")
        has("shell", "chip 0", "chips")
        has("shell", "line 0", "area")
        has("helped", "help pressed")
        has("saved", "save pressed")
        has("shared", "share pressed")
        has("sent", "showing sent", "master")
        has("chip", "chip 2")
        start = trees["chip"].find("area")
        expect(start is not None, True, "the scroll area")
        tops = [[e["rect"][1] for e in trees[mark].elements if e.get("text") == "line 0"]
                for mark in ("chip", "wheeled-down", "wheeled-up")]
        expect(tops[1] != tops[0] or tops[2] != tops[0], True, "the wheel scrolls the area")

        has("splits", "left half", "split")
        has("splits", "right half", "split")
        for text in ("sidebar pane", "main pane", "inspector pane", "Split view"):
            has("splits", text, "views")
        for name in ("files", "editor", "output"):
            has("splits", f"{name} pane", "dock")
            has("splits", f"{name} body", "dock")
        has("splits", "layout h(files,v(editor,output))")
        has("splits", "drop here")
        expect(rect("split", "split-handle")[0] > rect("splits", "split-handle")[0], True, "the divider moved")
        expect("split moved" in printed, True, "the split's new share")
        expect(rect("folded", "sidebar-pane")[2], 0.0, "the folded sidebar's width")
        lacks("maximized", "files body", "dock")
        has("maximized", "editor body", "dock")
        has("restored", "files body", "dock")
        lacks("docked", "layout h(files,v(editor,output))")
        expect("dock changed" in printed, True, "a pane dropped")

        lacks("motion", "settings page", "stack")
        has("pushed", "settings page", "stack")
        expect("popped settings" in printed, True, "the back button")
        has("popped", "Open settings", "stack")
        has("motion", "order alpha beta gamma")
        has("sorted", "order beta gamma alpha")
        expect("moved alpha 0 2" in printed, True, "the reorder")
        has("motion", "swipe or right-click me", "swipe")
        has("menu", "Pin")
        has("menu", "Delete")
        has("deleted", "deleted")
        expect("deleted" in printed, True, "the row's action")

        has("graph", "Load", "graph")
        has("graph", "Save", "graph")
        has("graph", "edges 1")
        has("selected", "selected load")
        expect("graph select" in printed, True, "selecting a node")
        expect(rect("moved", "graph:node:save") != rect("selected", "graph:node:save"), True, "the node moved")
        expect("graph move" in printed, True, "moving a node")
        has("graph", "playhead 0 intro at 0")
        has("sought", "playhead 48 intro at 0")
        expect("timeline playhead" in printed, True, "scrubbing the ruler")

        has("code", "error", "short-log")
        has("guttered", "active line 2")
        expect("gutter 2" in printed, True, "a gutter press")
        has("logged", "step 2", "log")

    return check
