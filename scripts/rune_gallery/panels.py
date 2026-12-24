"""The check of the gallery's panels page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")

    def check(printed, trees):
        expect("panels" in trees["start"].texts("page"), True, "the panels page")

    return check
