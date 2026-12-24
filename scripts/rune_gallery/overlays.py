"""The check of the gallery's overlays page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")

    def check(printed, trees):
        expect("overlays" in trees["start"].texts("page"), True, "the overlays page")

    return check
