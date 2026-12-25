"""The check of the gallery's overlays page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    shown = {}

    def look(name, present=(), absent=()):
        script.mark(name)
        shown[name] = (present, absent)

    def escape():
        script.press("Escape")

    script.tap("file-open")
    look("menu", present=["New file", "Export", "View", "Wrap lines", "Locked", "Delete file"])
    script.tap("new")
    look("menu-picked", absent=["New file"])
    script.tap("file-open")
    script.tap("export")
    look("submenu", present=["As PDF"])
    script.tap("pdf")
    look("submenu-picked", absent=["As PDF", "Export"])
    script.tap("file-open")
    look("submenu-reset", present=["Export"], absent=["As PDF"])
    script.tap("wrap")
    look("checked", present=["Wrap lines"])
    escape()
    look("menu-closed", absent=["Wrap lines"])

    script.tap("bar-file-trigger")
    look("bar-file", present=["Save all"])
    script.tap("save")
    look("bar-picked", absent=["Save all"])
    script.tap("bar-edit-trigger")
    look("bar-edit", present=["Undo typing"])
    escape()
    look("bar-closed", absent=["Undo typing"])

    script.add(type="secondary-click", key="context-area")
    look("context", present=["Copy line", "Paste"])
    script.tap("copy")
    look("context-picked", absent=["Copy line"])
    script.add(type="secondary-click", key="context-area")
    escape()
    look("context-closed", absent=["Copy line"])

    script.tap("info-open")
    look("popover", present=["About", "Popover body"])
    escape()
    look("popover-escaped", absent=["Popover body"])
    script.tap("info-open")
    script.tap("info-inside")
    look("popover-used", present=["Popover body"])
    script.tap("overlays-title")
    look("popover-closed", absent=["Popover body"])

    script.add(type="move", key="tip-target")
    look("tooltip", present=["Saves your work"])
    script.add(type="move", key="overlays-title")
    look("tooltip-closed", absent=["Saves your work"])

    script.add(type="move", key="card-target")
    look("card", present=["Ada Lovelace, analyst"])
    script.add(type="move", key="overlays-title")
    look("card-closed", absent=["Ada Lovelace, analyst"])

    script.tap("fruit-trigger")
    look("select", present=["Tree", "Plant", "Banana", "Cherry"])
    script.tap("fruit-option-banana")
    look("chosen", present=["Banana"], absent=["Cherry"])
    script.tap("fruit-trigger")
    escape()
    look("select-closed", absent=["Cherry"])

    script.tap("commands-open")
    look("commands", present=["Build the app", "Run the app", "active command build"])
    script.add(type="move", key="commands-option-run")
    look("command-active", present=["active command run"])
    script.tap("commands-option-run")
    look("command-picked", absent=["Run the app"])
    script.tap("commands-open")
    script.tap("overlays-title")
    look("commands-closed", absent=["Run the app"])

    script.tap("rename-open")
    look("dialog", present=["Rename file", "Give the file a new name."])
    script.tap("name")
    script.type("notes")
    script.tap("rename-save")
    look("renamed", absent=["Rename file"])
    script.tap("rename-open")
    script.tap("rename-dialog/header/close")
    look("dialog-button", absent=["Rename file"])
    script.tap("rename-open")
    escape()
    look("dialog-escaped", absent=["Rename file"])

    script.tap("wipe-open")
    look("alert", present=["Erase everything?", "This cannot be undone."])
    script.tap("wipe-confirm")
    look("confirmed", absent=["Erase everything?"])
    script.tap("wipe-open")
    script.tap("wipe-cancel")
    look("cancelled", absent=["Erase everything?"])
    script.tap("wipe-open")
    escape()
    look("alert-escaped", absent=["Erase everything?"])

    script.tap("notify")
    look("toast", present=["Draft saved", "Undo"])
    script.tap("saved-action")
    look("undone", absent=["Draft saved"])
    script.tap("notify")
    script.tap("saved/top/close")
    look("toast-closed", absent=["Draft saved"])

    script.tap("nav-open")
    look("drawer", present=["Navigation", "Drawer body"])
    script.tap("nav-home")
    script.tap("nav-drawer/header/close")
    look("drawer-button", absent=["Drawer body"])
    script.tap("nav-open")
    escape()
    look("drawer-escaped", absent=["Drawer body"])

    script.tap("share-open")
    look("sheet", present=["Anyone with the link can read."])
    script.tap("share-copy")
    look("copied", absent=["Anyone with the link can read."])
    script.tap("share-open")
    escape()
    look("sheet-escaped", absent=["Anyone with the link can read."])

    script.tap("tray-open")
    look("tray", present=["Tray body"])
    script.tap("tray-sheet/header/close")
    look("tray-closed", absent=["Tray body"])

    def check(printed, trees):
        for name, (present, absent) in shown.items():
            texts = trees[name].texts()
            for text in present:
                expect(text in texts, True, f"{text!r} at {name}")
            for text in absent:
                expect(text in texts, False, f"{text!r} still shown at {name}")
        expect(printed, [
            "picked new", "closed file", "picked pdf", "closed file", "picked wrap", "closed file",
            "bar bar-file", "picked save", "bar closed", "bar bar-edit", "bar closed",
            "opened context", "picked copy", "closed context", "opened context", "closed context",
            "closed info", "inside", "closed info",
            "fruit banana", "closed fruit", "closed fruit",
            "command run", "closed commands", "closed commands",
            "renamed notes", "closed rename", "closed rename",
            "confirmed", "cancelled", "cancelled",
            "undo saved", "closed saved",
            "home", "closed nav", "closed nav",
            "link copied", "closed share",
            "closed tray",
        ], "output")

    return check
