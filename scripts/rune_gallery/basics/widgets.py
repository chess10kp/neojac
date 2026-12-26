"""The check of the gallery's widgets page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    script.mark("display")
    script.tap("bump")
    script.tap("close")
    script.mark("bumped")

    script.tap("sections-1")
    script.mark("choices")
    for key in ("agree", "wifi", "bold", "size-2", "view-1", "add", "docs"):
        script.tap(key)
    script.tap("name")
    script.type("ada")
    script.mark("chosen")
    script.tap("basket-value-trigger")
    script.mark("basket-open")
    script.tap("basket-option-banana")
    script.mark("basketed")
    script.press("Escape")

    script.tap("sections-2")
    script.tap("volume")  # the middle of the track
    script.press("Right")
    script.tap("price-low")
    script.press("Right")
    script.tap("price-high")
    script.press("Left")
    script.mark("slid")

    script.tap("sections-3")
    script.tap("swatch1")
    script.mark("tinted")
    script.tap("reset")
    script.tap("copy")
    script.mark("copied")
    script.mark("waiting")
    script.mark("restored")
    script.tap("fruit-row-2")
    script.mark("picked")

    script.tap("sections-4")
    script.tap("date-month-row-3-s4")  # the row under March
    script.tap("time-hour-row-10-s4")  # the row under 09
    script.mark("wheeled")

    script.tap("sections-5")
    script.tap("t-b")
    script.tap("t-b/pill/status/close")
    script.mark("closed")
    script.add(type="drag", key="t-a", dx=300.0)
    script.mark("dragged")

    def check(printed, trees):
        start = trees["display"]
        expect("generated" in start.texts("generated-badge"), True, "the generated Kit badge")
        expect("Press Bump to update the counter." in start.texts("counter-note"), True, "the rendered note")
        expect("Counter updated" in start.texts(), False, "the generated tooltip starts closed")
        expect("Counter updated" in trees["bumped"].texts(), True, "the generated tooltip opens above the scene")
        for key in ("keys", "star", "square", "rule", "upload", "circle", "spinner", "loader", "skeleton"):
            expect(start.find(key) is not None, True, f"the {key} on screen")
        texts = start.texts("page")
        for text in ("stable", "beta", "Heads up", "It holds views too.", "Upload"):
            expect(text in texts, True, f"the text {text!r}")
        expect(start.find("counter")["label"], "count 0", "the rolling text")
        expect(trees["bumped"].find("counter")["label"], "count 1", "the rolled text")
        expect("Heads up" in trees["bumped"].texts("page"), False, "a closed callout")

        expect("A name is required" in trees["choices"].texts("page"), True, "the field's error")
        expect("A name is required" in trees["chosen"].texts("page"), False, "the error once typed")

        offered = trees["basket-open"].texts("basket-option-banana")
        expect("Banana" in offered and "Sweet" in offered, True, "the custom combobox option")
        for fruit, label in (("apple", "Apple picked"), ("banana", "Banana picked")):
            expect(label in trees["basketed"].texts(f"basket-chip-{fruit}"), True, "the custom combobox chip")

        slid = trees["slid"].texts("page")
        expect("volume 60" in slid, True, "a tap and an arrow on the slider")
        expect("price 30 to 70" in slid, True, "both handles of the range")

        expect("colour #00ff00" in trees["tinted"].texts("page"), True, "a picked swatch")
        expect("Copied" in trees["copied"].texts("page"), True, "the copy button's confirmation")
        expect("Copied" in trees["restored"].texts("page"), False, "the confirmation after its time")
        expect("colour #3366ff" in trees["copied"].texts("page"), True, "a colour set from Jac")

        wheeled = trees["wheeled"].texts("page")
        expect("due 2026-04-10" in wheeled, True, "the month wheel")
        expect("alarm 10:30" in wheeled, True, "the hour wheel")

        expect("open b" in trees["closed"].texts("page"), True, "the selected tab")
        expect("order a c" in trees["closed"].texts("page"), True, "the closed tab")
        expect("order c a" in trees["dragged"].texts("page"), True, "the dragged tab")

        expect([line for line in printed if not line.startswith(("select ", "close ", "reorder "))],
               ["agree True", "wifi True", "bold True", "size 2", "view 1", "add", "docs",
                "basket apple banana", "color #00ff00", "copied", "fruit 2", "date 2026-04-10", "time 10:30"], "handlers")
        expect([line for line in printed if line.startswith(("close ", "reorder "))],
               ["close b", "reorder 0 1"], "tab changes")

    return check
