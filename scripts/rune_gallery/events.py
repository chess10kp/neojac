"""The check of the gallery's events page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")

    def check(printed, trees):
        expect("events" in trees["start"].texts("page"), True, "the events page")

    return check
