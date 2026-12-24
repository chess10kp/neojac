"""The check of the gallery's widgets page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")

    def check(printed, trees):
        expect("widgets" in trees["start"].texts("page"), True, "the widgets page")

    return check
