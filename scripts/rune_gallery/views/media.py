"""The check of the gallery's media page, run by scripts/verify_rune_windows.py."""


def page(script, expect):
    def wait(key):
        script.add(type="tap", key=key, wait_s=20)

    wait("media-images-ready")
    script.mark("images")
    script.tap("gif-toggle")
    script.mark("paused")

    script.tap("media:documents")
    wait("media-documents-ready")
    script.mark("documents")
    script.tap("diff-split")
    script.mark("split")

    script.tap("media:viewers")
    wait("media-viewers-ready")
    script.mark("viewers")
    script.tap("pane:pane")
    script.add(type="key", name="=", cmd=True)
    script.tap("viewer:viewer")
    script.press("2")
    script.mark("two_up")
    script.tap("viewer-wipe")
    script.mark("wipe")
    script.tap("open-preview")
    script.mark("preview")
    script.tap("image-preview-close")
    script.mark("closed")
    script.tap("open-frame")
    script.mark("frame")
    script.tap("image-preview-close")
    script.mark("unframed")

    script.tap("media:playback")
    wait("media-playback-ready")
    script.mark("playback")
    script.tap("media-play")
    script.tap("media:playback")  # frames for the players to start
    script.mark("playing")

    def check(printed, trees):
        def labelled(mark, label):
            return next((e for e in trees[mark].elements if e.get("label") == label), None)

        def role_of(mark, label):
            found = labelled(mark, label)
            return found and found["role"]

        def said(start):
            return [line for line in printed if line.startswith(start)]

        for name, size in [("png", "8x6"), ("jpg", "8x6"), ("gif", "8x6"), ("webp", "8x6"),
                           ("bmp", "8x6"), ("ico", "16x16"), ("svg", "8x6"), ("file", "320x240")]:
            expect(said(f"media {name}: ")[:1], [f"media {name}: ready {size}"], f"the {name} image")
        for name in ["png", "jpg", "gif", "webp", "bmp", "ico", "svg"]:
            expect(role_of("images", name), "image", f"the {name} image's role")
            expect(trees["images"].find(f"img-{name}:pixels") is not None, True, f"{name}'s pixels")
        expect(role_of("images", "photo.png"), "image", "a file image is named by its file")
        for name in ["broken", "missing"]:
            expect(said(f"media {name}: failed: ") != [], True, f"the {name} image fails")
        for key in ["img-broken", "img-missing"]:
            shown = trees["images"].texts(key)
            expect(any(t.startswith("Could not load image:") for t in shown), True, f"{key}'s error")
        expect(said("media lottie: "), ["media lottie: ready"], "the animation")
        expect(labelled("images", "Spinning square") is not None,
               True, "the animation's element")
        expect("Play animation" in trees["paused"].texts("gif-toggle"), True, "the paused animation")

        expect(said("media pdf: ")[:1] != [], True, "the PDF page's state")
        page_shown = trees["documents"].find("pdf:page") is not None
        expect(page_shown or any(t.startswith("Could not show PDF:") for t in trees["documents"].texts("pdf")),
               True, "the PDF page or why not")
        document = trees["documents"].texts("notes")
        for text in ["Media heading", "first item", "second item"]:
            expect(any(text in t for t in document), True, f"the document's {text!r}")
        expect(labelled("documents", "Flowchart") is not None, True, "the mermaid diagram")
        expect(role_of("documents", "Alt photo"), "image", "the document's image")
        expect(any("println!" in t for t in trees["documents"].texts("code:code")), True, "the code block")
        expect(any("green text" in t for t in trees["documents"].texts("log")), True, "the terminal output")
        for mark in ["documents", "split"]:
            shown = trees[mark].texts("diff")
            expect(any("greet.py" in t for t in shown), True, f"the {mark} diff's file")
            expect(any('return "hello"' in t for t in shown), True, f"the {mark} diff's added line")

        expect(said("media pane: "), ["media pane: ready 320x240"], "the pane's image")
        expect(role_of("viewers", "pane photo") is not None, True, "the zoom pane")
        expect(said("media pane zoom: ") != [], True, "zooming the pane")
        expect(said("media stage: "), ["media stage: ready 320x240"], "the stage's image")
        expect(said("media viewer: "), ["media viewer: ready 320x240"], "the viewer's images")
        expect(role_of("viewers", "compare"), "group", "the media viewer")
        expect(said("media mode: "), ["media mode: two_up"], "the viewer's mode keys")
        expect({"A", "B"} <= set(trees["two_up"].texts("viewer:viewer")), True, "both sides of two-up")
        expect(trees["wipe"].find("viewer:viewer") is not None, True, "the wipe view")
        expect(labelled("preview", "photo preview") is not None, True, "the preview")
        expect(labelled("closed", "photo preview"), None, "the closed preview")
        expect("framed content" in trees["frame"].texts(), True, "the preview frame's content")
        expect("framed content" in trees["unframed"].texts(), False, "the closed frame")
        expect([line for line in printed if line.endswith("closed")],
               ["media preview closed", "media frame closed"], "closing")

        for name in ["clip", "tone"]:
            said_status = said(f"media {name}: ")
            expect(said_status != [], True, f"the {name}'s state")
        expect(trees["playback"].find("clip:video") is not None
               or any(t.startswith("Could not play video:") for t in trees["playback"].texts("clip")),
               True, "the video or its error")
        expect(trees["playback"].find("tone:audio") is not None, True, "the audio line")
        expect("Pause" in trees["playing"].texts("media-play"), True, "playing")
        expect(role_of("playback", "Playback controls"), "toolbar", "a container's accessible role")
        expect(role_of("playback", "Media status"), "status", "a text's accessible role")

    return check
