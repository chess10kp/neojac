"""The check of the gallery's media page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")

    def check(printed, trees):
        expect("media" in trees["start"].texts("page"), True, "the media page")

    return check
