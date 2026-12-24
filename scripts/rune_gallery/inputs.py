"""The check of the gallery's inputs page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")

    def check(printed, trees):
        expect("inputs" in trees["start"].texts("page"), True, "the inputs page")

    return check
