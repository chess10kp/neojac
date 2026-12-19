"""Rune Kit editor previews with an owned draft and finite keyed layouts."""
import from desktop {
    El,
    Kit,
    RuneKitState,
    AutoComplete,
    TextInput,
    TextArea,
    TextField,
    editor_draft,
    editor_width,
    layout_finite,
    text,
}

def check(ok: bool, label: str) -> None {
    if not ok {
        raise RuntimeError(label);
    }
}

def finite(tree: El) -> bool {
    return layout_finite(tree.key("switch"));
}

with entry {
    check(
        finite(
            TextInput.new(editor_draft("")).placeholder("Search").label(
                "Filter"
            ).large().description("Filter by title").height(46.0).width(
                editor_width(240.0)
            ).leading_icon_size(14.0).auto_complete(AutoComplete.List).build(Kit.neutral(True)),
        ),
        "search",
    );
    check(
        finite(
            TextInput.new(editor_draft("pass")).secure().revealed(False).spellcheck(
                False
            ).reveal_caret_on_focus(True).state(RuneKitState.Focus).build(Kit.neutral(False)),
        ),
        "secure",
    );
    check(
        finite(
            TextInput.new(editor_draft("مرحبا")).plain().trailing(text("!")).read_only(
                True
            ).disabled(False).invalid(True).animate_edit_layout().build(Kit.neutral(True)),
        ),
        "read only",
    );
    check(
        finite(
            TextInput.new(editor_draft("abc")).copy_button().clear_button().build(
                Kit.neutral(False)
            ),
        ),
        "actions",
    );
    check(
        finite(
            TextArea.new(editor_draft("")).placeholder("Type").label("Notes").description(
                "Optional"
            ).width(editor_width(230.0)).rows(3).scroll_bar(True).wrap_anywhere().build(
                Kit.neutral(True)
            ),
        ),
        "empty",
    );
    check(
        finite(
            TextArea.new(editor_draft("a\nb")).auto_grow(1, 4).max_height(90.0).trailing(
                text("!")
            ).invalid(True).animate_edit_layout().build(Kit.neutral(False)),
        ),
        "grow",
    );
    check(
        finite(
            TextArea.new(editor_draft("abcd")).secure().revealed(False).spellcheck(
                False
            ).line_home_end(True).reveal_caret_on_focus(False).state(RuneKitState.Rest).build(
                Kit.neutral(True)
            ),
        ),
        "hidden",
    );
    check(
        finite(
            TextArea.new(editor_draft("日")).plain().read_only(True).disabled(True).build(
                Kit.neutral(False)
            ),
        ),
        "plain",
    );
    check(
        finite(
            TextField.new("Title", editor_draft("")).placeholder("Enter title").description(
                "Required"
            ).error("Missing").build(Kit.neutral(True)),
        ),
        "title",
    );
    check(
        finite(
            TextField.new(
                "Body", editor_draft("a\nb")
            ).hide_label().ghost().multiline().copyable().disabled(False).build(Kit.neutral(False)),
        ),
        "body",
    );
    check(
        finite(
            TextField.new("Value", editor_draft("2")).trailing(text("px")).build(Kit.neutral(True))
        ),
        "suffix",
    );
    print("Rune editor layouts passed");
}
