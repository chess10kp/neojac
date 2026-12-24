"""The check of the gallery's shell page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("start")

    def check(printed, trees):
        expect("shell" in trees["start"].texts("page"), True, "the shell page")

    return check
