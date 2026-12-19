"""Exercise Rune Kit's layered controls with owned layer vectors."""

import from desktop {
    El,
    Kit,
    Menu,
    MenuItem,
    Placement,
    RuneKitState,
    Dialog,
    HoverCard,
    Popover,
    Tooltip,
    TooltipStyle,
    TooltipAppearance,
    SelectAppearance,
    RuneKitPopupItem,
    Side,
    kit_layers,
    kit_layer_count,
    kit_scene,
    kit_select,
    kit_picker,
    kit_first,
    kit_start,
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
    menu_layers = kit_layers();
    recent = MenuItem.new("Open").key("open").a11y_label("Open file").lead(text("+")).shortcut(
        "Ctrl+O"
    ).badge("2").description("Local files").checked(True).state(RuneKitState.Hover).disabled(False);
    remove = MenuItem.new("Remove").key("remove").danger(True).disabled(True);
    menu = Menu.new("files").standard().label("Files").trigger(text("Files")).group_label(
        "Recent"
    ).item(recent).separator().item(MenuItem.new("Save")).separator_keyed("actions").item(
        remove
    ).padding(5.0).separator_spacing(2.0, 3.0).inner_border(1.0).min_width(140.0).placement(
        Placement.BottomStart
    ).gutter(5.0).open(True);
    check(
        finite(kit_scene(menu.build(Kit.neutral(True), menu_layers), menu_layers)), "anchored menu"
    );
    check(kit_layer_count(menu_layers) == 1, "menu surface");
    context_layers = kit_layers();
    check(
        finite(
            kit_scene(
                Menu.new("context").at(50.0, 50.0).item(MenuItem.new("Copy")).open(True).build(
                    Kit.neutral(False), context_layers
                ),
                context_layers,
            ),
        ),
        "context menu",
    );
    check(kit_layer_count(context_layers) == 2, "context point and surface");
    print("Rune menu layers passed");

    dialogs = kit_layers();
    Dialog.new("confirm", "Publish").open(False).build(Kit.neutral(True), dialogs);
    check(kit_layer_count(dialogs) == 0, "closed dialog");
    Dialog.new("confirm", "Publish").open(True).description("Publish draft").child(
        text("Ready")
    ).width(210.0).fit().click_outside(False).close_label("Dismiss").close_disabled(True).build(
        Kit.neutral(True), dialogs
    );
    check(kit_layer_count(dialogs) == 2, "dialog scrim and panel");
    check(finite(kit_scene(text("Draft"), dialogs)), "open dialog");

    details = kit_layers();
    card = HoverCard.new("details").label("Details").trigger(text("Info")).child(
        text("Saved")
    ).open(True).placement(Placement.Bottom).gutter(3.0).min_width(80.0).max_width(180.0).width(
        130.0
    );
    check(finite(kit_scene(card.build(Kit.neutral(False), details), details)), "hover card");
    check(kit_layer_count(details) == 1, "card surface");
    panels = kit_layers();
    popover = Popover.new("options").trigger(text("Options")).padding(5.0).title("Project").label(
        "Project settings"
    ).description("Workspace").child(text("Private")).open(True).placement(Placement.Right).gutter(
        2.0
    );
    check(finite(kit_scene(popover.build(Kit.neutral(True), panels), panels)), "popover");
    check(kit_layer_count(panels) == 1, "popover surface");

    tips = kit_layers();
    small = Tooltip.new("help").trigger(text("?")).appearance(TooltipAppearance.Compact).text(
        Kit.neutral(True), "Help"
    ).placement(Placement.Top).open(True);
    style = TooltipStyle.from_kit(Kit.neutral(True), TooltipAppearance.Standard).font(
        small.font(Kit.neutral(True))
    ).ink(small.ink(Kit.neutral(True)));
    style.text_style();
    style.help_look();
    check(finite(kit_scene(small.render(style, tips), tips)), "custom tooltip");
    check(kit_layer_count(tips) == 1, "tooltip surface");
    plain = kit_layers();
    check(
        finite(
            kit_scene(
                Tooltip.new("hint").trigger(text("More")).child(text("Edit")).label("Edit").open(
                    False
                ).build(Kit.neutral(False), plain),
                plain,
            ),
        ),
        "hidden hint",
    );
    check(kit_layer_count(plain) == 0, "hidden hint has no surface");
    print("Rune dialog and tooltip layers passed");

    choices = kit_layers();
    picker = kit_select("choice").width(150.0).fill().menu_width(170.0).placeholder("Choose").label(
        "Action"
    ).open(True).step_closed(True).invalid(False).appearance(SelectAppearance.Field).placement(
        Placement.BottomEnd
    ).state(RuneKitState.Focus).disabled(False);
    check(finite(kit_scene(picker.build(Kit.neutral(False), choices), choices)), "selected field");
    check(kit_layer_count(choices) == 1, "choices visible");
    blocked = kit_layers();
    check(
        finite(
            kit_scene(
                kit_select("blocked").open(True).disabled(True).build(Kit.neutral(False), blocked),
                blocked,
            ),
        ),
        "disabled choice",
    );
    check(kit_layer_count(blocked) == 0, "disabled choice stays closed");
    check(finite(kit_select("trigger").trigger(Kit.neutral(True))), "standalone trigger");

    item = RuneKitPopupItem.new("review", "Review").label_with(text("Review now")).description(
        "Check changes"
    ).leading(text("+")).trailing(text("R")).disabled(False);
    check(item.id() == "review", "stable item identity");
    check(item.label() == "Review", "accessible item name");
    check(
        finite(
            kit_picker(item).width(180.0).max_height(90.0).padding(3.0).row_radius(
                4.0
            ).animate_filtering(False).active(kit_first()).empty_message("No matches").label(
                "Commands"
            ).build_list(Kit.neutral(False)),
        ),
        "inline command list",
    );
    popups = kit_layers();
    kit_picker(RuneKitPopupItem.new("go", "Run")).anchor("editor").anchored(
        "editor", Side.Bottom, kit_start(), 2.0
    ).placement(Placement.BottomStart).side(Side.Bottom).align(kit_start()).offset(4.0).gutter(
        2.0
    ).open(True).build(Kit.neutral(True), popups);
    check(kit_layer_count(popups) == 1, "anchored command surface");
    check(finite(kit_scene(text("Editor").key("editor"), popups)), "anchored command list");
    print("Rune choice layers passed");
}
