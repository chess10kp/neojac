"""The check of the gallery's shell page, run by scripts/verify_rune_windows.py."""


import sys


def page(script, expect):
    def step(mark, key, **event):
        script.tap(key)
        if event:
            script.add(**event)
        script.mark(mark)

    script.mark("start")

    script.tap("focus")
    script.type("abc")
    script.tap("field")
    script.tap("blur")
    script.type("zz")
    script.tap("field")

    step("revealed", "into-view")
    step("bottom", "bottom")
    step("top", "top")

    step("titled", "title")
    step("narrow", "resize")
    step("wide", "restore")
    for key in ("limits", "maximize", "full", "leave-full", "announce", "link", "bad-link"):
        script.tap(key)

    script.tap("copy")
    script.tap("paste")
    script.add(clipboard="seeded")
    script.tap("paste")

    step("menu", "popup")
    script.add(type="menu-pick", id="beta")
    script.mark("picked")
    script.tap("popup")
    script.add(type="menu-cancel")

    script.add(menu="gallery.hello")
    script.add(shortcut="ctrl+shift+k")
    script.add(open_url="jac://page")
    script.add(open_files=["/tmp/a.txt", "/tmp/b.txt"])
    script.press("Insert")

    script.tap("open")
    script.add(type="file-dialog", paths=["/tmp/a.txt", "/tmp/b.md"])
    script.tap("save")
    script.add(type="file-dialog", path="/tmp/notes.txt")
    script.tap("folder")
    script.add(type="file-dialog-cancel")

    step("ticking", "ticker")
    step("stopped", "ticker")

    script.tap("hooked")
    script.add(type="tap", key="hooked-done", wait_s=20)
    script.tap("fail")
    script.add(type="tap", key="fail-done", wait_s=20)
    script.tap("crunch")
    script.add(type="tap", key="work-done", wait_s=20)

    script.tap("window")
    script.add(window="tools")
    script.tap("tool-ping")
    script.add(window="main")
    script.tap("front")
    script.mark("pinged")
    script.add(window="tools")
    script.add(close_request=True)
    script.add(window="main")
    script.tap("window")
    script.add(window="tools")
    script.tap("tool-ping")
    script.add(window="main")
    script.tap("window")
    script.mark("closed")

    script.tap("minimize")
    script.tap("quit")
    script.tap("paste")

    def check(printed, trees):
        def box(mark, key):
            return trees[mark].find(key)["rect"]

        def shown(mark, row):
            _, top, _, height = box(mark, "shell-list")
            _, y, _, _ = box(mark, row)
            return top <= y < top + height

        expect(shown("start", "row-0"), True, "the list starts at its top")
        expect(shown("start", "row-20"), False, "a row below the list")
        expect(shown("revealed", "row-20"), True, "the row scrolled into view")
        expect(shown("bottom", "row-29"), True, "scrolling to the bottom")
        expect(shown("top", "row-0"), True, "scrolling to the top")
        expect(trees["titled"].title, "Shell page", "the window's title")
        width = box("start", "shell-page")[2]
        expect(width - box("narrow", "shell-page")[2], 100.0, "the resized window")
        expect(box("wide", "shell-page")[2], width, "the restored window")
        # macOS and Windows show a native menu, which is no part of the window's tree.
        if sys.platform.startswith("linux"):
            expect({"Alpha", "Beta"} <= set(trees["menu"].texts()), True, "the pop-up menu's items")
        expect("Beta" in trees["picked"].texts(), False, "the menu closed by its pick")
        expect("ticking" in trees["ticking"].texts(), True, "a repeating timer")
        expect("pings 101" in trees["pinged"].texts(), True, "a press in the second window")

        errors = [line for line in printed if line.startswith("error ")]
        expect(len(errors), 1, "the refused link")
        expect([line for line in printed if not line.startswith("error ")], [
            "after",
            "field abc",
            "field abc",
            "clipboard copied by jac",
            "clipboard seeded",
            "picked beta",
            "picked ",
            "menu gallery.hello",
            "shortcut ping",
            "url jac://page",
            "files /tmp/a.txt /tmp/b.txt",
            "key Insert",
            "open [/tmp/a.txt /tmp/b.md]",
            "save [/tmp/notes.txt]",
            "folder []",
            "ticker stopped",
            "hooked 499500",
            "work failed",
            "crunched 1999999000000",
            "ping 101",
            "tools closed",
            "ping 102",
        ], "what the handlers heard")

    return check
